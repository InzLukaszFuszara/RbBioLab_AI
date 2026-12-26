# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "../sequence"
require_relative "prime_editor"

module RbBioLab
  module Design
    # Large insertions with a serine integrase: writing a landing site, then
    # letting an enzyme put a whole cassette into it.
    #
    # Homology-directed repair falls away as the insert grows and fails
    # altogether in cells that do not divide. A serine integrase has no such
    # limit: it recombines two short sites, **attB** and **attP**, in one step,
    # in any direction, with no double-strand break left behind and no host
    # factors. What it needs is a landing site in the genome, and that is what
    # PASTE supplies — a prime editor writes the ~46-base attB, then the
    # integrase drops the cargo into it.
    #
    #   plan = RbBioLab::Design::Integrase.plan(sequence, position: 300,
    #                                           cargo_length: 4_000)
    #   plan.steps.first.description   # => "Write the Bxb1 attB site ..."
    #   plan.pseudo_sites.length       # => 0
    #
    # The design question this module answers is not whether the integrase
    # works — it does — but **where else in the genome it could act**. Serine
    # integrases recombine degenerate pseudo-sites, so the planner scans the
    # sequence it is given for near-matches to the core and reports every one.
    module Integrase
      # One serine integrase system.
      System = Struct.new(:name, :att_b, :att_p, :core, :orthogonal, :cargo_limit,
                          :reference, :note, keyword_init: true) do
        # Length of the landing site a prime editor has to write.
        def att_b_length = att_b.length

        # Hash form for reports, the CLI and the GUI.
        def to_h
          {
            name: name, att_b: att_b, att_p: att_p, core: core, orthogonal: orthogonal,
            cargo_limit: cargo_limit, reference: reference, note: note
          }
        end
      end

      # The systems this version designs for. The sites are the minimal
      # functional versions used in mammalian work; the core dinucleotide is
      # where the strand exchange happens and sets the orientation.
      REGISTRY = {
        Bxb1: System.new(
          name: :Bxb1, core: "GT",
          att_b: "GGCTTGTCGACGACGGCGGTCTCCGTCGTCAGGATCAT",
          att_p: "GTCGTGGTTTGTCTGGTCAACCACCGCGGTCTCAGTGGTGTACGGTACAAACCCA",
          orthogonal: true, cargo_limit: 36_000,
          reference: "Ghosh et al. 2003; Yarnall et al. 2023 (PASTE)",
          note: "The workhorse: efficient, unidirectional, and its sites are short enough " \
                "for a prime editor to write."
        ),
        PhiC31: System.new(
          name: :PhiC31, core: "TT",
          att_b: "GTGCCAGGGCGTGCCCTTGGGCTCCCCGGGCGCG",
          att_p: "GTAGTGCCCCAACTGGGGTAACCTTTGAGTTCTCTCAGTTGGGGG",
          orthogonal: false, cargo_limit: 20_000,
          reference: "Thorpe and Smith 1998; Chalberg et al. 2006",
          note: "Well characterised, but recombines human pseudo-attP sites, so it needs an " \
                "off-target integration assay."
        ),
        Bxb1_GA: System.new(
          name: :Bxb1_GA, core: "GA",
          att_b: "GGCTTGTCGACGACGGCGGTCTCCGAGTCAGGATCAT",
          att_p: "GTCGTGGTTTGTCTGGTCAACCACCGCGGTCTCAGAGGTGTACGGTACAAACCCA",
          orthogonal: true, cargo_limit: 36_000,
          reference: "Jusiak et al. 2019",
          note: "A core variant that does not cross-react with wild-type Bxb1: use both to " \
                "put two cassettes in without them swapping."
        )
      }.freeze

      # One step of the protocol a plan describes.
      Step = Struct.new(:order, :description, :reagents, :pegrna, keyword_init: true) do
        # Hash form for reports.
        def to_h
          { order: order, description: description, reagents: reagents,
            pegrna: pegrna&.to_h }
        end
      end

      # A place in the sequence where the integrase could also act.
      PseudoSite = Struct.new(:position, :strand, :sequence, :identity, keyword_init: true) do
        # Hash form for reports.
        def to_h
          { position: position, strand: strand, sequence: sequence, identity: identity.round(3) }
        end
      end

      # A whole large-insertion plan.
      Plan = Struct.new(:system, :position, :cargo_length, :steps, :pseudo_sites, :warnings,
                        keyword_init: true) do
        # True when nothing in the sequence looks like a second landing site.
        def unique_landing? = pseudo_sites.empty?

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            system: system.name, position: position, cargo_length: cargo_length,
            steps: steps.map(&:to_h), pseudo_sites: pseudo_sites.map(&:to_h),
            warnings: warnings
          }
        end
      end

      # How much of the att site a near-match must share to be reported.
      PSEUDO_SITE_IDENTITY = 0.7

      module_function

      # Names of the registered systems.
      def names = REGISTRY.keys

      # :call-seq:
      #   Integrase[name] -> System
      #
      # Looks up a registered system. Raises UnknownComponentError otherwise.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown integrase #{name.inspect}; known: #{names.join(", ")}"
        end
      end

      # :call-seq:
      #   Integrase.plan(sequence, position:, cargo_length:, system: :Bxb1, **options) -> Plan
      #
      # The two-step PASTE-style protocol for putting +cargo_length+ bases into
      # +sequence+ at +position+: write the attB landing site with a prime
      # editor, then recombine the attP donor into it. +options+ are passed to
      # PrimeEditor.design for the pegRNA that writes the site.
      def plan(sequence, position:, cargo_length:, system: :Bxb1, **options)
        chosen = system.is_a?(System) ? system : self[system]
        text = sequence.to_s.upcase
        unless position.between?(0, text.length)
          raise SequenceError, "position #{position} is outside the sequence"
        end

        pegrna = landing_site_pegrna(sequence, position, chosen, options)
        Plan.new(system: chosen, position: position, cargo_length: Integer(cargo_length),
                 steps: steps_for(chosen, position, cargo_length, pegrna),
                 pseudo_sites: pseudo_sites(text, chosen),
                 warnings: warnings_for(chosen, cargo_length, pegrna, text))
      end

      # :call-seq:
      #   Integrase.pseudo_sites(sequence, system) -> array of PseudoSite
      #
      # Every place in the sequence that resembles the system's attP closely
      # enough for the integrase to act on it, on either strand. A pseudo-site
      # is where an unwanted cassette ends up, so these are reported whether or
      # not the plan looks otherwise clean.
      def pseudo_sites(sequence, system)
        system = self[system] unless system.is_a?(System)
        text = sequence.to_s.upcase
        probe = system.att_p
        found = scan_strand(text, probe, :plus)
        reverse = Sequence.new(text).reverse_complement.to_s
        found + scan_strand(reverse, probe, :minus, text.length)
      end

      # Near-matches to the probe on one strand.
      def scan_strand(text, probe, strand, length = nil)
        window = probe.length
        return [] if text.length < window

        (0..(text.length - window)).filter_map do |index|
          identity = identity_of(text[index, window], probe)
          next if identity < PSEUDO_SITE_IDENTITY

          position = strand == :plus ? index : length - index - window
          PseudoSite.new(position: position, strand: strand, sequence: text[index, window],
                         identity: identity)
        end
      end

      # Fraction of positions two equal-length strings share.
      def identity_of(left, right)
        matches = left.each_char.with_index.count { |base, index| base == right[index] }
        matches.to_f / right.length
      end

      # The pegRNA that writes the landing site, or +nil+ when none reaches it.
      def landing_site_pegrna(sequence, position, system, options)
        edit = PrimeEditor.insertion(position: position, sequence: system.att_b)
        PrimeEditor.design(sequence, edit: edit, **options.merge(top: 1)).first
      rescue SequenceError
        nil
      end

      # The protocol itself.
      def steps_for(system, position, cargo_length, pegrna)
        [
          Step.new(order: 1, pegrna: pegrna,
                   description: "Write the #{system.name} attB site " \
                                "(#{system.att_b_length} bp) at position #{position + 1} with a " \
                                "prime editor, then genotype the landing site before going on.",
                   reagents: ["PEmax or PE6 prime editor", "pegRNA carrying the attB template",
                              "PE3 nicking guide where one is available"]),
          Step.new(order: 2, pegrna: nil,
                   description: "Deliver the #{system.name} integrase with a donor carrying attP " \
                                "and the #{cargo_length} bp cargo; recombination is " \
                                "unidirectional, so the cassette cannot come back out.",
                   reagents: ["#{system.name} integrase mRNA", "attP donor plasmid or minicircle"]),
          Step.new(order: 3, pegrna: nil,
                   description: "Confirm the junctions on both sides by PCR across attL and " \
                                "attR, and look for cargo at pseudo-sites by targeted " \
                                "sequencing or by an unbiased integration-site assay.",
                   reagents: ["junction primers", "integration-site assay"])
        ]
      end

      # What counts against the plan.
      def warnings_for(system, cargo_length, pegrna, text)
        warnings = []
        if pegrna.nil?
          warnings << "no pegRNA in this sequence can write the #{system.att_b_length} bp attB " \
                      "site at that position; move the landing site or widen the sequence"
        end
        if cargo_length > system.cargo_limit
          warnings << "the cargo is #{cargo_length} bp, past the #{system.cargo_limit} bp this " \
                      "system is characterised for"
        end
        unless system.orthogonal
          warnings << "#{system.name} is not orthogonal to the wild-type system; do not use it " \
                      "alongside another #{system.core} core"
        end
        pseudo = pseudo_sites(text, system)
        unless pseudo.empty?
          warnings << "#{pseudo.length} pseudo-site(s) in this sequence resemble attP; the cassette " \
                      "can land there instead"
        end
        warnings
      end

      private_class_method :scan_strand, :identity_of, :landing_site_pegrna, :steps_for,
                           :warnings_for
    end
  end
end
