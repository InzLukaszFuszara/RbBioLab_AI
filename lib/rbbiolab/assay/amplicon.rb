# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"
require_relative "alignment"

module RbBioLab
  module Assay
    # Amplicon sequencing of an edited site, read back as an editing rate.
    #
    #   report = RbBioLab::Assay::Amplicon.analyse(reads, amplicon: reference,
    #                                              cut_site: 120)
    #   report.efficiency      # fraction of analysed reads carrying an edit
    #   report.spectrum        # net length change => read count
    #
    # The method is the one CRISPResso2 established: align each distinct read
    # to the amplicon, then count a read as edited only when the change falls
    # inside a quantification window around the cut site. The window is what
    # keeps a sequencing error at the far end of the amplicon, or a natural
    # variant, from being counted as editing.
    #
    # Every figure carries its denominator. A percentage without the number of
    # reads behind it cannot be judged, and a run of 40 reads is reported as the
    # pilot it is rather than as a result.
    module Amplicon
      # Half-width of the quantification window either side of the cut site,
      # in bases.
      WINDOW = 10

      # Reads below this mean quality are not analysed.
      MIN_QUALITY = 25

      # A run with fewer analysed reads than this cannot carry a rate.
      MIN_READS = 1_000

      # A read of less than this fraction of the amplicon is not analysed.
      MIN_COVERAGE = 0.6

      # One distinct allele seen in the run.
      Allele = Struct.new(:sequence, :reads, :fraction, :kind, :net, :reference_alignment,
                          :query_alignment, keyword_init: true) do
        # How many reads carried this allele. Named +reads+ in the struct, since
        # a +count+ member would shadow Struct#count.
        alias_method :count, :reads

        # Whether this allele carries an edit in the window.
        def edited? = kind != :unmodified

        # How the allele reads in a table: "-3 deletion", "+1 insertion".
        def label
          return "unmodified" if kind == :unmodified
          return "homology-directed repair" if kind == :hdr
          return "substitution" if net.zero?

          format("%+d %s", net, kind)
        end
      end

      # What the run showed.
      Report = Struct.new(:total, :analysed, :discarded, :unmodified, :modified, :hdr,
                          :spectrum, :alleles, :notes, :warnings, keyword_init: true) do
        # The fraction of analysed reads carrying an edit in the window.
        def efficiency = analysed.zero? ? 0.0 : (modified / analysed.to_f).round(4)

        # The fraction repaired from the donor.
        def hdr_fraction = analysed.zero? ? 0.0 : (hdr / analysed.to_f).round(4)

        # The fraction repaired by end joining, which is the rest of the edits.
        def nhej_fraction = ((modified - hdr) / (analysed.nonzero? || 1).to_f).round(4)

        # The fraction of edits that shift the reading frame.
        def frameshift_fraction
          shifted = spectrum.sum { |net, count| (net % 3).zero? ? 0 : count }
          modified.zero? ? 0.0 : (shifted / modified.to_f).round(4)
        end

        # The alleles in order, most abundant first.
        def ranked(limit = 10) = alleles.sort_by { |allele| -allele.count }.first(limit)
      end

      module_function

      # :call-seq:
      #   analyse(reads, amplicon:, cut_site:, donor: nil, window: WINDOW) -> report
      #
      # Counts how many of +reads+ carry an edit within +window+ bases of
      # +cut_site+, which is a 0-based coordinate in +amplicon+. When +donor+ is
      # given, the edited amplicon it would produce, a read matching it is
      # counted as homology-directed repair rather than as an indel.
      def analyse(reads, amplicon:, cut_site:, donor: nil, window: WINDOW,
                  min_quality: MIN_QUALITY)
        reference = amplicon.to_s.upcase
        raise SequenceError, "cut site #{cut_site} is outside the #{reference.length} base amplicon" unless
          cut_site.between?(0, reference.length)

        kept = usable(reads, reference, min_quality)
        counts = kept.tally
        alleles = counts.map do |bases, count|
          allele_for(bases, count, reference, [cut_site, window], donor)
        end
        report_for(reads, kept, alleles, reference, window)
      end

      # The reads that can carry a result: long enough, and clean enough.
      def usable(reads, reference, min_quality)
        reads.filter_map do |entry|
          bases = entry.respond_to?(:bases) ? entry.bases : entry.to_s.upcase
          next if bases.length < reference.length * MIN_COVERAGE
          next if entry.respond_to?(:mean_quality) && entry.mean_quality < min_quality

          bases
        end
      end

      # One allele: what it is, and how its change sits against the cut site.
      def allele_for(bases, count, reference, site, donor)
        cut_site, window = site
        pair = Alignment.global(reference, bases)
        kind = if donor && matches_donor?(bases, donor)
                 :hdr
               else
                 kind_for(pair, cut_site, window)
               end
        Allele.new(sequence: bases, reads: count, fraction: 0.0, kind: kind,
                   net: pair.net, reference_alignment: pair.reference, query_alignment: pair.query)
      end

      # Whether a read carries the donor's edited allele.
      def matches_donor?(bases, donor)
        edited = donor.to_s.upcase
        return false if edited.empty?

        bases.include?(edited) || edited.include?(bases)
      end

      # What kind of change this alignment carries inside the window.
      def kind_for(pair, cut_site, window)
        changes = changes_in_window(pair, cut_site, window)
        return :unmodified if changes.empty?
        return :insertion if changes.include?(:insertion)
        return :deletion if changes.include?(:deletion)

        :substitution
      end

      # The kinds of change that fall inside the quantification window.
      def changes_in_window(pair, cut_site, window)
        position = -1
        kinds = []
        pair.reference.each_char.zip(pair.query.each_char).each do |left, right|
          position += 1 unless left == "-"
          next unless (position - cut_site).abs <= window

          kinds << :insertion if left == "-"
          kinds << :deletion if right == "-"
          kinds << :substitution if left != "-" && right != "-" && left != right
        end
        kinds
      end

      # The report, with every fraction worked out against the analysed reads.
      def report_for(reads, kept, alleles, reference, window)
        analysed = kept.length
        alleles.each do |allele|
          allele.fraction = analysed.zero? ? 0.0 : (allele.count / analysed.to_f).round(4)
        end
        modified = alleles.sum { |allele| allele.edited? ? allele.count : 0 }
        hdr = alleles.sum { |allele| allele.kind == :hdr ? allele.count : 0 }
        Report.new(total: reads.length, analysed: analysed, discarded: reads.length - analysed,
                   unmodified: analysed - modified, modified: modified, hdr: hdr,
                   spectrum: spectrum_for(alleles), alleles: alleles,
                   notes: notes_for(reference, window, alleles),
                   warnings: warnings_for(reads, kept, alleles, modified))
      end

      # Net length change against read count, for the indel spectrum plot.
      def spectrum_for(alleles)
        alleles.each_with_object(Hash.new(0)) do |allele, spectrum|
          next unless allele.edited?

          spectrum[allele.net] += allele.count
        end.sort.to_h
      end

      # What the run was measured against.
      def notes_for(reference, window, alleles)
        ["Quantification window: #{window} bases either side of the cut site.",
         "Amplicon length: #{reference.length} bases.",
         "#{alleles.length} distinct allele(s) seen."]
      end

      # What the figures do not cover.
      def warnings_for(reads, kept, alleles, modified)
        list = []
        if kept.length < MIN_READS
          list << "only #{kept.length} read(s) were analysable out of #{reads.length}; " \
                  "this is a pilot, not a rate"
        end
        discarded = reads.length - kept.length
        if reads.length.positive? && discarded > reads.length / 10
          list << "#{discarded} read(s) were discarded on length or quality, which is " \
                  "#{(discarded * 100.0 / reads.length).round(1)} % of the run"
        end
        substituted = alleles.sum { |allele| allele.kind == :substitution ? allele.count : 0 }
        if modified.positive? && substituted > modified / 5
          list << "#{substituted} read(s) carry only substitutions in the window; a nuclease " \
                  "makes indels, so check these against an unedited control before reading " \
                  "them as editing"
        end
        list
      end
    end
  end
end
