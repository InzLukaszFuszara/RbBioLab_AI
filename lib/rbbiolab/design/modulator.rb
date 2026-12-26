# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "nuclease"
require_relative "guide_finder"
require_relative "scoring"

module RbBioLab
  module Design
    # CRISPRa, CRISPRi and epigenome editing: changing how much of a gene is
    # made, without changing the gene.
    #
    # A catalytically dead Cas9 carrying an effector does not cut, so a guide is
    # not judged on its cut site but on **where it lands relative to the
    # transcription start site**. Each effector has its own productive window:
    # activators work a short distance upstream of the TSS, repressors over the
    # TSS itself and just after it, and the chromatin writers over the element
    # they are meant to mark. Outside its window a guide does nothing, however
    # well it scores as a guide.
    #
    #   plans = RbBioLab::Design::Modulator.plan(sequence, tss: 500, effector: :VPR)
    #   plans.first.distance_to_tss   # => -112
    #   plans.first.in_window?        # => true
    #
    # The windows are the ones reported for each system; they are starting
    # points for a tiling panel, which is how these experiments are done in
    # practice, and the planner says so rather than pretending one guide is
    # enough.
    module Modulator
      # One dCas9 effector and where it has to land.
      #
      # +window+ and +optimum+ are distances from the TSS along the gene's own
      # direction of transcription: negative upstream, positive downstream.
      Effector = Struct.new(:name, :mode, :window, :optimum, :effect, :reversible,
                            :reference, :note, keyword_init: true) do
        # True when the effect fades once the effector is gone.
        def reversible? = !!reversible

        # Hash form for reports, the CLI and the GUI.
        def to_h
          {
            name: name, mode: mode, window: [window.first, window.last],
            optimum: [optimum.first, optimum.last], effect: effect,
            reversible: reversible?, reference: reference, note: note
          }
        end
      end

      # The effectors this version designs for.
      REGISTRY = {
        VPR: Effector.new(
          name: :VPR, mode: :activation, window: -400..-1, optimum: -200..-50,
          effect: "transcriptional activation", reversible: true,
          reference: "Chavez et al. 2015",
          note: "VP64-p65-Rta: strong, straightforward activation; tile several guides."
        ),
        SAM: Effector.new(
          name: :SAM, mode: :activation, window: -400..-1, optimum: -200..-50,
          effect: "transcriptional activation", reversible: true,
          reference: "Konermann et al. 2015",
          note: "Needs the MS2 aptamer sgRNA scaffold as well as the dCas9 fusion."
        ),
        KRAB: Effector.new(
          name: :KRAB, mode: :interference, window: -50..300, optimum: 0..150,
          effect: "transcriptional repression", reversible: true,
          reference: "Gilbert et al. 2013",
          note: "The default CRISPRi effector; strongest over the TSS itself."
        ),
        "KRAB-MeCP2": Effector.new(
          name: :"KRAB-MeCP2", mode: :interference, window: -50..300, optimum: 0..150,
          effect: "transcriptional repression", reversible: true,
          reference: "Yeo et al. 2018",
          note: "Deeper repression than KRAB alone, at a larger cargo size."
        ),
        p300: Effector.new(
          name: :p300, mode: :epigenome, window: -2000..500, optimum: -1000..-100,
          effect: "H3K27 acetylation; activation from enhancers as well as promoters",
          reversible: true, reference: "Hilton et al. 2015",
          note: "Works from distal enhancers, which the other activators do poorly."
        ),
        DNMT3A: Effector.new(
          name: :DNMT3A, mode: :epigenome, window: -500..500, optimum: -200..200,
          effect: "CpG methylation; durable silencing", reversible: false,
          reference: "Vojta et al. 2016; Nuñez et al. 2021",
          note: "Heritable through division when paired with KRAB; check CpG density first."
        ),
        TET1: Effector.new(
          name: :TET1, mode: :epigenome, window: -500..500, optimum: -200..200,
          effect: "CpG demethylation; reactivation of a silenced locus",
          reversible: false, reference: "Liu et al. 2016",
          note: "For loci silenced by methylation, such as an expanded repeat."
        )
      }.freeze

      # One guide placed against a TSS.
      Plan = Struct.new(:effector, :guide, :distance_to_tss, :in_window, :in_optimum,
                        :on_target, :score, :notes, keyword_init: true) do
        # True when the guide lands where the effector can work at all.
        def in_window? = !!in_window

        # True when it lands in the part of the window that works best.
        def in_optimum? = !!in_optimum

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            effector: effector.name, mode: effector.mode, guide: guide.label,
            strand: guide.strand, distance_to_tss: distance_to_tss, in_window: in_window?,
            in_optimum: in_optimum?, on_target: on_target.round(4), score: score.round(4),
            notes: notes, model_version: Scoring::MODEL_VERSION
          }
        end
      end

      module_function

      # Names of the registered effectors.
      def names = REGISTRY.keys

      # :call-seq:
      #   Modulator[name] -> Effector
      #
      # Looks up a registered effector. Raises UnknownComponentError otherwise.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown effector #{name.inspect}; known: #{names.join(", ")}"
        end
      end

      # Effectors that work in a given mode: +:activation+, +:interference+ or
      # +:epigenome+.
      def for_mode(mode) = REGISTRY.each_value.select { |effector| effector.mode == mode.to_sym }

      # :call-seq:
      #   Modulator.plan(sequence, tss:, effector:, orientation: :plus,
      #                  nuclease: :SpCas9, top: nil, window_only: true) -> array of Plan
      #
      # Guides placed against the transcription start site, best first. +tss+ is
      # a 0-based position in +sequence+ and +orientation+ is the strand the
      # gene is transcribed from, which is what decides whether upstream means
      # left or right. With +window_only+ false, guides outside the effector's
      # window are reported too, with the distance that puts them there.
      def plan(sequence, tss:, effector:, orientation: :plus, nuclease: :SpCas9, top: nil,
               window_only: true)
        chosen = effector.is_a?(Effector) ? effector : self[effector]
        text = sequence.to_s
        raise SequenceError, "TSS #{tss} is outside the sequence" unless tss >= 0 && tss < text.length

        plans = GuideFinder.new.candidates(sequence, nuclease: nuclease).map do |guide|
          plan_for(chosen, guide, tss, orientation)
        end
        plans = plans.select(&:in_window?) if window_only
        ranked = plans.sort_by { |plan| [-plan.score, plan.distance_to_tss.abs] }
        top ? ranked.first(top) : ranked
      end

      # :call-seq:
      #   Modulator.tiling_panel(sequence, tss:, effector:, size: 6, **options) -> array of Plan
      #
      # A spread-out panel rather than the best few guides: these experiments
      # are run as a tiling series, and six guides clustered on one spot test
      # one hypothesis, not six.
      def tiling_panel(sequence, tss:, effector:, size: 6, spacing: 25, **options)
        ranked = plan(sequence, tss: tss, effector: effector, **options)
        chosen = []
        ranked.each do |candidate|
          next if chosen.any? { |picked| (picked.distance_to_tss - candidate.distance_to_tss).abs < spacing }

          chosen << candidate
          break if chosen.length >= size
        end
        chosen
      end

      # One guide placed against the TSS.
      def plan_for(effector, guide, tss, orientation)
        distance = distance_to_tss(guide, tss, orientation)
        in_window = effector.window.cover?(distance)
        in_optimum = effector.optimum.cover?(distance)
        on_target = Scoring.on_target(guide)
        Plan.new(effector: effector, guide: guide, distance_to_tss: distance,
                 in_window: in_window, in_optimum: in_optimum, on_target: on_target,
                 score: score_for(effector, distance, in_window, in_optimum, on_target),
                 notes: notes_for(effector, distance, in_window, in_optimum))
      end

      # Distance from the TSS to the middle of the protospacer, counted along
      # the gene's own direction of transcription.
      def distance_to_tss(guide, tss, orientation)
        centre = (guide.start + guide.stop) / 2
        orientation.to_sym == :plus ? centre - tss : tss - centre
      end

      # The score: inside the optimum first, then closeness to it, then the
      # guide's own quality.
      def score_for(effector, distance, in_window, in_optimum, on_target)
        return on_target * 0.2 unless in_window

        centre = (effector.optimum.first + effector.optimum.last) / 2.0
        span = [(effector.optimum.last - effector.optimum.first).abs, 1].max
        closeness = 1.0 - ((distance - centre).abs / (span * 2.0))
        base = (closeness.clamp(0.0, 1.0) * 0.5) + (on_target * 0.3)
        base + (in_optimum ? 0.2 : 0.05)
      end

      # What the designer has to know about this placement.
      def notes_for(effector, distance, in_window, in_optimum)
        notes = []
        notes << if in_optimum
                   "#{distance} nt from the TSS, inside the window where #{effector.name} works best."
                 elsif in_window
                   "#{distance} nt from the TSS: within reach of #{effector.name}, outside its " \
                     "optimum of #{effector.optimum.first} to #{effector.optimum.last} nt."
                 else
                   "#{distance} nt from the TSS, outside the window of #{effector.name}; expect " \
                     "no effect wherever the guide otherwise scores."
                 end
        notes << "#{effector.effect}; #{effector.reversible? ? "reversible" : "durable"}."
        notes << "Tile several guides across the window: placement, not guide quality, decides " \
                 "whether this works."
        notes
      end

      private_class_method :plan_for, :score_for, :notes_for
    end
  end
end
