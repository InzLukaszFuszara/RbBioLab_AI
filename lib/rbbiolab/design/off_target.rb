# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "guide"
require_relative "scoring"
require_relative "../native"

module RbBioLab
  module Design
    # One candidate off-target site of a guide.
    #
    # +position+ is the 0-based plus-strand start of the protospacer in the
    # reference that was scanned.
    OffTargetHit = Struct.new(:position, :strand, :mismatches, :protospacer, :pam,
                              :score, :on_target_site, :bulge_kind, :bulge_size, :bulge_offset,
                              keyword_init: true) do
      # True when this hit is the guide's intended site.
      def on_target? = !!on_target_site

      # True when the guide can only pair with this site by looping a base out.
      def bulged? = !bulge_kind.nil? && bulge_kind != :none

      # Mismatches plus looped-out bases: how far the site is from the guide.
      def edits = mismatches + bulge_size.to_i

      # How the bulge is written in a report, e.g. "DNA bulge of 1 at 7".
      def bulge_label
        return nil unless bulged?

        "#{bulge_kind.to_s.upcase} bulge of #{bulge_size} at #{bulge_offset}"
      end

      # Positions, counted from the PAM-proximal end, at which the site differs
      # from the guide. The GUI highlights these in the off-target view. For a
      # bulged site the two sequences are of different lengths, so only the
      # positions they share are compared.
      def mismatch_positions(guide)
        on = guide.spacer.to_s
        off = protospacer.to_s
        shared = [on.length, off.length].min
        indices = (0...shared).reject { |i| on[i] == off[i] }
        if guide.nuclease.pam_side == :three_prime
          indices.map { |i| on.length - i }
        else
          indices.map do |i|
            i + 1
          end
        end
      end

      # Hash form for reports, the CLI and the project store.
      def to_h
        {
          position: position, strand: strand, mismatches: mismatches,
          protospacer: protospacer.to_s, pam: pam, score: score&.round(6),
          on_target: on_target?, bulge: bulge_label, edits: edits
        }
      end
    end

    # Mismatch-tolerant off-target search over a reference sequence.
    #
    #   hits = RbBioLab::Design::OffTarget.scan(guide, chromosome_slice, max_mismatches: 3)
    #   hits.reject(&:on_target?).max_by(&:score)
    #
    # .scan holds its reference in memory, so it is for a slice — an exon, a
    # locus, a construct — and refuses one larger than MAX_REFERENCE rather than
    # running for hours. .scan_file reads a FASTA genome in overlapping windows
    # instead, so a genome-wide search needs no more memory than one window.
    #
    # From v0.4.1 a scan can allow **bulges**: a site with a base the guide does
    # not have, or missing one the guide does have, still pairs by looping the
    # odd base out, and such sites are invisible to a mismatch-only search.
    module OffTarget
      # Largest reference .scan accepts in memory, in bases.
      MAX_REFERENCE = 20_000_000

      # Bases read at a time by .scan_file.
      WINDOW_BASES = 1_000_000

      # Penalty a looped-out base applies to the CFD-style score. A bulged
      # duplex does cleave, less well; the factor is a planning figure, like
      # the rest of the heuristic.
      BULGE_PENALTY = 0.2

      module_function

      # :call-seq:
      #   OffTarget.scan(guide, reference, max_mismatches: 3, max_bulge: 0,
      #                  native: true) -> array of OffTargetHit
      #
      # Every site in +reference+, on both strands, whose protospacer differs
      # from the guide's by at most +max_mismatches+ mismatches and +max_bulge+
      # looped-out bases. Hits are scored with Scoring.cfd and returned in
      # descending score order; the guide's own site is included and marked with
      # OffTargetHit#on_target?.
      #
      # Raises Error when +reference+ is longer than MAX_REFERENCE; use
      # .scan_file for a genome.
      def scan(guide, reference, max_mismatches: 3, max_bulge: 0, native: true)
        text = reference.respond_to?(:to_s) ? reference.to_s : reference
        if text.length > MAX_REFERENCE
          raise Error,
                "reference of #{text.length} bases exceeds the in-memory limit of " \
                "#{MAX_REFERENCE}; scan a genome with OffTarget.scan_file"
        end

        matches = raw(guide, text, max_mismatches, max_bulge, native)
        matches.map { |match| hit_for(guide, text, match) }
               .sort_by { |hit| [-hit.score, hit.position] }
      end

      # :call-seq:
      #   OffTarget.scan_file(guide, path, max_mismatches: 3, max_bulge: 0,
      #                       top: 1000) { |record, hits| ... } -> array of hash
      #
      # A genome-wide scan: reads +path+, a FASTA file, one record at a time in
      # overlapping windows of WINDOW_BASES, so memory stays flat however large
      # the genome is. Returns the best +top+ hits across the whole file, each
      # with the record it came from and the position within that record.
      #
      # The overlap between windows is one protospacer, so a site that straddles
      # a window boundary is still found; a hit seen twice at the same place is
      # reported once.
      def scan_file(guide, path, max_mismatches: 3, max_bulge: 0, top: 1_000, native: true)
        found = []
        each_window(path) do |record, offset, chunk|
          hits = scan(guide, chunk, max_mismatches: max_mismatches, max_bulge: max_bulge,
                                    native: native)
          hits.each do |hit|
            entry = { record: record, position: hit.position + offset, hit: hit }
            found << entry
          end
          yield(record, hits) if block_given?
        end
        deduplicate(found).sort_by { |entry| [-entry[:hit].score, entry[:position]] }.first(top)
      end

      # Reads a FASTA file in overlapping windows, yielding the record name, the
      # offset of the window within that record, and the window itself.
      def each_window(path, window: WINDOW_BASES, overlap: 64)
        record = nil
        buffer = +""
        offset = 0
        flush = lambda do |final|
          while buffer.length >= window || (final && !buffer.empty?)
            chunk = buffer[0, window]
            yield(record, offset, chunk)
            break if final && buffer.length <= window

            advance = window - overlap
            buffer = buffer[advance..] || +""
            offset += advance
          end
        end

        File.foreach(path) do |line|
          if line.start_with?(">")
            flush.call(true)
            record = line[1..].strip.split(/\s/).first
            buffer = +""
            offset = 0
          else
            buffer << line.strip.upcase
            flush.call(false)
          end
        end
        flush.call(true)
      end

      # Drops a hit reported twice because it fell in two overlapping windows.
      def deduplicate(entries)
        entries.uniq { |entry| [entry[:record], entry[:position], entry[:hit].strand] }
      end

      # :call-seq:
      #   OffTarget.specificity(guide, hits) -> float
      #
      # Guide-level specificity from a scan result: the off-target scores are
      # summed and fed to Scoring.specificity. The on-target hit is excluded.
      def specificity(guide, hits)
        Scoring.specificity(guide, hits.reject(&:on_target?).map(&:score))
      end

      # The raw scan, with or without a bulge budget, in one shape: a Hash per
      # match, so the bulge fields travel together with the rest.
      def raw(guide, text, max_mismatches, max_bulge, native)
        rows = if max_bulge.to_i.zero?
                 Native.offtarget_scan(text, guide.spacer.to_s, max_mismatches, native: native)
                       .map { |position, strand, count| [position, strand, count, :none, 0, 0] }
               else
                 Native.offtarget_scan_bulge(text, guide.spacer.to_s, max_mismatches,
                                             max_bulge.to_i, native: native)
               end
        rows.map do |row|
          { position: row[0], strand: row[1], mismatches: row[2],
            kind: row[3], size: row[4], offset: row[5] }
        end
      end

      # Builds one OffTargetHit, reading the PAM next to the matched site.
      def hit_for(guide, text, match)
        position = match[:position]
        strand = match[:strand]
        kind = match.fetch(:kind, :none)
        size = match.fetch(:size, 0)
        enzyme = guide.nuclease
        width = guide.length + (kind == :dna ? size : 0) - (kind == :rna ? size : 0)
        protospacer = text[position, width].to_s
        protospacer = Native.ruby_revcomp(protospacer) if strand == :minus
        pam = pam_at(text, position, width, enzyme, strand)

        OffTargetHit.new(
          position: position, strand: strand, mismatches: match[:mismatches],
          protospacer: protospacer, pam: pam, bulge_kind: kind, bulge_size: size,
          bulge_offset: match.fetch(:offset, 0),
          on_target_site: position == guide.start && strand == guide.strand,
          score: score_for(guide, protospacer, pam, strand, match)
        )
      end

      # The CFD-style score, with the bulge penalty where the alignment needed
      # one.
      def score_for(guide, protospacer, pam, strand, bulge)
        aligned = aligned_site(guide, protospacer, strand, bulge)
        score = Scoring.cfd(guide, aligned, offtarget_pam: pam)
        kind = bulge.fetch(:kind, :none)
        kind == :none ? score : score * (BULGE_PENALTY**bulge.fetch(:size, 0))
      end

      # :call-seq:
      #   OffTarget.aligned_site(guide, protospacer, strand, bulge) -> string
      #
      # The site written against the guide base for base, so that a bulged hit
      # can be scored like any other: the looped-out genomic bases are taken
      # out, and bases the guide loops out are replaced by +N+, which the
      # mismatch model treats as a mismatch wherever it falls.
      #
      # The bulge offset the scanner reports is an index into the probe — the
      # spacer on the plus strand, its reverse complement on the minus — so the
      # site is turned into that orientation first and turned back afterwards.
      def aligned_site(guide, protospacer, strand, bulge)
        kind = bulge[:kind]
        return protospacer.to_s if kind == :none || kind.nil?

        size = bulge[:size].to_i
        offset = bulge[:offset].to_i
        site = strand == :minus ? Native.ruby_revcomp(protospacer.to_s) : protospacer.to_s
        aligned = if kind == :dna
                    site[0, offset].to_s + site[(offset + size)..].to_s
                  else
                    site[0, offset].to_s + ("N" * size) + site[offset..].to_s
                  end
        aligned = aligned[0, guide.length].to_s.ljust(guide.length, "N")
        strand == :minus ? Native.ruby_revcomp(aligned) : aligned
      end

      # The PAM bases that belong to a site, in the site's own orientation, or
      # an empty string when the PAM would fall outside the reference.
      def pam_at(text, position, spacer_length, enzyme, strand)
        width = enzyme.pam_length
        three_prime = enzyme.pam_side == :three_prime
        at = if (three_prime && strand == :plus) || (!three_prime && strand == :minus)
               position + spacer_length
             else
               position - width
             end
        return "" if at.negative? || at + width > text.length

        bases = text[at, width]
        strand == :minus ? Native.ruby_revcomp(bases) : bases
      end

      private_class_method :hit_for, :pam_at, :raw, :score_for, :deduplicate
    end
  end
end
