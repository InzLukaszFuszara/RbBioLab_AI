# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../validation"

module RbBioLab
  module Validation
    # What a population mean hides, stated as arithmetic rather than as advice.
    #
    # An edited culture is a mosaic until somebody shows it is not. A bulk
    # readout of 50 % is consistent with every cell at half, with half the
    # cells at one and half at zero, and with a tenth of the cells at five
    # times the normal level. Those are different results — one is a partial
    # effect, one is a clean effect in some cells, one is an outlier subclone
    # taking over — and the bulk number cannot tell them apart.
    #
    # This module writes the alternatives out for a measured mean, so that the
    # ambiguity is on the page before the experiment is designed rather than
    # after it is interpreted.
    module Mosaic
      # Said on every answer.
      A_MEAN_IS_NOT_A_CELL =
        "A population mean is not a statement about any cell. Each distribution below is " \
        "consistent with the number measured, and they mean different things for the therapy: " \
        "only a per-cell readout tells them apart."

      # Said wherever an edited population is discussed.
      MOSAIC_UNTIL_SHOWN =
        "An edited population is a mosaic until it is shown not to be. Delivery is not uniform, " \
        "repair is not uniform, and a clone that grew faster is over-represented by the time " \
        "the assay is run."

      # What a measured mean is consistent with.
      Reading = Struct.new(:description, :fraction, :per_cell, :meaning, keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h
          { description: description, fraction: fraction, per_cell: per_cell, meaning: meaning }
        end
      end

      module_function

      # :call-seq:
      #   Mosaic.readings(mean, maximum: 1.0) -> array of Reading
      #
      # The distributions a bulk mean is consistent with.
      def readings(mean, maximum: 1.0)
        share = mean.to_f
        raise ValidationError, "a mean between 0 and the maximum is needed" unless
          share.between?(0, maximum)

        [uniform(share), all_or_nothing(share, maximum), subclone(share, maximum)].compact
      end

      # :call-seq:
      #   Mosaic.assess(mean, readout:, maximum: 1.0) -> Hash
      #
      # A measured mean with what it is consistent with and what would settle it.
      def assess(mean, readout:, maximum: 1.0)
        found = readings(mean, maximum: maximum)
        { mean: mean.to_f, readout: readout.to_s, readings: found.map(&:to_h),
          settled_by: settled_by(readout),
          claims: [Evidence.claim("a bulk #{readout} of #{mean} is consistent with " \
                                  "#{found.length} different distributions", :measured_here,
                                  source: "arithmetic over the mean given")],
          notes: [A_MEAN_IS_NOT_A_CELL, MOSAIC_UNTIL_SHOWN] + notes_for(mean, maximum) }
      end

      # Every cell at the mean.
      def uniform(share)
        Reading.new(description: "every cell the same", fraction: 1.0, per_cell: share,
                    meaning: "a partial effect in all cells, which for a haploinsufficient " \
                             "target may be no use and for a toxic gain-of-function may be " \
                             "enough")
      end

      # Some cells fully, the rest not at all.
      def all_or_nothing(share, maximum)
        return nil if share.zero? || maximum.zero?

        Reading.new(description: "some cells fully, the rest untouched",
                    fraction: (share / maximum).round(3), per_cell: maximum,
                    meaning: "a clean effect in #{(share / maximum * 100).round} % of cells, " \
                             "which is the best case for a cell-autonomous therapy and the " \
                             "worst for one needing most cells corrected")
      end

      # A small subclone with a large effect.
      def subclone(share, maximum)
        return nil if share.zero?

        fraction = [share / (maximum * 5), 0.001].max
        Reading.new(description: "a subclone with an outsized effect",
                    fraction: fraction.round(4), per_cell: maximum * 5,
                    meaning: "#{(fraction * 100).round(1)} % of cells at five times the level: " \
                             "the case to rule out, because a subclone that grew faster is " \
                             "exactly what an integration or a growth advantage produces")
      end

      # The assays that tell the distributions apart.
      def settled_by(readout)
        common = ["a single-cell version of the same readout, which is the direct answer",
                  "clonal analysis: separate the cells, read each clone, and the distribution " \
                  "is the answer rather than an inference"]
        case readout.to_s
        when /methyl/ then common + ["per-read methylation from amplicon or long-read " \
                                     "sequencing: each read is one molecule from one cell"]
        when /expression|rna/ then common + ["single-cell RNA-seq, or a flow readout of a " \
                                             "reporter where one exists"]
        when /edit|indel/ then common + ["per-read indel calling: an amplicon run already " \
                                         "gives the distribution if the reads are not " \
                                         "collapsed into a percentage"]
        else common
        end
      end

      # What the designer has to be told.
      def notes_for(mean, maximum)
        notes = []
        share = mean.to_f / (maximum.zero? ? 1 : maximum)
        if share.between?(0.4, 0.6)
          notes << "A mean near half is the least informative number this readout can give: " \
                   "it is equally consistent with every cell at half and with half the cells."
        end
        if share.positive? && share < 0.1
          notes << "A small mean is where a subclone hides best: a tenth of the signal from a " \
                   "hundredth of the cells looks the same as a weak effect everywhere."
        end
        notes << "Report the distribution where you have it and the mean where you do not, " \
                 "and say which you are reporting."
        notes
      end

      private_class_method :uniform, :all_or_nothing, :subclone, :settled_by, :notes_for
    end
  end
end
