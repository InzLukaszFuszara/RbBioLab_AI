# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../delivery"

module RbBioLab
  module Delivery
    # Composing a lipid nanoparticle for an RNA payload.
    #
    #   formulation = RbBioLab::Delivery::Lnp.compose(:liver, payload: :mrna)
    #   formulation.molar_ratio   # the four lipids as mole per cent
    #   formulation.np_ratio      # amine to phosphate
    #
    # The four-lipid formulation is the one every clinical particle uses: an
    # ionisable lipid that is neutral in blood and charged in the endosome, a
    # helper phospholipid, cholesterol, and a PEG-lipid that sets the particle
    # size. What changes between targets is the ratio and the ionisable lipid,
    # not the architecture.
    #
    # Tropism follows the protein corona: an unmodified particle goes to the
    # liver because apolipoprotein E adsorbs to it, and reaching anything else
    # means changing the surface rather than the dose.
    module Lnp
      # A lipid in the formulation.
      Lipid = Struct.new(:role, :name, :mole_percent, :note, keyword_init: true)

      # A finished formulation.
      Formulation = Struct.new(:target, :payload, :lipids, :np_ratio, :size_nm, :route,
                               :notes, :warnings, keyword_init: true) do
        # The lipids as a role-to-mole-per-cent Hash.
        def molar_ratio = lipids.to_h { |lipid| [lipid.role, lipid.mole_percent] }

        # True when the mole percentages add up.
        def balanced? = (lipids.sum(&:mole_percent) - 100.0).abs < 0.05
      end

      # The standard four-lipid composition, in mole per cent
      # (Jayaraman et al. 2012, Angew Chem 51:8529; the ratio the approved
      # patisiran and the mRNA vaccines all sit close to).
      STANDARD = [
        Lipid.new(role: :ionisable, name: "ionisable cationic lipid", mole_percent: 50.0,
                  note: "Neutral in blood, protonated in the endosome, which is what " \
                        "lets the RNA out."),
        Lipid.new(role: :helper, name: "DSPC", mole_percent: 10.0,
                  note: "Structural phospholipid."),
        Lipid.new(role: :cholesterol, name: "cholesterol", mole_percent: 38.5,
                  note: "Fills the bilayer and stabilises the particle."),
        Lipid.new(role: :peg, name: "PEG-DMG", mole_percent: 1.5,
                  note: "Sets the particle size and the circulation time; more PEG " \
                        "makes a smaller particle that is taken up less.")
      ].freeze

      # Targets RbBioLab AI composes for, and how each differs from the
      # standard particle.
      TARGETS = {
        liver: { np_ratio: 6.0, size_nm: 70, route: :intravenous, peg: 1.5,
                 reference: "Jayaraman et al. 2012, Angew Chem 51:8529",
                 note: "Apolipoprotein E adsorbs to the particle and carries it to " \
                       "hepatocytes through the LDL receptor; no targeting ligand is needed." },
        lung: { np_ratio: 6.0, size_nm: 90, route: :intravenous, peg: 1.5,
                reference: "Cheng et al. 2020, Nat Nanotechnol 15:313",
                note: "Needs a fifth, permanently cationic lipid (SORT) to move the " \
                      "particle out of the liver; without it the dose goes to the liver." },
        spleen: { np_ratio: 6.0, size_nm: 80, route: :intravenous, peg: 1.5,
                  reference: "Cheng et al. 2020, Nat Nanotechnol 15:313",
                  note: "An anionic SORT lipid shifts uptake to the spleen." },
        muscle: { np_ratio: 6.0, size_nm: 100, route: :intramuscular, peg: 1.5,
                  reference: "Hassett et al. 2019, Mol Ther Nucleic Acids 15:1",
                  note: "Local injection, so tropism matters less than the local " \
                        "inflammatory response." },
        ex_vivo: { np_ratio: 5.0, size_nm: 80, route: :culture, peg: 2.5,
                   reference: "Billingsley et al. 2020, Nano Lett 20:1578",
                   note: "No serum corona in culture, so uptake depends on the lipid " \
                         "itself; expect to screen several." }
      }.freeze

      # Payloads a lipid nanoparticle carries. A ribonucleoprotein is protein
      # and is not formulated this way.
      PAYLOADS = %i[mrna sgrna mrna_sgrna].freeze

      module_function

      # :call-seq:
      #   compose(target, payload: :mrna_sgrna, np_ratio: nil) -> formulation
      #
      # Composes a particle for +target+. Raises for a payload a lipid
      # nanoparticle does not carry, because formulating a protein this way
      # does not work and a plan that said otherwise would waste a month.
      def compose(target, payload: :mrna_sgrna, np_ratio: nil)
        spec = TARGETS.fetch(target.to_sym) do
          raise UnknownComponentError, "unknown lipid nanoparticle target #{target.inspect}"
        end
        unless PAYLOADS.include?(payload.to_sym)
          raise UnknownComponentError,
                "a lipid nanoparticle carries #{PAYLOADS.join(", ")}, not #{payload}"
        end

        build(target, payload, spec, np_ratio)
      end

      # Assembles the formulation.
      def build(target, payload, spec, np_ratio)
        lipids = lipids_for(spec)
        Formulation.new(target: target.to_sym, payload: payload.to_sym, lipids: lipids,
                        np_ratio: np_ratio || spec[:np_ratio], size_nm: spec[:size_nm],
                        route: spec[:route], notes: notes_for(spec),
                        warnings: warnings_for(target, spec, np_ratio))
      end

      # The lipids, with the PEG fraction the target asks for and cholesterol
      # taking up the difference so the percentages still add to 100.
      def lipids_for(spec)
        peg = spec[:peg]
        STANDARD.map do |lipid|
          next Lipid.new(**lipid.to_h, mole_percent: peg) if lipid.role == :peg
          next lipid unless lipid.role == :cholesterol

          Lipid.new(**lipid.to_h, mole_percent: (100.0 - 50.0 - 10.0 - peg).round(1))
        end
      end

      # The sentences that justify the formulation.
      def notes_for(spec) = [spec[:note], "Reference: #{spec[:reference]}."]

      # What the formulation still needs a person to decide.
      def warnings_for(target, spec, np_ratio)
        list = []
        if %i[lung spleen].include?(target.to_sym)
          list << "this target needs a fifth charged lipid; without it the particle goes " \
                  "to the liver whatever the ratio says"
        end
        if np_ratio && (np_ratio < 3 || np_ratio > 10)
          list << "an N/P ratio of #{np_ratio} is outside the 3–10 that particles are " \
                  "normally made at"
        end
        if spec[:route] == :intravenous
          list << "repeat dosing raises anti-PEG antibodies, which clear the second dose " \
                  "faster; plan the interval and measure it"
        end
        list
      end
    end
  end
end
