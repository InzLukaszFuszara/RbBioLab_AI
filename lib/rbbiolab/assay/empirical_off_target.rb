# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../assay"

module RbBioLab
  module Assay
    # Measured off-target sites, imported from the assays that find them.
    #
    #   sites = RbBioLab::Assay::EmpiricalOffTarget.import(:guide_seq, path)
    #   sites.first.reads        # how much evidence this site has
    #
    # A predicted off-target site and a measured one are different kinds of
    # claim, and RbBioLab AI keeps them apart: a prediction ranks where to look,
    # a measurement says what was found in a particular cell type with a
    # particular dose. #compare says which predicted sites the assay confirmed,
    # which it missed, and which it found that no prediction named — the last
    # being the ones that matter, since they are invisible to design.
    module EmpiricalOffTarget
      # The assays RbBioLab AI imports, and what each one's evidence means.
      ASSAYS = {
        guide_seq: {
          label: "GUIDE-seq", column: "reads", context: :cells,
          note: "Double-strand breaks tagged in living cells by an integrated " \
                "double-stranded oligodeoxynucleotide, so the sites are the ones " \
                "that were cut in that cell type at that dose.",
          caveat: "Needs the tag to integrate, so it under-reports in cells that " \
                  "take the oligo poorly, and misses nicks.",
          reference: "Tsai et al. 2015, Nat Biotechnol 33:187"
        },
        circle_seq: {
          label: "CIRCLE-seq / CHANGE-seq", column: "reads", context: :cell_free,
          note: "Circularised genomic DNA cut in vitro, which is the most " \
                "sensitive assay there is and needs no cell.",
          caveat: "Cell-free, so it reports sites that chromatin never exposes; " \
                  "a hit here is a candidate to check in cells, not a finding.",
          reference: "Tsai et al. 2017, Nat Methods 14:607"
        },
        discover_seq: {
          label: "DISCOVER-seq", column: "reads", context: :cells,
          note: "MRE11 recruitment mapped by ChIP, so it sees repair as it " \
                "happens and works in tissue and in animals.",
          caveat: "Catches a break only while repair is under way, so timing " \
                  "decides what it sees.",
          reference: "Wienert et al. 2019, Science 364:286"
        },
        rhampseq: {
          label: "rhAmpSeq", column: "indel_fraction", context: :cells,
          note: "Targeted amplicon sequencing of a panel of candidate sites, " \
                "which is how a site found by another assay is quantified.",
          caveat: "Only sees the sites on the panel, so it cannot discover one.",
          reference: "Dobosy et al. 2011, BMC Biotechnol 11:80"
        }
      }.freeze

      # Evidence below this fraction of the on-target signal is background.
      BACKGROUND = 0.001

      # One measured site.
      Site = Struct.new(:assay, :chromosome, :start, :strand, :sequence, :mismatches,
                        :reads, :indel_fraction, :gene, keyword_init: true) do
        # The site in the 1-based inclusive form reports use.
        def locus = "#{chromosome}:#{start + 1}"

        # Whichever measure the assay reports, as a number.
        def evidence = (indel_fraction || reads).to_f

        # Whether this site sits in a gene, which is what decides if it matters.
        def genic? = !(gene.nil? || gene.empty?)
      end

      # An import: the sites and what the assay can and cannot say.
      Import = Struct.new(:assay, :sites, :on_target, :notes, :warnings, keyword_init: true) do
        # Sites above background, most evidence first.
        def ranked(floor: BACKGROUND)
          threshold = on_target ? on_target.evidence * floor : 0
          sites.reject { |site| site == on_target || site.evidence < threshold }
               .sort_by { |site| -site.evidence }
        end

        # How many sites the assay found besides the intended one.
        def off_target_count = ranked.length
      end

      module_function

      # :call-seq:
      #   import(assay, path, guide: nil) -> import
      #
      # Reads a tab- or comma-separated table of sites as the named assay
      # reports them. The columns are matched by name, because every assay's
      # tool writes them in its own order.
      def import(assay, path, guide: nil)
        parse(assay, File.read(path), guide: guide)
      end

      # :call-seq:
      #   parse(assay, text, guide: nil) -> import
      #
      # Parses the table in +text+.
      def parse(assay, text, guide: nil)
        entry = self[assay]
        rows = table(text)
        raise FormatError, "no rows in the #{entry[:label]} table" if rows.empty?

        sites = rows.map { |row| site_for(assay, row) }
        on_target = on_target_for(sites, guide)
        Import.new(assay: assay.to_sym, sites: sites, on_target: on_target,
                   notes: notes_for(entry, sites), warnings: warnings_for(entry, sites, on_target))
      end

      # An assay entry by name.
      def [](name)
        ASSAYS.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown off-target assay #{name.inspect}; known: #{ASSAYS.keys.join(", ")}"
        end
      end

      # The table as an array of hashes keyed by lower-case column name.
      def table(text)
        lines = text.to_s.each_line.map(&:chomp).reject { |line| line.empty? || line.start_with?("#") }
        return [] if lines.empty?

        separator = lines.first.include?("\t") ? "\t" : ","
        header = lines.first.split(separator).map { |name| name.strip.downcase }
        lines.drop(1).map { |line| header.zip(line.split(separator).map(&:strip)).to_h }
      end

      # One site from a table row.
      def site_for(assay, row)
        Site.new(assay: assay.to_sym,
                 chromosome: row["chromosome"] || row["chrom"] || row["chr"],
                 start: (row["start"] || row["position"] || row["pos"]).to_i,
                 strand: (row["strand"] || "+") == "-" ? :minus : :plus,
                 sequence: (row["sequence"] || row["site"] || "").upcase,
                 mismatches: row["mismatches"]&.to_i,
                 reads: row["reads"]&.to_i,
                 indel_fraction: row["indel_fraction"]&.to_f,
                 gene: row["gene"])
      end

      # The intended site: the one matching the guide, or the strongest.
      def on_target_for(sites, guide)
        return sites.max_by(&:evidence) if guide.nil?

        spacer = guide.respond_to?(:spacer) ? guide.spacer.to_s.upcase : guide.to_s.upcase
        sites.find { |site| site.sequence.include?(spacer) } || sites.max_by(&:evidence)
      end

      # :call-seq:
      #   compare(import, predicted) -> hash
      #
      # Compares an import against predicted sites. Returns the confirmed
      # predictions, the predictions the assay did not support, and the measured
      # sites no prediction named.
      def compare(import, predicted)
        measured = import.ranked
        predicted_sequences = predicted.map { |hit| sequence_of(hit) }.compact
        measured_sequences = measured.map(&:sequence)
        { confirmed: predicted.select { |hit| measured_sequences.include?(sequence_of(hit)) },
          unconfirmed: predicted.reject { |hit| measured_sequences.include?(sequence_of(hit)) },
          unpredicted: measured.reject { |site| predicted_sequences.include?(site.sequence) } }
      end

      # The sequence of a predicted hit, whatever shape it comes in.
      def sequence_of(hit)
        return hit.sequence.to_s.upcase if hit.respond_to?(:sequence)
        return hit[:sequence].to_s.upcase if hit.respond_to?(:[])

        nil
      end

      # What the assay measured.
      def notes_for(entry, sites)
        ["#{entry[:label]}: #{entry[:note]}",
         "#{sites.length} site(s) in the table.",
         "Measured #{entry[:context] == :cells ? "in cells" : "cell-free"}.",
         "Reference: #{entry[:reference]}."]
      end

      # What the assay cannot say.
      def warnings_for(entry, sites, on_target)
        list = [entry[:caveat]]
        if on_target && on_target.mismatches.to_i.positive?
          list << "no site in the table matches the guide, so the strongest site was taken " \
                  "as the intended one; check that the on-target site is in the table"
        end
        genic = sites.count(&:genic?)
        if genic.positive?
          list << "#{genic} of #{sites.length} site(s) fall in a gene; those are the ones to " \
                  "quantify in the cell type you will use"
        end
        list
      end
    end
  end
end
