# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../sequence"
require_relative "../epigenome/cell_type"
require_relative "../epigenome/methylation"
require_relative "../epigenome/neighbourhood"
require_relative "../epigenome/promoter"
require_relative "../epigenome/writers"
require_relative "../safety/gate"
require_relative "guide_finder"
require_relative "scoring"

module RbBioLab
  module Design
    # Writing and erasing a mark: methylation, histone modifications, and the
    # architecture a boundary holds up.
    #
    # The planner in EpigenomeEdit places an effector that recruits the
    # transcription machinery. This one places an effector that **changes the
    # chromatin itself**, which raises three questions that one does not:
    #
    # * How many CpGs are in reach, and how many of them have to carry the mark
    #   for the effect to hold. Published numbers here are thin, so the estimate
    #   carries its evidence level and says what it rests on.
    # * How far the mark spreads, and therefore which neighbouring genes are
    #   inside the intervention. That list is produced without being asked for.
    # * Whether the design is choosing durability or reversibility, which is a
    #   choice and is recorded as one.
    #
    #   plan = RbBioLab::Design::MarkEdit.plan(
    #     sequence, writer: :CRISPRoff, cell_type: :k562, gene: "MYOD1",
    #     chromosome: "chr11", offset: 17_740_000, start_sites: sites
    #   )
    #   plan.density.cpgs        # => 48
    #   plan.neighbours.first    # => the nearest gene inside the spread
    #
    # What this module will not do: it will not call a silencing permanent, it
    # will not predict how much expression moves, and it will not treat a
    # mitotically heritable effect as anything to do with inheritance between
    # people. The safety gate runs in front of it, and the germline refusal is
    # not reduced by the fact that nothing is cut.
    module MarkEdit
      # How many methylated CpGs in the promoter the literature associates with
      # silencing, as a fraction of those present. This is the thinnest number
      # in the module and it is labelled as such everywhere it appears.
      SILENCING_FRACTION = 0.6

      # Below this many CpGs in reach, a methylation design is reported as
      # unlikely to have anything to write on.
      SPARSE = 10

      # Said wherever the fraction above is used.
      ESTIMATE_IS_THIN =
        "How many methylated CpGs it takes to hold a gene down is not settled. The figure " \
        "used here is a rule of thumb from promoter-methylation studies, not a measurement " \
        "of this locus, and it is reported as inferred for that reason. Measure the " \
        "methylation you achieved rather than assuming the design reached this number."

      # What the sequence in reach of the effector holds.
      Density = Struct.new(:chromosome, :start, :stop, :cpgs, :ratio, :island, :needed,
                           keyword_init: true) do
        # True when the window is a CpG island by the usual criteria.
        def island? = !!island

        # True when there is little for a methyltransferase to write on.
        def sparse? = cpgs < SPARSE

        # The window as a person reads it.
        def locus = "#{chromosome}:#{start + 1}-#{stop}"

        # Hash form for reports, the command line and the windows.
        def to_h
          { chromosome: chromosome, start: start, stop: stop, cpgs: cpgs,
            ratio: ratio.round(3), island: island?, needed: needed, sparse: sparse? }
        end
      end

      # A plan: the writer, where it would act, what it has to work with, who
      # else is inside the intervention, and the durability choice it makes.
      Plan = Struct.new(:writer, :target, :cell_type, :guides, :density, :neighbours,
                        :claims, :warnings, :advice, keyword_init: true) do
        # Hash form for reports, +--json+ and the windows.
        def to_h
          { writer: writer.name, action: writer.action, target: target, cell_type: cell_type,
            guides: guides.map(&:to_h), density: density&.to_h,
            neighbours: neighbours.map(&:to_h), claims: claims.map(&:to_h),
            warnings: warnings, advice: advice, model_version: Scoring::MODEL_VERSION }
        end
      end

      module_function

      # :call-seq:
      #   MarkEdit.plan(sequence, writer:, cell_type:, gene: nil, chromosome: "seq",
      #                 offset: 0, position: nil, start_sites: [], domains: [],
      #                 nuclease: :SpCas9, top: nil) -> Plan
      #
      # Guides for a writer or eraser, with the CpG density in reach, the genes
      # inside the mark's spread, and the durability the choice of writer makes.
      # +position+ is the genomic position the mark is aimed at, and defaults
      # to the middle of the sequence given.
      def plan(sequence, writer:, cell_type:, gene: nil, chromosome: "seq", offset: 0,
               position: nil, start_sites: [], domains: [], nuclease: :SpCas9, top: nil)
        chosen = resolve(writer)
        Safety::Gate.enforce!(gene: gene, context: cell_type,
                              intent: "epigenome #{chosen.action} with #{chosen.name}")
        biosample = Epigenome::CellType.require!(cell_type)
        bases = coerce(sequence)
        aim = position || (offset + (bases.to_s.length / 2))
        build(chosen, bases, biosample,
              gene: gene, chromosome: chromosome, offset: offset, aim: aim,
              start_sites: start_sites, domains: domains, nuclease: nuclease, top: top)
      end

      # :call-seq:
      #   MarkEdit.boundary_plan(domains, start_sites, cell_type:, chromosome:,
      #                          position:, gene: nil) -> Hash
      #
      # What targeting a contact-domain boundary or a CTCF site means: every
      # gene inside the domain, because a boundary is shared by all of them.
      # This answers with the list and the sentences, and designs no guide: a
      # boundary design is a decision to make before it is a guide to pick.
      def boundary_plan(domains, start_sites, cell_type:, chromosome:, position:, gene: nil)
        Safety::Gate.enforce!(gene: gene, context: cell_type,
                              intent: "epigenome architecture change at a domain boundary")
        biosample = Epigenome::CellType.require!(cell_type)
        neighbours = Epigenome::Neighbourhood.in_domain(domains, start_sites,
                                                        chromosome: chromosome, position: position)
        { cell_type: biosample.name, position: "#{chromosome}:#{position + 1}",
          neighbours: neighbours,
          claims: Epigenome::Neighbourhood.claims(neighbours, cell_type: biosample.name,
                                                              kind: :domain),
          warnings: Epigenome::Neighbourhood.notes(:domain) +
            [Epigenome::Architecture::BOUNDARY_WARNING],
          advice: ["Measure every gene listed, not the target alone.",
                   "A boundary change redistributes contacts; expect a change in which " \
                   "enhancer reaches which promoter rather than a gene switching off.",
                   "Confirm the boundary exists in your own cells before moving it: domain " \
                   "calls differ between cell types and between resolutions."] }
      end

      # :call-seq:
      #   MarkEdit.density(sequence, chromosome:, start:) -> Density
      #
      # The CpGs in a stretch of sequence, the observed-over-expected ratio,
      # whether it is an island, and how many sites the rule of thumb would ask
      # to be methylated. Reported for any writer, because a methylation design
      # with nothing to write on is the commonest way one of these fails.
      def density(sequence, chromosome: "seq", start: 0)
        bases = coerce(sequence).to_s.upcase
        cpgs = bases.scan("CG").length
        Density.new(chromosome: chromosome, start: start, stop: start + bases.length,
                    cpgs: cpgs, ratio: Epigenome::Methylation.cpg_ratio(bases),
                    island: Epigenome::Methylation.island?(bases),
                    needed: (cpgs * SILENCING_FRACTION).ceil)
      end

      # The writer, from a name or a Writer.
      def resolve(writer)
        writer.is_a?(Epigenome::Writers::Writer) ? writer : Epigenome::Writers[writer]
      end

      # The sequence as a Sequence, whatever it arrived as.
      def coerce(sequence) = sequence.is_a?(Sequence) ? sequence : Sequence.new(sequence)

      # The plan itself, once everything it needs has been resolved.
      def build(writer, bases, biosample, gene:, chromosome:, offset:, aim:, start_sites:,
                domains:, nuclease:, top:)
        placed = guides_near(bases, writer, aim, offset: offset, nuclease: nuclease, top: top)
        reach = Epigenome::Writers.spread_around(writer, aim)
        window = density(window_of(bases, offset, reach), chromosome: chromosome,
                                                          start: [reach.first, offset].max)
        neighbours = Epigenome::Neighbourhood.in_spread(writer, start_sites,
                                                        chromosome: chromosome, position: aim)
        Plan.new(writer: writer, target: "#{gene || "the target"} at #{chromosome}:#{aim + 1}",
                 cell_type: biosample.name, guides: placed, density: window,
                 neighbours: neighbours,
                 claims: claims_for(writer, window, neighbours, biosample, domains),
                 warnings: warnings_for(writer, window, neighbours),
                 advice: Epigenome::Writers.durability_choice(writer) + advice_for(writer, window))
      end

      # Candidates inside the distance the mark reaches, nearest the aim first.
      def guides_near(bases, writer, aim, offset:, nuclease:, top:)
        reach = Epigenome::Writers.spread_around(writer, aim)
        found = GuideFinder.new.candidates(bases, nuclease: nuclease).filter_map do |guide|
          position = offset + ((guide.start + guide.stop) / 2)
          next unless reach.cover?(position)

          Placement.new(guide: guide, distance: position - aim,
                        on_target: Scoring.on_target(guide))
        end
        ranked = found.sort_by { |item| [item.distance.abs, -item.on_target] }
        top ? ranked.first(top) : ranked
      end

      # One guide placed against the position the mark is aimed at.
      Placement = Struct.new(:guide, :distance, :on_target, keyword_init: true) do
        # Hash form for reports, the command line and the windows.
        def to_h
          { spacer: guide.spacer.to_s, pam: guide.pam, strand: guide.strand,
            start: guide.start + 1, distance: distance, on_target: on_target.round(4) }
        end
      end

      # The stretch of the given sequence that falls inside the mark's reach.
      def window_of(bases, offset, reach)
        text = bases.to_s
        first = [reach.first - offset, 0].max
        last = [reach.last - offset, text.length].min
        last > first ? text[first...last] : text
      end

      # What can be said about this plan, each claim with its level.
      def claims_for(writer, window, neighbours, biosample, domains)
        claims = [writer.claim,
                  Evidence.claim("#{window.cpgs} CpG(s) in reach of the effector, " \
                                 "observed-over-expected #{window.ratio.round(2)}" \
                                 "#{", which meets the CpG island criteria" if window.island?}",
                                 :measured_here, source: "the sequence given",
                                                 biosample: biosample.name)]
        if writer.action == :methylate
          claims << Evidence.claim("roughly #{window.needed} of those CpGs would carry the mark " \
                                   "at the fraction promoter-methylation studies associate with " \
                                   "silencing", :inferred,
                                   source: "rule of thumb; see MarkEdit::ESTIMATE_IS_THIN")
        end
        claims.concat(Epigenome::Neighbourhood.claims(neighbours, cell_type: biosample.name))
        if Array(domains).empty?
          claims << Evidence.claim("no contact domains were given, so nothing here says what " \
                                   "else shares this domain", :inferred,
                                   source: "absence of a domain file")
        end
        claims
      end

      # Everything the designer has to be told before running this.
      def warnings_for(writer, window, neighbours)
        notes = [Epigenome::Writers::NOT_PERMANENT]
        notes << Epigenome::Writers::MITOTIC_NOT_MEIOTIC if writer.heritable?
        notes << Epigenome::Effectors::NO_FOLD_CHANGE
        notes << Epigenome::Effectors::NO_BREAK_IS_NOT_NO_RISK
        notes << ESTIMATE_IS_THIN if writer.action == :methylate
        notes.concat(Epigenome::Neighbourhood.notes(:spread)) unless neighbours.empty?
        if writer.action == :methylate && window.sparse?
          notes << "Only #{window.cpgs} CpG(s) are in reach: a methyltransferase has little to " \
                   "write on here, and a design that reports no effect may have had no " \
                   "substrate rather than no activity."
        end
        notes
      end

      # What to do next.
      def advice_for(writer, window)
        advice = ["Measure the mark itself as well as the expression: bisulphite sequencing " \
                  "or a mark-specific assay over the window, in the cells you will use."]
        if writer.action == :methylate && window.island?
          advice << "The window meets the CpG island criteria, which is what these systems " \
                    "were characterised on; the shores either side of it carry much of the " \
                    "tissue-specific difference, so measure them too."
        end
        advice << "Tile several guides across the window: the mark is written around where " \
                  "dCas9 sits, so placement sets what is covered."
        advice
      end

      private_class_method :resolve, :coerce, :build, :guides_near, :window_of, :claims_for,
                           :warnings_for, :advice_for
    end
  end
end
