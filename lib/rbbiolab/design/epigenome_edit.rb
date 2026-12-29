# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../sequence"
require_relative "../epigenome/cell_type"
require_relative "../epigenome/effectors"
require_relative "../epigenome/promoter"
require_relative "../safety/gate"
require_relative "guide_finder"
require_relative "scoring"

module RbBioLab
  module Design
    # Epigenome editing as a modality of its own: repressing or activating a
    # gene without cutting it.
    #
    # A nuclease design asks where to cut. This one asks **where to land**: an
    # effector works inside a window measured from the transcription start site,
    # or over the element it is meant to mark, and a guide outside that window
    # does nothing however well it scores as a guide. So the geometry here is
    # the design, and the sequence score is a tie-breaker inside it.
    #
    #   plan = RbBioLab::Design::EpigenomeEdit.plan(
    #     sequence, site: tss, effector: :"ZIM3-KRAB", cell_type: :k562,
    #     gene: "MYOD1", offset: 17_740_000
    #   )
    #   plan.guides.first.distance   # => 42
    #   plan.warnings                # the ambiguity and no-break warnings
    #
    # Three things this module will not do. It will not promise a fold-change,
    # because that belongs to a locus in a cell type at a delivery dose, none of
    # which it knows. It will not treat "no double-strand break" as "no risk":
    # the sentence saying so is on every answer. And the safety gate runs in
    # front of it exactly as it runs in front of a nuclease design — a germline
    # context is refused here too, and the fact that no break is made is not a
    # mitigating circumstance for heritable editing.
    module EpigenomeEdit
      # How far apart guides in a tiling panel have to be before they are
      # testing different positions rather than the same one.
      SPACING = 25

      # The dose question an activator poses, said on every activation answer.
      GRADED =
        "Activation is graded, not switched: the question is how much, not whether. Expect " \
        "to titrate the effector and the number of guides and to measure the level you " \
        "reach, rather than to confirm an on state."

      # Said on every repression answer.
      SPREAD =
        "Repression can spread beyond the gene aimed at. Check what sits within a few " \
        "kilobases of the start site, and measure a neighbour as well as the target."

      # One guide placed against a start site or an element.
      Placement = Struct.new(:guide, :distance, :in_window, :in_optimum, :on_target,
                             :score, :notes, keyword_init: true) do
        # True when the guide lands where the effector can work at all.
        def in_window? = !!in_window

        # True when it lands in the part of the window that worked best.
        def in_optimum? = !!in_optimum

        # Hash form for reports, the command line and the windows.
        def to_h
          { spacer: guide.spacer.to_s, pam: guide.pam, strand: guide.strand,
            start: guide.start + 1, distance: distance, in_window: in_window?,
            in_optimum: in_optimum?, on_target: on_target.round(4),
            score: score.round(4), notes: notes }
        end
      end

      # A plan: one effector, the guides placed for it, and everything the
      # designer has to be told before using them.
      Plan = Struct.new(:effector, :target, :cell_type, :guides, :claims, :warnings,
                        :advice, :verdict, keyword_init: true) do
        # The guides that land inside the effector's window.
        def usable = guides.select(&:in_window?)

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { effector: effector.name, mode: effector.mode, target: target,
            cell_type: cell_type, guides: guides.map(&:to_h),
            claims: claims.map(&:to_h), warnings: warnings, advice: advice,
            model_version: Scoring::MODEL_VERSION }
        end
      end

      module_function

      # :call-seq:
      #   EpigenomeEdit.plan(sequence, site:, effector:, cell_type:, gene: nil,
      #                      offset: 0, nuclease: :SpCas9, top: nil,
      #                      window_only: true, panel: nil) -> Plan
      #
      # Guides placed against one transcription start site. +site+ is a
      # Promoter::Site and +offset+ the genomic position of the first base of
      # +sequence+, so that the site's coordinate and the guides' coordinates
      # are in the same system. With +panel+ given, the guides are spread across
      # the window instead of clustered on its best point, because that is how
      # these experiments are actually run.
      def plan(sequence, site:, effector:, cell_type:, gene: nil, offset: 0,
               nuclease: :SpCas9, top: nil, window_only: true, panel: nil)
        chosen = resolve(effector)
        verdict = gate(gene || site.gene, cell_type, chosen)
        biosample = Epigenome::CellType.require!(cell_type)
        placed = place_all(sequence, chosen, site, offset, nuclease)
        placed = placed.select(&:in_window?) if window_only
        placed = panel ? spread(placed, panel) : rank(placed, top)
        Plan.new(effector: chosen, target: "#{site.gene} start site at #{site.locus}",
                 cell_type: biosample.name, guides: placed,
                 claims: [chosen.claim, site.claim], warnings: warnings_for(chosen, site),
                 advice: advice_for(chosen, placed), verdict: verdict)
      end

      # :call-seq:
      #   EpigenomeEdit.element_plan(sequence, element:, effector:, cell_type:,
      #                              gene: nil, offset: 0, **options) -> Plan
      #
      # Guides placed over a regulatory element rather than a promoter, for the
      # genes whose promoter is not the lever. +element+ is an
      # Epigenome::Interval, from a cCRE file or from an element-gene link.
      #
      # An activator is only offered here if it has been shown to work at a
      # distance: VP64, VPR, SAM and SunTag were characterised at promoters, and
      # offering them for an enhancer would be this application inventing a
      # result. Repression from an enhancer is a different matter — a repressor
      # at an element blocks what the element does — so repressors are allowed.
      def element_plan(sequence, element:, effector:, cell_type:, gene: nil, offset: 0,
                       nuclease: :SpCas9, top: nil)
        chosen = resolve(effector)
        raise ValidationError, distal_refusal(chosen) unless
          Epigenome::Effectors.fits?(chosen.name, :enhancer)

        verdict = gate(gene, cell_type, chosen)
        biosample = Epigenome::CellType.require!(cell_type)
        placed = place_in_element(sequence, chosen, element, offset, nuclease)
        Plan.new(effector: chosen, target: "#{element.name || "element"} at #{element.locus}",
                 cell_type: biosample.name, guides: rank(placed, top),
                 claims: [chosen.claim], warnings: element_warnings(chosen, gene),
                 advice: advice_for(chosen, placed), verdict: verdict)
      end

      # :call-seq:
      #   EpigenomeEdit.combination(plan, size: 3) -> array of Placement
      #
      # A set of guides to use together. Several guides at one promoter act more
      # than one does in every system in the catalogue, and spreading them
      # across the window tests the window rather than one point in it.
      def combination(plan, size: 3)
        spread(plan.guides.select(&:in_window?), size)
      end

      # Why the refusal in element_plan says what it says.
      def distal_refusal(effector)
        "#{effector.name} was characterised at promoters, not at distal elements. " \
          "For an enhancer, use p300, which was shown to activate from enhancers as well " \
          "as promoters (Hilton et al. 2015), or a repressor, which blocks what the " \
          "element does wherever the element sits. This is not offered for " \
          "#{effector.name} because no result here supports it."
      end

      # The safety gate, run before anything else — before the biosample is even
      # looked up, so that a germline context is refused **as germline** rather
      # than as an unknown biosample. Nothing about this modality relaxes it:
      # that an epigenome edit makes no double-strand break is not a mitigating
      # circumstance for heritable editing, and imprinting and epigenetic
      # inheritance are among the reasons the refusal exists.
      def gate(gene, cell_type, effector)
        Safety::Gate.enforce!(gene: gene, context: cell_type,
                              intent: "epigenome #{effector.mode} with #{effector.name}")
      end

      # The effector, from a name or an Effector.
      def resolve(effector)
        effector.is_a?(Epigenome::Effectors::Effector) ? effector : Epigenome::Effectors[effector]
      end

      # The sequence as a Sequence, whatever it arrived as.
      def coerce(sequence)
        sequence.is_a?(Sequence) ? sequence : Sequence.new(sequence)
      end

      # Every candidate in the sequence, placed against the start site.
      def place_all(sequence, effector, site, offset, nuclease)
        GuideFinder.new.candidates(coerce(sequence), nuclease: nuclease).map do |guide|
          position = offset + ((guide.start + guide.stop) / 2)
          place(effector, guide, Epigenome::Promoter.distance(site, position))
        end
      end

      # Candidates whose protospacer falls inside the element.
      def place_in_element(sequence, effector, element, offset, nuclease)
        GuideFinder.new.candidates(coerce(sequence), nuclease: nuclease).filter_map do |guide|
          position = offset + ((guide.start + guide.stop) / 2)
          next unless element.covers?(element.chromosome, position)

          place(effector, guide, position - element.start, inside: true)
        end
      end

      # One placement.
      def place(effector, guide, distance, inside: false)
        in_window = inside || effector.window.cover?(distance)
        in_optimum = inside ? false : effector.optimum.cover?(distance)
        on_target = Scoring.on_target(guide)
        Placement.new(guide: guide, distance: distance, in_window: in_window,
                      in_optimum: in_optimum, on_target: on_target,
                      score: score(effector, on_target, distance,
                                   window: in_window, optimum: in_optimum, inside: inside),
                      notes: placement_notes(effector, distance, in_window, in_optimum, inside))
      end

      # Placement first, guide quality second. A guide outside the window keeps
      # its sequence score and is shown with it, so that a user who disagrees
      # with the window can see what they would be choosing.
      def score(effector, on_target, distance, window:, optimum:, inside:)
        return on_target * 0.2 unless window
        return (on_target * 0.6) + 0.4 if inside

        centre = (effector.optimum.first + effector.optimum.last) / 2.0
        span = [(effector.optimum.last - effector.optimum.first).abs, 1].max
        closeness = (1.0 - ((distance - centre).abs / (span * 2.0))).clamp(0.0, 1.0)
        (closeness * 0.5) + (on_target * 0.3) + (optimum ? 0.2 : 0.05)
      end

      # What is true of this one placement.
      def placement_notes(effector, distance, in_window, in_optimum, inside)
        return ["inside the element, #{distance} nt from its start."] if inside

        [if in_optimum
           "#{distance} nt from the start site, inside the window where #{effector.name} " \
             "worked best."
         elsif in_window
           "#{distance} nt from the start site: within reach of #{effector.name}, outside " \
             "the #{effector.optimum.first} to #{effector.optimum.last} nt it worked best in."
         else
           "#{distance} nt from the start site, outside the #{effector.window.first} to " \
             "#{effector.window.last} nt window of #{effector.name}: expect no effect " \
             "however well the guide scores."
         end]
      end

      # Best first, then nearest the optimum.
      def rank(placed, top)
        ranked = placed.sort_by { |item| [-item.score, item.distance.abs] }
        top ? ranked.first(top) : ranked
      end

      # A panel spread across the window rather than clustered on one point.
      def spread(placed, size)
        chosen = []
        placed.sort_by { |item| [-item.score, item.distance.abs] }.each do |candidate|
          next if chosen.any? { |picked| (picked.distance - candidate.distance).abs < SPACING }

          chosen << candidate
          break if chosen.length >= size
        end
        chosen
      end

      # Everything the designer has to be told about a promoter plan.
      def warnings_for(effector, site)
        notes = [Epigenome::Effectors::NO_BREAK_IS_NOT_NO_RISK,
                 Epigenome::Effectors::NO_FOLD_CHANGE]
        notes << (effector.mode == :activation ? GRADED : SPREAD)
        notes << Epigenome::Promoter::NO_CAGE_WARNING unless site.measured?
        notes
      end

      # The same, for an element plan.
      def element_warnings(effector, gene)
        notes = [Epigenome::Effectors::NO_BREAK_IS_NOT_NO_RISK,
                 Epigenome::Effectors::NO_FOLD_CHANGE]
        notes << (effector.mode == :activation ? GRADED : SPREAD)
        notes << "An element is assigned to a gene by evidence, not by proximity. Check " \
                 "which gene this element was linked to and how, before reading an effect " \
                 "on #{gene || "the gene"} as this element's doing."
        notes
      end

      # What to do next, given what the placement found.
      def advice_for(effector, placed)
        advice = ["Tile several guides across the window and treat each as a separate " \
                  "experiment: placement, not guide quality, decides whether this works."]
        if placed.none?(&:in_optimum?) && effector.optimum
          advice << "No candidate landed in the #{effector.optimum.first} to " \
                    "#{effector.optimum.last} nt window that worked best. Widen the " \
                    "sequence, or use a nuclease with a different PAM to reach it."
        end
        advice << "Measure the gene and at least one neighbour, in the cells you will use, " \
                  "before and after."
        if effector.cargo
          advice << "#{effector.name} carries about #{effector.cargo} amino acids of " \
                    "effector: check that against the delivery you intend."
        end
        advice
      end

      private_class_method :coerce, :resolve, :gate, :place_all, :place_in_element, :place, :score,
                           :placement_notes, :rank, :warnings_for, :element_warnings,
                           :advice_for
    end
  end
end
