# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../delivery"

module RbBioLab
  module Delivery
    # What the editor is made of, and what that costs.
    #
    #   payload = RbBioLab::Delivery::Payload.build(:rnp, nuclease: :SpCas9)
    #   payload.persistence   # => :hours
    #   payload.warnings      # what the format makes harder
    #
    # The three formats differ in how long the editor lasts in the cell, which
    # is the single thing that drives off-target editing: a protein that is
    # gone in hours cuts less of the genome than a plasmid that transcribes for
    # a week. Everything else here follows from that.
    module Payload
      # A payload format.
      Format = Struct.new(:name, :label, :material, :persistence, :onset, :immunogenicity,
                          :integration_risk, :reference, :note, keyword_init: true)

      # The formats RbBioLab AI plans for.
      FORMATS = {
        rnp: Format.new(
          name: :rnp, label: "Ribonucleoprotein (RNP)", material: :protein,
          persistence: :hours, onset: :immediate, immunogenicity: :low,
          integration_risk: :none,
          reference: "Kim et al. 2014, Genome Res 24:1012",
          note: "Editing starts within minutes and the protein is gone in a day, " \
                "which is why RNP gives the cleanest off-target profile of the three."
        ),
        mrna: Format.new(
          name: :mrna, label: "mRNA with a synthetic guide", material: :rna,
          persistence: :days, onset: :hours, immunogenicity: :moderate,
          integration_risk: :none,
          reference: "Finn et al. 2018, Cell Rep 22:2227",
          note: "Needs no protein production and packages into a lipid " \
                "nanoparticle, which is what makes it the in-vivo workhorse."
        ),
        plasmid: Format.new(
          name: :plasmid, label: "Plasmid DNA", material: :dna,
          persistence: :weeks, onset: :days, immunogenicity: :high,
          integration_risk: :low,
          reference: "Ran et al. 2013, Nat Protoc 8:2281",
          note: "Cheapest to make and the worst for off-targets; cytosolic DNA " \
                "also triggers an interferon response, and fragments integrate " \
                "at a low rate at the cut site."
        )
      }.freeze

      # A chemical modification of a synthetic guide.
      Modification = Struct.new(:name, :label, :positions, :effect, :reference,
                                keyword_init: true)

      # The modifications a synthetic guide is ordered with.
      MODIFICATIONS = {
        two_o_methyl: Modification.new(
          name: :two_o_methyl, label: "2'-O-methyl", positions: "first and last three nucleotides",
          effect: "resists exonucleases and lowers the innate immune response",
          reference: "Hendel et al. 2015, Nat Biotechnol 33:985"
        ),
        phosphorothioate: Modification.new(
          name: :phosphorothioate, label: "phosphorothioate",
          positions: "the three linkages at each end",
          effect: "resists nucleases; too many lower activity and raise toxicity",
          reference: "Hendel et al. 2015, Nat Biotechnol 33:985"
        ),
        two_o_methyl_three_phosphorothioate: Modification.new(
          name: :two_o_methyl_three_phosphorothioate, label: "2'-O-methyl 3'-phosphorothioate",
          positions: "three nucleotides at each end",
          effect: "the combination most primary-cell protocols use",
          reference: "Hendel et al. 2015, Nat Biotechnol 33:985"
        )
      }.freeze

      # A planned payload.
      Plan = Struct.new(:format, :nuclease, :guide_modifications, :cargo_length, :notes,
                        :warnings, keyword_init: true) do
        # How long the editor stays active in the cell.
        def persistence = format.persistence

        # True when the format cannot integrate into the genome.
        def integration_free? = format.integration_risk == :none
      end

      # The modifications a synthetic guide should carry by default, for a
      # primary cell.
      DEFAULT_MODIFICATIONS = %i[two_o_methyl_three_phosphorothioate].freeze

      module_function

      # :call-seq:
      #   build(format, nuclease: :SpCas9, modifications: nil, cargo_length: nil) -> plan
      #
      # Plans a payload. +modifications+ apply to a synthetic guide and are
      # ignored for a plasmid, which transcribes its own; left out, the default
      # chemistry for a primary cell is used.
      def build(format, nuclease: :SpCas9, modifications: nil, cargo_length: nil)
        chosen = FORMATS.fetch(format.to_sym) do
          raise UnknownComponentError, "unknown payload format #{format.inspect}"
        end
        mods = chemistry(chosen, modifications)
        Plan.new(format: chosen, nuclease: nuclease, guide_modifications: mods,
                 cargo_length: cargo_length, notes: notes_for(chosen, mods),
                 warnings: warnings_for(chosen, cargo_length))
      end

      # The modifications that apply to this format.
      def chemistry(format, modifications)
        return [] if format.material == :dna

        Array(modifications || DEFAULT_MODIFICATIONS).map do |name|
          MODIFICATIONS.fetch(name.to_sym) do
            raise UnknownComponentError, "unknown guide modification #{name.inspect}"
          end
        end
      end

      # The sentences that justify the format and its chemistry.
      def notes_for(format, modifications)
        notes = [format.note, "Reference: #{format.reference}."]
        notes.concat(modifications.map do |modification|
          "#{modification.label} on the #{modification.positions}: #{modification.effect} " \
            "(#{modification.reference})."
        end)
        notes
      end

      # What the format makes harder.
      def warnings_for(format, cargo_length)
        list = []
        if format.persistence == :weeks
          list << "the editor is expressed for weeks, so expect more off-target editing than " \
                  "an RNP gives; scan the top sites by sequencing, not by prediction alone"
        end
        list << "cytosolic plasmid DNA triggers an interferon response in primary cells" if
          format.material == :dna
        if format.integration_risk != :none
          list << "fragments of the payload integrate at the cut site at a low rate; screen for it"
        end
        list << "the cargo is #{cargo_length} bases, which a single AAV cannot package" if
          cargo_length && cargo_length > 4_700
        list
      end
    end
  end
end
