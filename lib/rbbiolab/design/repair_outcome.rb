# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "scoring"

module RbBioLab
  module Design
    # What the cell does with a double-strand break: predicted repair outcomes
    # and the probability that the result is a frameshift.
    #
    # A nuclease does not make an edit, it makes a break; the edit is whatever
    # the cell writes while repairing it. Microhomology-mediated end joining
    # dominates that repair where short repeats flank the cut, and the repeats
    # are in the reference, so the spectrum of deletions is predictable from the
    # sequence alone. That is what this module predicts, together with the
    # single-base insertion that blunt ligation produces.
    #
    #   prediction = RbBioLab::Design::RepairOutcome.predict(sequence, cut_site: 41)
    #   prediction.frameshift_probability   # => 0.71
    #   prediction.outcomes.first.deletion  # => 5
    #
    # The deletion spectrum uses the **microhomology score of Bae et al.
    # (2014)**: each pair of flanking repeats is weighted by its length, by its
    # GC content, and against the length of the deletion it would cause. This is
    # a published heuristic, not a learned model: inDelphi and FORECasT predict
    # the same spectrum from measured data and disagree with it in detail. Use
    # it to choose between candidate cut sites, not to promise an allele.
    module RepairOutcome
      # How far either side of the cut a microhomology may be found.
      SEARCH_WINDOW = 40

      # Shortest repeat counted as a microhomology.
      MIN_HOMOLOGY = 2

      # Longest repeat searched for.
      MAX_HOMOLOGY = 12

      # Weight of a single-base insertion relative to the deletion spectrum.
      # Blunt cutters produce one in a large minority of alleles.
      INSERTION_WEIGHT = 0.35

      # One predicted repair product.
      Outcome = Struct.new(:kind, :deletion, :insertion, :homology, :start, :stop, :score,
                           :frequency, keyword_init: true) do
        # Change in length the outcome causes, negative for a deletion.
        def length_change = (insertion.to_s.length - deletion.to_i)

        # True when the outcome shifts the reading frame.
        def frameshift? = (length_change % 3) != 0

        # How the outcome is written in a report, e.g. "-5 (MH 3 nt)".
        def label
          return "+#{insertion} (blunt insertion)" if kind == :insertion

          "-#{deletion} (MH #{homology.length} nt: #{homology})"
        end

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            kind: kind, deletion: deletion, insertion: insertion, homology: homology,
            start: start, stop: stop, frameshift: frameshift?,
            frequency: frequency&.round(4), label: label
          }
        end
      end

      # The whole prediction for one cut site.
      Prediction = Struct.new(:cut_site, :outcomes, :frameshift_probability, :precision,
                              :notes, keyword_init: true) do
        # The most likely outcome.
        def most_likely = outcomes.first

        # Outcomes that shift the reading frame, most likely first.
        def frameshifts = outcomes.select(&:frameshift?)

        # True when one outcome dominates, which is what a clean knock-in needs.
        def precise? = precision >= 0.5

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            cut_site: cut_site, frameshift_probability: frameshift_probability.round(4),
            precision: precision.round(4), outcomes: outcomes.map(&:to_h), notes: notes,
            model_version: Scoring::MODEL_VERSION
          }
        end
      end

      # The registry of repair-outcome models.
      #
      # A model is a callable taking the sequence and the cut site and
      # returning Outcome values with their +score+ set; the frequencies, the
      # frameshift probability and the notes are worked out from them, so a
      # model only has to say which products it expects and how strongly.
      # inDelphi and FORECasT are used this way, as a locally installed model
      # behind this interface, rather than being reimplemented here.
      #
      #   RbBioLab::Design::RepairOutcome::Models.register(:indelphi, version: "indelphi-1.0") do |seq, cut|
      #     MyInDelphi.predict(seq.to_s, cut)
      #   end
      #   RbBioLab::Design::RepairOutcome.predict(seq, cut_site: 41, model: :indelphi)
      #
      module Models
        # A registered model and what to call it in a report.
        Entry = Struct.new(:name, :version, :description, :callable, keyword_init: true) do
          # The outcomes this model predicts for a cut.
          def outcomes(sequence, cut_site)
            Array(callable.call(sequence, cut_site)).each do |outcome|
              next if outcome.is_a?(Outcome)

              raise Error, "repair model #{name} returned #{outcome.class}, not an Outcome"
            end
          end

          # Hash form for reports.
          def to_h = { name: name, version: version, description: description }
        end

        @registry = {}

        class << self
          # Registers a model, replacing one of the same name.
          def register(name, version:, description: nil, callable: nil, &block)
            body = callable || block or
              raise ArgumentError, "give a block or callable: for repair model #{name}"

            @registry[name.to_sym] = Entry.new(name: name.to_sym, version: version,
                                               description: description, callable: body)
          end

          # Looks up a registered model. Raises UnknownComponentError otherwise.
          def [](name)
            @registry.fetch(name.to_sym) do
              raise UnknownComponentError,
                    "unknown repair model #{name.inspect}; known: #{names.join(", ")}"
            end
          end

          # Names of the registered models.
          def names = @registry.keys

          # Every registered model.
          def all = @registry.values

          # True when a model of that name is registered.
          def registered?(name) = @registry.key?(name.to_sym)

          # Removes a registered model; the built-in cannot be removed.
          def unregister(name)
            raise Error, "#{name} is the built-in model" if name.to_sym == :microhomology

            @registry.delete(name.to_sym)
          end
        end
      end

      module_function

      # :call-seq:
      #   RepairOutcome.predict(sequence, cut_site:, top: 20, model: nil) -> Prediction
      #
      # Predicts the repair spectrum at +cut_site+, a 0-based position on the
      # plus strand immediately 3' of the break. Outcomes come back sorted by
      # predicted frequency; +top+ limits how many are reported, while the
      # frameshift probability is summed over the whole predicted spectrum.
      def predict(sequence, cut_site:, top: 20, model: nil)
        text = sequence.to_s.upcase
        unless cut_site.positive? && cut_site < text.length
          raise SequenceError, "cut site #{cut_site} is outside the sequence"
        end

        predicted = if model
                      Models[model].outcomes(sequence, cut_site)
                    else
                      microhomology_outcomes(text, cut_site) + insertion_outcomes(text, cut_site)
                    end
        all = normalise(predicted)
        # The frameshift probability is a property of the whole spectrum, so it
        # is summed over every predicted product, not only the ones reported.
        frameshift = all.select(&:frameshift?).sum { |outcome| outcome.frequency.to_f }
        reported = all.first(top)
        Prediction.new(cut_site: cut_site, outcomes: reported, notes: notes_for(reported),
                       frameshift_probability: frameshift, precision: all.first&.frequency.to_f)
      end

      # :call-seq:
      #   RepairOutcome.for_guide(guide, sequence, top: 20, model: nil) -> Prediction
      #
      # The prediction at the cut site a guide would make.
      def for_guide(guide, sequence, top: 20, model: nil)
        predict(sequence, cut_site: guide.cut_site, top: top, model: model)
      end

      # :call-seq:
      #   RepairOutcome.frameshift_probability(sequence, cut_site:) -> float
      #
      # Only the number a knockout design is chosen on: the share of predicted
      # alleles that shift the reading frame.
      def frameshift_probability(sequence, cut_site:)
        predict(sequence, cut_site: cut_site).frameshift_probability
      end

      # Every microhomology pair flanking the cut, scored.
      def microhomology_outcomes(text, cut)
        left_from = [cut - SEARCH_WINDOW, 0].max
        right_to = [cut + SEARCH_WINDOW, text.length].min
        seen = {}

        (MIN_HOMOLOGY..MAX_HOMOLOGY).each do |length|
          (left_from..(cut - length)).each do |left|
            homology = text[left, length]
            (cut..(right_to - length)).each do |right|
              next unless text[right, length] == homology

              record(seen, text, homology: homology, left: left, right: right, length: length)
            end
          end
        end
        seen.values
      end

      # Records one microhomology pair, keeping the longest repeat for each
      # distinct product.
      #
      # Repeats nested inside one another describe the **same** deleted allele —
      # the copy of the repeat that survives is the same either way — so the
      # junction is left-normalised before it is used as the key, exactly as an
      # indel is normalised before it is written to a VCF. Without that, one
      # product would be counted once per nested repeat and would swamp the
      # spectrum.
      def record(seen, text, homology:, left:, right:, length:)
        deletion = right - left
        return if deletion.zero?

        key = normalise_junction(text, left + length, right + length)
        previous = seen[key]
        return if previous && previous.homology.length >= length

        seen[key] = Outcome.new(kind: :deletion, deletion: deletion, insertion: "",
                                homology: homology, start: key.first, stop: key.last,
                                score: microhomology_score(homology, deletion))
      end

      # The leftmost equivalent position of the deletion of +text[a...b]+.
      def normalise_junction(text, start, stop)
        while start.positive? && text[start - 1] == text[stop - 1]
          start -= 1
          stop -= 1
        end
        [start, stop]
      end

      # :call-seq:
      #   RepairOutcome.microhomology_score(homology, deletion_length) -> float
      #
      # The Bae et al. (2014) pattern score: a repeat is worth more when it is
      # long and GC-rich, and less when the deletion it causes is long.
      def microhomology_score(homology, deletion_length)
        gc = homology.count("GC")
        weight = (homology.length - gc) + (gc * 2)
        100.0 / Math.exp(deletion_length / 20.0) * weight
      end

      # The single-base insertion blunt ligation makes, templated by the base
      # just 5' of the cut on the protospacer strand.
      def insertion_outcomes(text, cut)
        base = text[cut - 1]
        return [] if base.nil?

        total = 100.0 * INSERTION_WEIGHT
        [Outcome.new(kind: :insertion, deletion: 0, insertion: base, homology: "",
                     start: cut, stop: cut, score: total)]
      end

      # Turns scores into frequencies that sum to 1, best first.
      def normalise(outcomes)
        total = outcomes.sum(&:score)
        return [] if total.zero?

        outcomes.each { |outcome| outcome.frequency = outcome.score / total }
        outcomes.sort_by { |outcome| [-outcome.frequency, outcome.deletion] }
      end

      # What the designer should take from the spectrum.
      def notes_for(outcomes)
        if outcomes.none? { |outcome| outcome.kind == :deletion }
          return ["No microhomology was found near the cut; the spectrum will be dominated by " \
                  "blunt repair and is not predictable from the sequence alone."]
        end

        notes = []
        dominant = outcomes.first
        notes << "The most likely product is #{dominant.label}, at about " \
                 "#{(dominant.frequency * 100).round}% of predicted alleles."
        notes << "This is a sequence-based heuristic (Bae et al. 2014); measure the real " \
                 "spectrum by amplicon sequencing before relying on it."
        notes
      end

      Models.register(:microhomology, version: Scoring::MODEL_VERSION,
                                      description: "Bae et al. 2014 spectrum plus the blunt insertion.",
                                      callable: lambda { |sequence, cut|
                                        text = sequence.to_s.upcase
                                        microhomology_outcomes(text, cut) + insertion_outcomes(text, cut)
                                      })

      private_class_method :record, :normalise_junction, :normalise, :notes_for
    end
  end
end
