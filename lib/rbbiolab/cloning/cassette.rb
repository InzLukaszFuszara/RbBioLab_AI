# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"
require_relative "../codon_table"
require_relative "../cloning"
require_relative "parts"
require_relative "structure"

module RbBioLab
  module Cloning
    # Builds an expression or selection cassette from catalogued parts, and
    # says whether it will fit where it is going.
    #
    #   plan = RbBioLab::Cloning::Cassette.build(
    #     promoter: :EFS, cds: :PuroR, terminator: :SV40_polyA, flank: :loxP
    #   )
    #   plan.length          # how big the cassette is
    #   plan.fits?(:aav)     # whether it fits an AAV with its arms
    #   plan.warnings        # what is still wrong with it
    #
    # Parts come from Parts, which ships no sequences: a cassette can be
    # planned from the catalogue alone — its size, its order, what it needs —
    # and is only assembled once the user has supplied the bases. That split is
    # deliberate: the plan is useful before anything is downloaded, and nothing
    # is invented to make it look complete.
    module Cassette
      # One element of a cassette, in the order it is assembled. +bases+ is the
      # element's length in bases, from the part's own sequence when it is
      # loaded and from the catalogue's hint otherwise.
      Element = Struct.new(:part, :role, :bases, :loaded, keyword_init: true) do
        # True when the element's bases are available.
        def loaded? = !!loaded
      end

      # A planned cassette.
      Plan = Struct.new(:elements, :bases, :sequence, :warnings, :attribution,
                        keyword_init: true) do
        # Length of the cassette in base pairs.
        def length = bases
        # True when every element's sequence was available, so the cassette was
        # assembled rather than only planned.
        def assembled? = !sequence.nil?

        # The elements in assembly order, as a readable line.
        def layout = elements.map { |element| element.part.name }.join(" — ")

        # Whether the cassette fits the payload named, arms and fixed elements
        # counted.
        def fits?(payload) = length <= Cassette.budget(payload)
      end

      # How much of each delivery format a cassette may take, in base pairs.
      # The AAV figure is the 4,700 base genome less two 145 base ITRs and two
      # 600 base homology arms; the lentivirus figure is the usual practical
      # limit of a transfer vector's insert.
      BUDGETS = {
        aav: 4_700 - (2 * 145) - (2 * 600),
        lentivirus: 8_000,
        plasmid: 20_000
      }.freeze

      # How each payload is named in a warning.
      PAYLOAD_LABELS = { aav: "an AAV", lentivirus: "a lentiviral", plasmid: "a plasmid" }.freeze

      # The roles a cassette is built from, in assembly order.
      ORDER = %i[flank promoter cds linker marker terminator enhancer flank_end].freeze

      module_function

      # The space a payload leaves for a cassette.
      def budget(payload)
        BUDGETS.fetch(payload.to_sym) do
          raise UnknownComponentError, "unknown payload #{payload.inspect}"
        end
      end

      # :call-seq:
      #   build(promoter:, cds:, terminator:, marker: nil, linker: nil,
      #         enhancer: nil, flank: nil) -> plan
      #
      # Plans a cassette. Every argument names a catalogued part; +flank+ puts
      # the same recombinase site at both ends, so the cassette can be excised
      # afterwards. The cassette is assembled when every part has a sequence
      # loaded, and otherwise returns a plan with its sizes and its warnings.
      def build(promoter:, cds:, terminator:, marker: nil, linker: nil, enhancer: nil,
                flank: nil)
        chosen = { flank: flank, promoter: promoter, cds: cds, linker: linker,
                   marker: marker, terminator: terminator, enhancer: enhancer,
                   flank_end: flank }.compact
        elements = ORDER.filter_map { |role| element_for(role, chosen[role]) }
        plan_for(elements)
      end

      # One element, or +nil+ when the role was not asked for.
      def element_for(role, name)
        return nil if name.nil?

        part = Parts[name]
        Element.new(part: part, role: role, bases: length_of(part), loaded: part.loaded?)
      end

      # The length to plan with: the sequence's own when it is loaded, the
      # catalogue's hint otherwise.
      def length_of(part) = part.loaded? ? part.sequence.length : part.length_hint

      # Assembles the plan, and the sequence when every part is loaded.
      def plan_for(elements)
        length = elements.sum(&:bases)
        sequence = assemble(elements)
        Plan.new(elements: elements, bases: length, sequence: sequence,
                 warnings: warnings_for(elements, length, sequence),
                 attribution: Parts.attribution(elements.map { |element| element.part.name }.uniq))
      end

      # The cassette's bases, or +nil+ when a part has none.
      def assemble(elements)
        return nil unless elements.all?(&:loaded?)

        Sequence.new(elements.map { |element| element.part.sequence.to_s }.join,
                     id: "cassette-#{elements.map { |element| element.part.name }.join("-")}")
      end

      # What is wrong with the cassette, worst first.
      def warnings_for(elements, length, sequence)
        list = []
        list.concat(composition_warnings(elements))
        list.concat(budget_warnings(length))
        list.concat(sequence_warnings(sequence))
        list
      end

      # Problems with how the cassette is put together.
      def composition_warnings(elements)
        list = []
        roles = elements.map(&:role)
        if roles.include?(:marker) && !roles.include?(:linker)
          list << "a marker follows the coding sequence with no linker: add T2A, or the two " \
                  "proteins are made as one"
        end
        missing = elements.reject(&:loaded?).map { |element| element.part.name }.uniq
        unless missing.empty?
          list << "no sequence loaded for #{missing.join(", ")}, so the cassette is planned " \
                  "but not assembled"
        end
        list
      end

      # Whether the cassette fits where it is likely to go.
      def budget_warnings(length)
        BUDGETS.filter_map do |payload, budget|
          next if length <= budget

          "the cassette is #{length} bp, past the #{budget} bp #{PAYLOAD_LABELS[payload]} " \
            "payload leaves"
        end.first(1)
      end

      # What the assembled sequence itself will cost to make.
      def sequence_warnings(sequence)
        return [] if sequence.nil?

        report = Structure.assess(sequence)
        return [] if report.clean?

        ["the assembled cassette is #{report.difficulty} to synthesise: #{report.warnings.first}"]
      end

      # :call-seq:
      #   selection(marker:, promoter: :EFS, terminator: :SV40_polyA, excisable: false) -> plan
      #
      # The common case: a selection cassette, as small as the catalogue allows,
      # optionally flanked by loxP so it can be removed once selection is done.
      def selection(marker:, promoter: :EFS, terminator: :SV40_polyA, excisable: false)
        build(promoter: promoter, cds: marker, terminator: terminator,
              flank: excisable ? :loxP : nil)
      end
    end
  end
end
