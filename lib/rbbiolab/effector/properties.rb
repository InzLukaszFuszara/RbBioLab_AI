# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../effector"

module RbBioLab
  module Effector
    # What can honestly be said about a fusion protein from its sequence alone.
    #
    # Three things can: the isoelectric point, the charge at a stated pH and the
    # share of residues that are hydrophobic or disorder-promoting. They are
    # arithmetic over a published table and they are worth knowing — a fusion
    # whose pI sits at the buffer's pH will precipitate during purification, and
    # that is a wasted week.
    #
    # Three things cannot, and this module says so rather than guessing them:
    # the folding free energy of a fusion, the effect of a linker on activity,
    # and whether the protein will aggregate in a cell. The aggregation figure
    # here is a **composition statistic**, not a prediction: it counts residues
    # in windows and says which windows are unusually hydrophobic. A ΔΔG needs a
    # structure and a trained model, neither of which ships here.
    #
    #   report = RbBioLab::Effector::Properties.assess(residues)
    #   report.isoelectric_point   # => 8.7
    module Properties
      # pKa values used for the isoelectric point.
      PKA = { c_terminus: 3.65, d: 3.9, e: 4.07, c: 8.18, y: 10.46, h: 6.04,
              n_terminus: 8.2, k: 10.54, r: 12.48 }.freeze

      # Kyte–Doolittle hydropathy, which is what a hydrophobic window is counted
      # against.
      HYDROPATHY = {
        "A" => 1.8, "R" => -4.5, "N" => -3.5, "D" => -3.5, "C" => 2.5, "Q" => -3.5,
        "E" => -3.5, "G" => -0.4, "H" => -3.2, "I" => 4.5, "L" => 3.8, "K" => -3.9,
        "M" => 1.9, "F" => 2.8, "P" => -1.6, "S" => -0.8, "T" => -0.7, "W" => -0.9,
        "Y" => -1.3, "V" => 4.2
      }.freeze

      # The window a hydrophobic patch is counted over, and the mean hydropathy
      # above which the window is called out.
      WINDOW = 9

      # The mean hydropathy above which a window is called out.
      PATCH_THRESHOLD = 1.6

      # Said on every report.
      NOT_A_PREDICTION =
        "This is arithmetic over the sequence, not a prediction. The isoelectric point and the " \
        "charge are calculated from a published pKa table and are reliable to within a few " \
        "tenths of a unit. The hydrophobic windows are a composition statistic: they say where " \
        "the sequence is unusually hydrophobic, not that the protein will aggregate. No " \
        "folding free energy and no ΔΔG is calculated here, because that needs a structure and " \
        "a trained model, and neither ships with this application."

      # Where the numbers come from.
      CITATION = "Kyte and Doolittle 1982, J Mol Biol 157:105, for hydropathy; " \
                 "the pKa values are the standard set used by ExPASy's Compute pI/MW."

      # One unusually hydrophobic window.
      Patch = Struct.new(:start, :finish, :mean, keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h = { start: start, finish: finish, mean: mean.round(2) }
      end

      # What can be said about a sequence.
      Report = Struct.new(:residues, :isoelectric_point, :charge_at, :hydrophobic_share,
                          :patches, :claims, :notes, keyword_init: true) do
        # Hash form for reports, +--json+ and the windows.
        def to_h
          { residues: residues, isoelectric_point: isoelectric_point.round(2),
            charge_at: charge_at.transform_values { |value| value.round(2) },
            hydrophobic_share: hydrophobic_share.round(3),
            patches: patches.map(&:to_h), claims: claims.map(&:to_h), notes: notes }
        end
      end

      module_function

      # :call-seq:
      #   Properties.assess(sequence, buffer_ph: 7.4) -> Report
      #
      # The sequence's isoelectric point, its charge at a few pH values, and the
      # windows where it is unusually hydrophobic.
      def assess(sequence, buffer_ph: 7.4)
        text = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
        raise ValidationError, "no residues to assess" if text.empty?

        unknown = text.chars.uniq.reject { |residue| HYDROPATHY.key?(residue) }
        unless unknown.empty?
          raise ValidationError,
                "#{unknown.join(", ")} is not an amino-acid letter this module knows"
        end

        build(text, buffer_ph)
      end

      # The net charge of a sequence at one pH.
      def charge(sequence, acidity)
        text = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
        positive = PKA[:n_terminus] ? 1.0 / (1.0 + (10**(acidity - PKA[:n_terminus]))) : 0.0
        positive += %w[K R H].sum do |residue|
          text.count(residue) / (1.0 + (10**(acidity - PKA[residue.downcase.to_sym])))
        end
        negative = 1.0 / (1.0 + (10**(PKA[:c_terminus] - acidity)))
        negative += %w[D E C Y].sum do |residue|
          text.count(residue) / (1.0 + (10**(PKA[residue.downcase.to_sym] - acidity)))
        end
        positive - negative
      end

      # The pH at which the net charge is zero, by bisection.
      def isoelectric_point(sequence)
        low = 0.0
        high = 14.0
        40.times do
          middle = (low + high) / 2
          charge(sequence, middle).positive? ? low = middle : high = middle
        end
        (low + high) / 2
      end

      # The windows where the mean hydropathy is above the threshold.
      def patches(sequence)
        text = sequence.to_s.upcase
        return [] if text.length < WINDOW

        (0..(text.length - WINDOW)).filter_map do |start|
          mean = text[start, WINDOW].chars.sum { |residue| HYDROPATHY.fetch(residue, 0.0) } / WINDOW
          next if mean < PATCH_THRESHOLD

          Patch.new(start: start + 1, finish: start + WINDOW, mean: mean)
        end
      end

      # The report itself.
      def build(text, buffer_ph)
        point = isoelectric_point(text)
        found = merge(patches(text))
        Report.new(
          residues: text.length, isoelectric_point: point,
          charge_at: { 5.0 => charge(text, 5.0), 7.0 => charge(text, 7.0),
                       buffer_ph => charge(text, buffer_ph) },
          hydrophobic_share: text.chars.count { |residue| HYDROPATHY.fetch(residue, 0).positive? }.to_f /
                             text.length,
          patches: found,
          claims: [Evidence.claim("isoelectric point #{point.round(2)} and net charge " \
                                  "#{charge(text, buffer_ph).round(1)} at pH #{buffer_ph}",
                                  :measured_here, source: CITATION)],
          notes: notes_for(point, buffer_ph, found)
        )
      end

      # Overlapping windows reported as one patch.
      def merge(found)
        found.each_with_object([]) do |patch, merged|
          last = merged.last
          if last && patch.start <= last.finish
            merged[-1] = Patch.new(start: last.start, finish: patch.finish,
                                   mean: [last.mean, patch.mean].max)
          else
            merged << patch
          end
        end
      end

      # What the designer has to be told.
      def notes_for(point, buffer_ph, found)
        notes = [NOT_A_PREDICTION]
        if (point - buffer_ph).abs < 0.5
          notes << "The isoelectric point is within half a unit of pH #{buffer_ph}: a protein " \
                   "is least soluble at its pI, so choose a buffer a unit or more away from " \
                   "#{point.round(1)} before blaming the construct for a failed purification."
        end
        unless found.empty?
          notes << "#{found.length} window(s) of #{WINDOW} residues are unusually hydrophobic, " \
                   "the first at residue #{found.first.start}. In a fusion these are worth " \
                   "checking against the domain boundaries: a patch that falls in a linker is " \
                   "a linker to reconsider, one inside a domain is that domain's own core."
        end
        notes << "Fusing domains changes none of these numbers in a way this module can see " \
                 "beyond their sum: whether the fusion folds is measured."
        notes
      end

      private_class_method :build, :merge, :notes_for
    end
  end
end
