# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../effector"
require_relative "domains"
require_relative "fusion"

module RbBioLab
  module Effector
    # Splitting an editor across two vectors with a split intein, because it
    # does not fit one.
    #
    # The intein is the easy part: Npu DnaE reconstitutes efficiently and is
    # what most published split editors use. The decision is **where to cut**,
    # and the rule that matters is that the split must not fall inside a
    # functional domain. A split through the RuvC domain gives two halves that
    # reconstitute into a protein which does not cut.
    #
    #   plan = RbBioLab::Effector::Split.plan(:SpCas9, at: 574)
    #   plan.safe?          # => true
    #   plan.halves.first.coding_bases
    #
    # What this will not do: it will not claim a split point works. It reports
    # which published split points exist for an enzyme, whether a proposed one
    # falls inside an annotated domain, and what each half would cost to
    # deliver. Whether the halves reconstitute in the user's cells is measured,
    # not predicted.
    module Split
      # The inteins this version designs with.
      INTEINS = {
        "Npu DnaE": { n_residues: 102, c_residues: 36, label: "Nostoc punctiforme DnaE",
                      evidence: :replicated,
                      citation: "Zettler et al. 2009, FEBS Lett 583:909; " \
                                "used in split SpCas9 and split base editors",
                      note: "The usual choice: fast trans-splicing and the one most " \
                            "published split editors use." },
        "Cfa DnaE": { n_residues: 102, c_residues: 37, label: "Consensus fast DnaE",
                      evidence: :published_once,
                      citation: "Stevens et al. 2016, J Am Chem Soc 138:2162",
                      note: "Engineered for speed and tolerance of the flanking residues; " \
                            "worth trying where Npu splices poorly in your context." }
      }.freeze

      # The domain boundaries of the enzymes this version can check a split
      # against, in residue numbers, and the published split points where there
      # are any. A split inside one of these intervals is reported as unsafe.
      ARCHITECTURE = {
        SpCas9: {
          domains: { "RuvC-I" => 1..59, "BH" => 60..93, "REC1" => 94..179,
                     "REC2" => 180..307, "REC1'" => 308..717, "RuvC-II" => 718..765,
                     "HNH" => 775..908, "RuvC-III" => 909..1_098,
                     "PAM-interacting" => 1_099..1_368 },
          published: { 574 => "the split used by split-SpCas9 and by several split base " \
                              "editors (Truong et al. 2015, Nucleic Acids Res 43:6450)",
                       714 => "an alternative split reported for AAV delivery" },
          citation: "Nishimasu et al. 2014, Cell 156:935, for the domain boundaries"
        },
        ABE8e: {
          domains: { "TadA-8e" => 1..166, "linker" => 167..196, "nCas9" => 197..1_564 },
          published: { 770 => "split within nCas9 as used for split adenine base editors" },
          citation: "Richter et al. 2020, Nat Biotechnol 38:883"
        }
      }.freeze

      # Said on every split plan.
      RECONSTITUTION_IS_MEASURED =
        "Whether two halves reconstitute into a working editor in your cells is measured, " \
        "not predicted. Expect lower activity than the unsplit enzyme, measure the editing " \
        "rate of the split construct against the unsplit one in the same cells, and check " \
        "that both halves are delivered to the same cell before reading a low rate as a bad " \
        "split point."

      # One half of a split construct.
      Half = Struct.new(:side, :residues, :intein, :intein_residues, keyword_init: true) do
        # The coding sequence this half needs, with the intein and a stop codon.
        def coding_bases = ((residues + intein_residues) * 3) + 3

        # Whether this half fits a delivery route.
        def fits?(route)
          budget = Fusion.budget(route)
          budget[:bases].zero? || coding_bases <= budget[:bases]
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { side: side, residues: residues, intein: intein, intein_residues: intein_residues,
            coding_bases: coding_bases }
        end
      end

      # A split plan.
      Plan = Struct.new(:enzyme, :position, :intein, :halves, :inside, :published,
                        :claims, :warnings, :advice, keyword_init: true) do
        # True when the split point is one this version has reason to trust:
        # either it falls outside every annotated domain, or somebody has
        # published a working editor split there. A published point inside a
        # domain is trusted over this application's own boundary table, because
        # a split in a tolerant surface loop is exactly the kind of thing a
        # table of domain ranges cannot see.
        def safe? = inside.nil? || published?

        # True when the split point is one somebody has published.
        def published? = !published.nil?

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { enzyme: enzyme, position: position, intein: intein,
            halves: halves.map(&:to_h), inside: inside, published: published,
            safe: safe?, claims: claims.map(&:to_h), warnings: warnings, advice: advice }
        end
      end

      module_function

      # The enzymes whose architecture this version can check a split against.
      def enzymes = ARCHITECTURE.keys

      # The published split points for an enzyme, with what each is.
      def published_points(enzyme)
        ARCHITECTURE.fetch(enzyme.to_sym) do
          raise UnknownComponentError,
                "no domain architecture for #{enzyme.inspect}; known: #{enzymes.join(", ")}"
        end[:published]
      end

      # :call-seq:
      #   Split.plan(enzyme, at:, intein: :"Npu DnaE") -> Plan
      #
      # A split at one position: the two halves with the intein on each, whether
      # the position falls inside an annotated domain, and what each half costs
      # to deliver.
      def plan(enzyme, at:, intein: :"Npu DnaE") # rubocop:disable Naming/MethodParameterName
        architecture = ARCHITECTURE.fetch(enzyme.to_sym) do
          raise UnknownComponentError,
                "no domain architecture for #{enzyme.inspect}; known: #{enzymes.join(", ")}"
        end
        chosen = INTEINS.fetch(intein.to_sym) do
          raise UnknownComponentError, "unknown intein #{intein.inspect}"
        end
        total = Domains[enzyme].residues
        raise ValidationError, "the split point must be inside the protein" unless
          at.positive? && at < total

        build(enzyme: enzyme.to_sym, position: at, intein: intein.to_sym, chosen: chosen,
              architecture: architecture, total: total)
      end

      # :call-seq:
      #   Split.suggest(enzyme, intein: :"Npu DnaE") -> array of Plan
      #
      # The published split points for an enzyme, each as a plan. Published
      # first is the honest default: a point somebody has shown to work is worth
      # more than one this application likes the look of.
      def suggest(enzyme, intein: :"Npu DnaE")
        published_points(enzyme).keys.map { |at| plan(enzyme, at: at, intein: intein) }
      end

      # The domain a position falls inside, or nil.
      def domain_at(enzyme, position)
        ARCHITECTURE.dig(enzyme.to_sym, :domains)
                    &.find { |_, range| range.cover?(position) }&.first
      end

      # The plan itself.
      def build(enzyme:, position:, intein:, chosen:, architecture:, total:)
        inside = architecture[:domains].find { |_, range| range.cover?(position) }&.first
        Plan.new(enzyme: enzyme, position: position, intein: intein,
                 halves: [Half.new(side: :n, residues: position, intein: intein,
                                   intein_residues: chosen[:n_residues]),
                          Half.new(side: :c, residues: total - position, intein: intein,
                                   intein_residues: chosen[:c_residues])],
                 inside: inside, published: architecture[:published][position],
                 claims: claims_for(enzyme: enzyme, position: position, chosen: chosen,
                                    architecture: architecture),
                 warnings: warnings_for(enzyme: enzyme, position: position, inside: inside,
                                        architecture: architecture),
                 advice: advice_for(position: position, inside: inside, architecture: architecture))
      end

      # What can be said about this split, each claim with its level.
      def claims_for(enzyme:, position:, chosen:, architecture:)
        claims = [Evidence.claim("#{chosen[:label]} intein: #{chosen[:n_residues]} residues on " \
                                 "the N half and #{chosen[:c_residues]} on the C half",
                                 chosen[:evidence], source: chosen[:citation]),
                  Evidence.claim("the domain boundaries of #{enzyme} used to check this split",
                                 :replicated, source: architecture[:citation])]
        if (note = architecture[:published][position])
          claims << Evidence.claim("position #{position} is a published split point: #{note}",
                                   :published_once, source: note)
        end
        claims
      end

      # Everything the designer has to be told.
      def warnings_for(enzyme:, position:, inside:, architecture:)
        warnings = [RECONSTITUTION_IS_MEASURED]
        if inside && architecture[:published].key?(position)
          warnings << "Position #{position} falls inside the #{inside} domain of #{enzyme} as " \
                      "this application draws the boundaries, but it is a published split " \
                      "point, so the cut is in a surface loop the domain tolerates. The " \
                      "published arrangement is the one to copy."
        elsif inside
          warnings << "Position #{position} falls inside the #{inside} domain of #{enzyme}. Two " \
                      "halves split through a functional domain can reconstitute into a " \
                      "protein that does not work, and a dead editor from a bad split point " \
                      "looks exactly like a dead editor from a bad guide."
        end
        unless architecture[:published].key?(position)
          warnings << "No published split at position #{position}. The published points for " \
                      "#{enzyme} are #{architecture[:published].keys.join(", ")}; a point of " \
                      "your own needs its own comparison against the unsplit enzyme."
        end
        warnings
      end

      # What to do next.
      def advice_for(position:, inside:, architecture:)
        advice = []
        if inside && !architecture[:published].key?(position)
          nearest = architecture[:domains].values.map(&:last).reject { |edge| edge >= position }.max
          if nearest
            advice << "The nearest boundary below #{position} is residue #{nearest}; splitting " \
                      "between domains rather than through one is the first thing to try."
          end
        end
        advice << "Deliver both halves to the same cell: a half-transduced cell has no editor " \
                  "at all, and a low editing rate may be a delivery result rather than a " \
                  "splicing one."
        advice << "Each half needs its own promoter and polyA, which come out of the same " \
                  "cargo budget as the coding sequence."
        advice
      end

      private_class_method :build, :claims_for, :warnings_for, :advice_for
    end
  end
end
