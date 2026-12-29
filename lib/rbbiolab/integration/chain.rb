# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../integration"

module RbBioLab
  module Integration
    # The levels of the chain, and the user's own measurements placed on them.
    #
    # Each level names the assay that measures it, because "we measured
    # expression" and "we measured protein" are routinely treated as the same
    # evidence and are two levels apart. A level with no measurement is listed
    # as not measured, never filled in from the level above it.
    module Chain
      # One level of the chain.
      Level = Struct.new(:name, :label, :measured_by, :unit, :above, :below, :note,
                         keyword_init: true) do
        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, label: label, measured_by: measured_by, unit: unit, note: note }.compact
        end
      end

      # The chain, in order. The order is the point: a step is only compared
      # with its neighbours, because that is where a disagreement says
      # something specific.
      LEVELS = [
        Level.new(name: :intervention, label: "Effector binding or DNA edit",
                  measured_by: "ChIP-seq against dCas9 for binding, amplicon or long-read " \
                               "sequencing for an edit",
                  unit: "share of reads edited, or bound sites",
                  note: "this is the only level the application acts on; everything below is " \
                        "consequence"),
        Level.new(name: :chromatin, label: "Chromatin state",
                  measured_by: "ATAC-seq, CUT&RUN or CUT&Tag at the locus",
                  unit: "accessibility or mark signal, relative to the control",
                  note: "a state is read in a cell type, and the cell type is part of the " \
                        "measurement"),
        Level.new(name: :methylation, label: "Methylation",
                  measured_by: "targeted bisulfite amplicons, EM-seq or a long-read run",
                  unit: "share of molecules methylated at the CpGs in question"),
        Level.new(name: :transcript, label: "Transcript",
                  measured_by: "RT-qPCR or RNA-seq",
                  unit: "relative to the control",
                  note: "this level is where nonsense-mediated decay acts, which is why a " \
                        "fall here and no fall at the protein level is informative"),
        Level.new(name: :protein, label: "Protein",
                  measured_by: "targeted mass spectrometry or a validated antibody",
                  unit: "relative to the control",
                  note: "the peptides have to cover the edited region, which v2.9.0 checks"),
        Level.new(name: :phenotype, label: "Phenotype",
                  measured_by: "the functional assay of the system in question",
                  unit: "whatever that assay reports, with its own control")
      ].freeze

      # Said on every chain.
      A_GAP_IS_A_GAP =
        "A level with no measurement is not filled in from the level above it. The chain is " \
        "reported with its gaps, because a conclusion drawn across a gap is a conclusion about " \
        "the gap."

      # Said on every chain.
      THE_ARROW_IS_NOT_A_MECHANISM =
        "An arrow between two levels is the order the measurements are compared in, not a " \
        "demonstrated mechanism. Two levels moving together is consistent with the chain and " \
        "with a third thing moving both."

      module_function

      # The levels, in order.
      def levels = LEVELS

      # The names of the levels, in order.
      def names = LEVELS.map(&:name)

      # One level by name.
      def [](name)
        LEVELS.find { |level| level.name == name.to_s.to_sym } ||
          raise(UnknownComponentError,
                "unknown level #{name.inspect}; known: #{names.join(", ")}")
      end

      # :call-seq:
      #   Chain.build(measurements, cell_type:) -> Hash
      #
      # The chain with the user's own measurements on it. +measurements+ maps a
      # level's name to a number relative to the control, where 1.0 is
      # unchanged.
      def build(measurements, cell_type:)
        if cell_type.to_s.empty?
          raise ValidationError,
                "say which cells these were measured in: a chain without a cell type is a chain " \
                "about nothing in particular"
        end

        given = normalise(measurements)
        { cell_type: cell_type.to_s,
          levels: LEVELS.map { |level| row_for(level, given) },
          measured: given.keys, missing: names - given.keys,
          claims: given.map { |name, value| claim_for(name, value, cell_type).to_h },
          notes: notes_for(given) }
      end

      # The measurements, checked against the levels this chain has.
      def normalise(measurements)
        given = measurements.to_h { |key, value| [key.to_s.to_sym, Float(value)] }
        unknown = given.keys - names
        unless unknown.empty?
          raise UnknownComponentError,
                "#{unknown.join(", ")} is not a level of this chain; known: #{names.join(", ")}"
        end

        given
      rescue ArgumentError, TypeError
        raise ValidationError,
              "each measurement is a number relative to the control, where 1.0 is unchanged"
      end

      # One level with whatever was measured on it.
      def row_for(level, given)
        value = given[level.name]
        level.to_h.merge(measured: value,
                         direction: value.nil? ? "not measured" : direction_of(value)).compact
      end

      # Which way a level moved, in words rather than as a fold-change.
      def direction_of(value)
        return "unchanged within the precision given" if (value - 1.0).abs < 0.1
        return "lower than the control" if value < 1.0

        "higher than the control"
      end

      # What can be said about one measurement.
      def claim_for(name, value, cell_type)
        Evidence.claim("#{self[name].label} in #{cell_type} is #{direction_of(value)}",
                       :measured_here, source: "the user's own measurement")
      end

      # What the reader has to be told.
      def notes_for(given)
        notes = [A_GAP_IS_A_GAP, THE_ARROW_IS_NOT_A_MECHANISM]
        missing = names - given.keys
        notes << "Not measured: #{missing.join(", ")}." unless missing.empty?
        if given.keys.length < 2
          notes << "A chain needs at least two levels before anything can disagree. With one " \
                   "level there is a measurement, not a chain."
        end
        notes << "Every value here is relative to this experiment's own control. Nothing is " \
                 "compared against another experiment's."
        notes
      end

      private_class_method :normalise, :row_for, :direction_of, :claim_for, :notes_for
    end
  end
end
