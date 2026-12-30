# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../validation"

module RbBioLab
  module Validation
    # Choosing the peptide that proves the edited protein is there.
    #
    # Targeted mass spectrometry watches peptides, not proteins, and the
    # protease decides which peptides exist. The failure this module is written
    # against is quiet and common: the assay is set up, it works, it reports the
    # protein faithfully — and every peptide it watches comes from a region the
    # edit did not touch, so it would report the edited protein and the
    # wild-type one identically. Trypsin cuts after K and R, and a region poor
    # in both yields peptides too long to see.
    #
    #   RbBioLab::Validation::Proteotypic.cover(sequence, region: 140..160)
    module Proteotypic
      # The proteases this version digests with, and where each cuts.
      PROTEASES = {
        trypsin: { after: %w[K R], not_before: %w[P], label: "trypsin",
                   note: "the default, and the reason a K/R-poor region is invisible: no " \
                         "cut sites means no peptides of a usable length" },
        lys_c: { after: %w[K], not_before: [], label: "Lys-C",
                 note: "cuts after lysine only, including before proline; longer peptides " \
                       "than trypsin and often used before it" },
        glu_c: { after: %w[E D], not_before: [], label: "Glu-C",
                 note: "cuts after glutamate and aspartate, which is a different set of " \
                       "peptides entirely — the usual answer to a region trypsin cannot see" },
        chymotrypsin: { after: %w[F W Y L M], not_before: %w[P], label: "chymotrypsin",
                        note: "cuts after bulky hydrophobic residues; less specific, and " \
                              "useful where the region is hydrophobic" }
      }.freeze

      # The peptide length a targeted assay can work with.
      USABLE = (7..25)

      # Said on every answer.
      THE_PROTEASE_DECIDES =
        "The protease decides what the assay can see. A peptide list is not a property of the " \
        "protein: change the enzyme and the whole list changes. Where no usable peptide covers " \
        "the edited region, the answer is a different protease, not a more sensitive " \
        "instrument."

      # Said wherever an assay is being designed around an edit.
      COVER_THE_EDIT =
        "An assay whose peptides all come from outside the edited region reports the edited " \
        "protein and the wild-type protein identically. It will look like it is working."

      # One peptide of a digest.
      Peptide = Struct.new(:sequence, :start, :stop, :missed, :covers, :usable, :caution,
                           keyword_init: true) do
        # How many residues the peptide has.
        def residues = sequence.length

        # How the peptide is written in a report.
        def label = "#{sequence} (#{start}-#{stop})"

        # Hash form for reports and the windows.
        def to_h
          { sequence: sequence, start: start, stop: stop, residues: residues,
            missed: missed, covers: covers, usable: usable, caution: caution }.compact
        end
      end

      module_function

      # The proteases this version digests with.
      def proteases = PROTEASES.keys

      # One protease, with where it cuts.
      def protease(name)
        PROTEASES.fetch(name.to_s.to_sym) do
          raise UnknownComponentError,
                "unknown protease #{name.inspect}; known: #{proteases.join(", ")}"
        end
      end

      # :call-seq:
      #   Proteotypic.digest(sequence, protease: :trypsin, missed: 0) -> array of Peptide
      #
      # The peptides a protease produces, with up to +missed+ missed cleavages.
      def digest(sequence, protease: :trypsin, missed: 0)
        residues = sequence.to_s.upcase.gsub(/[^A-Z]/, "")
        raise ValidationError, "a digest needs a protein sequence" if residues.empty?

        rules = self.protease(protease)
        sites = cut_sites(residues, rules)
        peptides_from(residues, sites, missed.to_i)
      end

      # :call-seq:
      #   Proteotypic.cover(sequence, region:, protease: :trypsin, missed: 1,
      #                     proteome: nil) -> Hash
      #
      # Which peptides cover the edited region, whether any of them is usable,
      # and — where a proteome is given — whether they are unique to this
      # protein.
      def cover(sequence, region:, protease: :trypsin, missed: 1, proteome: nil)
        span = region.is_a?(Range) ? region : Range.new(region.to_i, region.to_i)
        found = digest(sequence, protease: protease, missed: missed).map do |peptide|
          mark(peptide, span)
        end
        covering = found.select(&:covers)
        { protease: protease.to_s.to_sym, region: "#{span.first}-#{span.last}",
          peptides: found.length, covering: covering.map(&:to_h),
          usable: covering.select(&:usable).map(&:to_h),
          unique: proteome && unique_among(covering, proteome),
          alternatives: alternatives_for(sequence, span, protease, covering),
          claims: [Evidence.claim("#{covering.count(&:usable)} usable peptide(s) cover " \
                                  "residues #{span.first}-#{span.last} after " \
                                  "#{protease} digestion", :measured_here,
                                  source: "in-silico digestion of the sequence given")],
          notes: notes_for(covering, protease, proteome) }
      end

      # The positions a protease cuts after.
      def cut_sites(residues, rules)
        sites = []
        residues.each_char.with_index do |residue, index|
          next unless rules[:after].include?(residue)
          next if rules[:not_before].include?(residues[index + 1].to_s)

          sites << (index + 1)
        end
        sites
      end

      # The peptides between the cut sites, with missed cleavages.
      def peptides_from(residues, sites, missed)
        bounds = ([0] + sites + [residues.length]).uniq
        (0...(bounds.length - 1)).flat_map do |index|
          (0..missed).filter_map do |skip|
            last = bounds[index + 1 + skip]
            next if last.nil?

            start = bounds[index]
            Peptide.new(sequence: residues[start...last], start: start + 1, stop: last,
                        missed: skip, covers: false, usable: false)
          end
        end
      end

      # Whether a peptide covers the region, and whether it is usable.
      def mark(peptide, span)
        covers = peptide.start <= span.last && peptide.stop >= span.first
        usable = covers && USABLE.cover?(peptide.residues) && peptide.missed.zero?
        Peptide.new(sequence: peptide.sequence, start: peptide.start, stop: peptide.stop,
                    missed: peptide.missed, covers: covers, usable: usable,
                    caution: caution_for(peptide, covers))
      end

      # What to be careful of with this peptide.
      def caution_for(peptide, covers)
        return nil unless covers
        if peptide.residues > USABLE.last
          return "too long for a targeted assay at #{peptide.residues} residues: a missed " \
                 "cleavage or another protease is the way round it"
        end
        if peptide.residues < USABLE.first
          return "too short at #{peptide.residues} residues: it will not be unique and will " \
                 "co-elute with everything"
        end
        if peptide.missed.positive?
          return "relies on a missed cleavage, which varies between digests and makes the " \
                 "assay less reproducible"
        end
        if peptide.sequence.include?("M")
          return "contains methionine, which oxidises: the assay then watches two species " \
                 "unless the oxidation is controlled"
        end
        return "contains cysteine, so the result depends on the alkylation being complete" if
          peptide.sequence.include?("C")

        nil
      end

      # Which covering peptides occur only in this protein.
      def unique_among(covering, proteome)
        text = Array(proteome).map { |entry| entry.to_s.upcase }.join("\u0000")
        covering.to_h do |peptide|
          [peptide.sequence, text.scan(peptide.sequence).length <= 1]
        end
      end

      # The other proteases worth trying where this one covers nothing usable.
      def alternatives_for(sequence, span, protease, covering)
        return [] if covering.any?(&:usable)

        (proteases - [protease.to_s.to_sym]).filter_map do |other|
          usable = digest(sequence, protease: other, missed: 0)
                   .map { |peptide| mark(peptide, span) }.count(&:usable)
          next if usable.zero?

          { protease: other, usable: usable, note: PROTEASES.dig(other, :note) }
        end
      end

      # What the designer has to be told.
      def notes_for(covering, protease, proteome)
        notes = [THE_PROTEASE_DECIDES, COVER_THE_EDIT]
        usable = covering.count(&:usable)
        notes << if usable.zero?
                   "No usable peptide covers the edited region after #{protease} digestion. " \
                     "An assay built on this digest would watch the protein and miss the edit."
                 else
                   "#{usable} peptide(s) cover the region and are of a usable length. Order " \
                     "heavy-labelled versions of the ones you choose: without them the assay " \
                     "says a peptide was seen, not how much of it there was."
                 end
        if proteome.nil?
          notes << "No proteome was given, so uniqueness was not checked. A peptide shared with " \
                   "another protein measures both."
        end
        notes
      end

      private_class_method :cut_sites, :peptides_from, :mark, :caution_for, :unique_among,
                           :alternatives_for, :notes_for
    end
  end
end
