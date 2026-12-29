# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../effector"
require_relative "domains"

module RbBioLab
  module Effector
    # A fusion protein laid out: which domains, in what order, with what
    # linkers, and what it will cost to deliver.
    #
    # The layout is the design. Domain order changes activity — a deaminase
    # N-terminal to the nickase is not the same editor as one C-terminal to it —
    # and the cargo budget decides whether the construct can be delivered at all.
    # So this module answers with an arrangement, its length in residues and in
    # bases, and what that length means for each delivery route.
    #
    #   plan = RbBioLab::Effector::Fusion.design(
    #     enzyme: :dCas9, effector: :KRAB, linker: :XTEN
    #   )
    #   plan.coding_bases      # => 4_413
    #   plan.fits?(:aav)       # => false
    #
    # No sequence is assembled here: the catalogue holds lengths, and the
    # residues come from the user's own files. A layout is still useful without
    # them, which is why this answers either way and says which it is doing.
    module Fusion
      # The cargo each delivery route can carry, in bases of coding sequence,
      # with what the figure is.
      BUDGETS = {
        aav: { bases: 3_500, note: "AAV packages about 4.7 kb in total, and the ITRs, a " \
                                   "promoter and a polyA take roughly 1.2 kb of it, so about " \
                                   "3.5 kb is left for the editor's own coding sequence. A " \
                                   "4.1 kb enzyme does not fit a single vector by itself, " \
                                   "which is why split editors exist." },
        lentivirus: { bases: 9_000, note: "Lentivirus carries far more, at the cost of " \
                                          "integration." },
        mrna: { bases: 12_000, note: "mRNA has no hard packaging limit; length costs yield " \
                                     "and stability instead." },
        rnp: { bases: 0, note: "An RNP delivers the protein itself: no coding sequence is " \
                               "delivered and this budget does not apply." },
        plasmid: { bases: 20_000, note: "A plasmid carries almost anything; transfection " \
                                        "efficiency becomes the limit." }
      }.freeze

      # Said wherever a domain order is reported.
      ORDER_MATTERS =
        "Domain order changes activity. A deaminase placed N-terminal to the nickase is not " \
        "the same editor as one placed C-terminal to it, and a published construct's order " \
        "is part of the result it reported. Where you depart from the published arrangement, " \
        "treat the construct as untested."

      # One element of the layout, in order.
      Element = Struct.new(:kind, :name, :label, :residues, keyword_init: true) do
        # Hash form for reports, the command line and the windows.
        def to_h = { kind: kind, name: name, label: label, residues: residues }
      end

      # A laid-out fusion.
      Layout = Struct.new(:elements, :residues, :notes, :claims, :advice, keyword_init: true) do
        # The coding sequence this many residues needs, in bases, with the stop
        # codon.
        def coding_bases = (residues * 3) + 3

        # Whether the construct's coding sequence fits a delivery route.
        def fits?(route)
          budget = BUDGETS.fetch(route.to_sym) do
            raise UnknownComponentError, "unknown route #{route.inspect}"
          end
          return true if budget[:bases].zero?

          coding_bases <= budget[:bases]
        end

        # The routes it fits, in the order the budgets are declared.
        def routes = BUDGETS.keys.select { |route| fits?(route) }

        # The layout as one line, the way a person writes a construct.
        def to_s = elements.map { |element| element.label || element.name }.join("–")

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { layout: to_s, elements: elements.map(&:to_h), residues: residues,
            coding_bases: coding_bases, routes: routes, notes: notes,
            claims: claims.map(&:to_h), advice: advice }
        end
      end

      module_function

      # :call-seq:
      #   Fusion.design(enzyme:, effector: nil, linker: :XTEN, localisation: :bpNLS,
      #                 tags: [], control: nil, effector_first: false) -> Layout
      #
      # Lays out a fusion. +localisation+ is placed at both termini when it is a
      # nuclear-localisation signal, which is the arrangement most published
      # editors use and measurably better than one copy.
      def design(enzyme:, effector: nil, linker: :XTEN, localisation: :bpNLS, tags: [],
                 control: nil, effector_first: false)
        parts = assemble(enzyme: enzyme, effector: effector, linker: linker,
                         localisation: localisation, tags: tags, control: control,
                         effector_first: effector_first)
        residues = parts.sum { |element| element.residues.to_i }
        Layout.new(elements: parts, residues: residues,
                   notes: notes_for(parts, effector, localisation),
                   claims: claims_for(parts),
                   advice: advice_for(residues, parts))
      end

      # :call-seq:
      #   Fusion.budget(route) -> Hash
      #
      # What a delivery route can carry, and what the figure actually means.
      def budget(route)
        BUDGETS.fetch(route.to_sym) do
          raise UnknownComponentError,
                "unknown route #{route.inspect}; known: #{BUDGETS.keys.join(", ")}"
        end
      end

      # The elements of the layout, in order.
      def assemble(enzyme:, effector:, linker:, localisation:, tags:, control:, effector_first:)
        chain = []
        chain << element_for(:localisation, localisation) if localisation
        chain.concat(Array(tags).map { |tag| element_for(:tag, tag) })
        chain << element_for(:control, control) if control
        core = [element_for(:enzyme, enzyme)]
        if effector
          core = if effector_first
                   [element_for(:effector, effector)] + core
                 else
                   core + [element_for(:effector, effector)]
                 end
          core.insert(1, linker_element(linker))
        end
        chain.concat(core)
        chain << element_for(:localisation, localisation) if localisation
        chain
      end

      # One catalogued domain as an element of the layout.
      def element_for(kind, name)
        domain = Domains[name]
        unless domain.role == kind || (kind == :enzyme && domain.role == :enzyme)
          raise ValidationError,
                "#{name} is a #{domain.role} domain, not a #{kind}: check the arrangement."
        end

        Element.new(kind: kind, name: domain.name, label: domain.label.split(" (").first,
                    residues: domain.residues)
      end

      # One linker as an element of the layout.
      def linker_element(name)
        linker = Domains.linker(name)
        Element.new(kind: :linker, name: name.to_sym,
                    label: "#{name} linker", residues: linker[:residues])
      end

      # What the designer has to be told about this arrangement.
      def notes_for(parts, effector, localisation)
        notes = [ORDER_MATTERS, Domains::NO_SEQUENCE]
        if localisation == :bpNLS && parts.count { |part| part.name == :bpNLS } == 2
          notes << "A nuclear-localisation signal is placed at both termini, which is the " \
                   "arrangement most published editors use and better than one copy."
        end
        if effector
          notes << "The linker is a design decision, not padding: a flexible linker lets the " \
                   "two domains find each other, a rigid one holds them apart."
        end
        unloaded = parts.map(&:name).uniq.reject do |name|
          Domains::LINKERS.key?(name) || Domains[name].loaded?
        rescue UnknownComponentError
          true
        end
        unless unloaded.empty?
          notes << "No sequence is loaded for #{unloaded.join(", ")}: this is a layout and a " \
                   "length, not an assembled construct."
        end
        notes
      end

      # One claim per catalogued domain in the layout, each with its source and
      # its licence, because those travel with any construct built from it.
      def claims_for(parts)
        parts.map(&:name).uniq.filter_map do |name|
          next if Domains::LINKERS.key?(name)

          Domains.claim(name)
        end
      end

      # What to do next, given the size this came to.
      def advice_for(residues, parts)
        bases = (residues * 3) + 3
        advice = ["#{residues} residues, #{bases} bases of coding sequence before the " \
                  "promoter, polyA and any regulatory elements."]
        if bases > BUDGETS[:aav][:bases]
          advice << "This does not fit an AAV: #{BUDGETS[:aav][:note]} Either split it with " \
                    "an intein, use a smaller enzyme such as SaCas9, or deliver it as mRNA " \
                    "or an RNP."
        end
        if parts.any? { |part| part.kind == :control }
          advice << "A degron ends the exposure, which matters most where the mark is " \
                    "supposed to outlast the effector: measure how long the effector is " \
                    "actually present, not how long the ligand was absent."
        end
        advice << "Optimise the coding sequence for the cells you will use, and check it for " \
                  "cryptic splice sites before ordering."
        advice
      end

      private_class_method :assemble, :element_for, :linker_element, :notes_for, :claims_for,
                           :advice_for
    end
  end
end
