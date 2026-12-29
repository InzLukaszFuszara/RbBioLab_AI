# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../delivery"
require_relative "animal"

module RbBioLab
  module Delivery
    # CRISPR-Gold: a Cas9 ribonucleoprotein and its donor DNA carried on a gold
    # nanoparticle, injected into the tissue that is to be edited.
    #
    #   formulation = RbBioLab::Delivery::Gold.compose(:muscle, donor: :ssodn)
    #   formulation.layers.map(&:name)
    #   formulation.route        # => :intramuscular
    #   formulation.warnings     # what the published work does not show
    #
    # The particle is built outwards: a 15 nm gold core, thiol-linked DNA, the
    # single-stranded donor hybridised to it, the Cas9 RNP bound through its
    # affinity for the guide and the donor, a silicate shell, and an
    # endosome-disrupting polymer on the outside (Lee et al. 2017,
    # Nat Biomed Eng 1:889).
    #
    # Two things make it worth planning with. It carries the editor as protein
    # *and* the repair template on one particle, which is what gives homology-
    # directed repair in tissue rather than end joining alone. And it carries no
    # viral genome: there is no vector to integrate, no capsid for antibodies to
    # recognise, and no genetically modified organism in the formulation, which
    # changes the regulatory path (Safety::Jurisdiction).
    #
    # What it does not do is travel. Every published result is a local
    # injection, so the tissue reached is the tissue injected.
    module Gold
      # One layer of the particle, from the core outwards.
      Layer = Struct.new(:order, :name, :material, :purpose, :note, keyword_init: true)

      # Diameter of the gold core, in nm (Lee et al. 2017).
      CORE_NM = 15

      # Length of the thiol-linked DNA on the core, in bases.
      LINKER_BASES = 25

      # Fraction of the Cas9 offered that ends up on the particle, as measured
      # in the founding work.
      ENCAPSULATION = 0.615

      # The layers, innermost first.
      LAYERS = [
        Layer.new(order: 1, name: "gold core", material: :gold,
                  purpose: "the scaffold everything else is built on",
                  note: "#{CORE_NM} nm, which is small enough to leave the " \
                        "injection site slowly and large enough to carry the complex."),
        Layer.new(order: 2, name: "thiol-linked DNA", material: :dna,
                  purpose: "anchors the donor to the core",
                  note: "#{LINKER_BASES} bases, 5' thiol, complementary to the donor."),
        Layer.new(order: 3, name: "donor oligonucleotide", material: :dna,
                  purpose: "the repair template",
                  note: "Hybridised to the linker, so the template arrives in the " \
                        "same cell as the nuclease rather than separately."),
        Layer.new(order: 4, name: "Cas9 ribonucleoprotein", material: :protein,
                  purpose: "the editor",
                  note: "Bound through Cas9's affinity for its guide and for the " \
                        "donor DNA; about #{(ENCAPSULATION * 100).round} % of the " \
                        "protein offered is loaded."),
        Layer.new(order: 5, name: "silicate shell", material: :silica,
                  purpose: "raises the negative charge density",
                  note: "Gives the polymer something to bind."),
        Layer.new(order: 6, name: "PAsp(DET)", material: :polymer,
                  purpose: "endocytosis and endosomal escape",
                  note: "A cationic polymer that breaks the endosome; it is also " \
                        "what the particle's toxicity work was done on.")
      ].freeze

      # The tissues the published work reached, each by local injection.
      TISSUES = {
        muscle: { route: :intramuscular, reference: "Lee et al. 2017, Nat Biomed Eng 1:889",
                  reported_hdr: 0.054, model: "mdx mouse, dystrophin exon 23",
                  note: "5.4 % of dystrophin alleles corrected in injected muscle, " \
                        "against 0.3 % for the RNP and donor without the particle." },
        brain: { route: :intracranial, reference: "Lee et al. 2018, Nat Biomed Eng 2:497",
                 reported_hdr: nil, model: "Fmr1 knockout mouse, striatum",
                 note: "Injected into the striatum; the readout was behavioural and " \
                       "an editing rate in the whole brain is not what was measured." },
        inner_ear: { route: :local, reference: "no published CRISPR-Gold study",
                     reported_hdr: nil, model: nil,
                     note: "Named here because the route is local and plausible, " \
                           "not because a study has shown it." }
      }.freeze

      # Donor formats the particle can carry.
      DONORS = { ssodn: "single-stranded oligonucleotide, hybridised to the linker",
                 none: "no template: cutting only, repaired by end joining" }.freeze

      # What the published work does not show, said on every formulation.
      LIMITS = [
        "every published result is a local injection: the particle does not " \
        "distribute to a tissue it was not injected into",
        "the editing rates come from mouse tissue; no human study of CRISPR-Gold " \
        "has been published",
        "the polymer is the toxic component of the particle, and the local " \
        "leukocyte infiltration reported after injection is its dose-limiting effect"
      ].freeze

      # A composed particle.
      Formulation = Struct.new(:tissue, :donor, :layers, :route, :reference, :reported_hdr,
                               :model, :notes, :warnings, keyword_init: true) do
        # The particle carries no viral genome and no replicating agent.
        def viral? = false

        # Nothing in the formulation is a genetically modified organism.
        def gmo? = false

        # The editing the published work reports, as a percentage, or nil when
        # the study did not measure one.
        def reported_percent = reported_hdr && (reported_hdr * 100).round(2)
      end

      module_function

      # :call-seq:
      #   Gold.compose(tissue, donor: :ssodn) -> formulation
      #
      # The particle for a tissue. Raises Error for a tissue the module does not
      # describe, or a donor format it cannot carry.
      def compose(tissue, donor: :ssodn)
        tissue = tissue.to_sym
        spec = TISSUES[tissue] or raise Error, "no CRISPR-Gold route described for #{tissue.inspect}"
        donor = donor.to_sym
        raise Error, "unknown donor format #{donor.inspect}" unless DONORS.key?(donor)

        Formulation.new(
          tissue: tissue, donor: donor, layers: layers_for(donor), route: spec[:route],
          reference: spec[:reference], reported_hdr: spec[:reported_hdr], model: spec[:model],
          notes: notes_for(spec, donor), warnings: warnings_for(spec)
        ).freeze
      end

      # :call-seq:
      #   Gold.animal_dose(species, weight_kg:) -> hash
      #
      # The Cas9 dose a published CRISPR-Gold study gave an animal of this
      # species, scaled to one animal's weight. A human species is refused here
      # as everywhere else in the delivery layer: RbBioLab AI does not calculate
      # a dose for a person.
      def animal_dose(species, weight_kg:)
        Animal.refuse_person!(species)
        raise Error, "weight must be positive" unless weight_kg.to_f.positive?

        species = species.to_s.downcase.to_sym
        unless species == :mouse
          raise Error, "CRISPR-Gold has been dosed in the mouse only; no study in " \
                       "#{species} gives a figure to scale from"
        end

        { species: species, cas9_mg_per_kg: MOUSE_DOSE[:cas9_mg_per_kg],
          cas9_mg: (MOUSE_DOSE[:cas9_mg_per_kg] * weight_kg.to_f).round(4),
          route: :intramuscular, reference: TISSUES[:muscle][:reference],
          note: MOUSE_DOSE[:note] }
      end

      # The dose the founding study injected, per kilogram of mouse.
      MOUSE_DOSE = {
        cas9_mg_per_kg: 6.0,
        note: "6 mg/kg Cas9 with its guide and donor, split between the tibialis " \
              "anterior and the gastrocnemius; 3 mg/kg was also tested and edited less."
      }.freeze

      # The layers, with the donor layer dropped when there is no template.
      def layers_for(donor)
        return LAYERS if donor == :ssodn

        LAYERS.reject { |layer| layer.name == "donor oligonucleotide" }
      end

      # What this formulation is, in the sentences a report prints.
      def notes_for(spec, donor)
        ["The particle carries the editor as protein and #{DONORS.fetch(donor)}.",
         "Route: #{spec[:route]}. #{spec[:note]}",
         "No viral genome, no capsid and no genetically modified organism in the " \
         "formulation, which is what makes the regulatory path for it different " \
         "from a vector's.",
         "Reference: #{spec[:reference]}."]
      end

      # The limits, plus the one this tissue adds.
      def warnings_for(spec)
        return LIMITS.dup unless spec[:model].nil?

        LIMITS + ["no CRISPR-Gold study of this tissue is published; the route is " \
                  "plausible and unproven"]
      end
    end
  end
end
