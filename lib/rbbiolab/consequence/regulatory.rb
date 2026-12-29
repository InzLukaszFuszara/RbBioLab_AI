# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../consequence"
require_relative "../epigenome/methylation"
require_relative "../epigenome/architecture"

module RbBioLab
  module Consequence
    # What an edit does to the regulation around it, rather than to the protein.
    #
    # A cut in an intron, a silent substitution or a deletion in a promoter
    # changes no residue and can still change everything: a CpG island broken, a
    # CTCF site removed so that a domain boundary moves, a splicing silencer cut
    # out so that an exon is skipped. And at an imprinted locus the edit is in a
    # different class altogether, because one parental allele carries a mark the
    # other does not.
    #
    # The imprinting warning is deliberately not proportionate to anything: it
    # is raised whenever the edited region touches a control region in the
    # register, with the parental allele named, because an edit there can
    # produce a disorder of imprinting in cells where every other read-out looks
    # normal.
    module Regulatory
      # The motifs this module recognises in a sequence, with what breaking one
      # means. These are consensus motifs, so a match is a place to look.
      MOTIFS = {
        ctcf: { pattern: /CCA[CG][CT]AG[AG][GT]GG[CA][AG][CG]/,
                label: "CTCF core consensus",
                meaning: "CTCF sites hold the boundary between contact domains, and the " \
                         "boundary is where an enhancer stops reaching the wrong promoter",
                citation: "Kim et al. 2007, Cell 128:1231" },
        splice_silencer: { pattern: /[CT]{3}GGG[CT]/, label: "hnRNP A1 silencer motif",
                           meaning: "an exonic splicing silencer: removing one can include an " \
                                    "exon that was being skipped, which is as much a change as " \
                                    "skipping one that was included",
                           citation: "Wang et al. 2004, Cell 119:831" },
        tata: { pattern: /TATA[AT]A[AT]/, label: "TATA box",
                meaning: "a core promoter element; about a quarter of human promoters have " \
                         "one and those that do depend on it",
                citation: "Yang et al. 2007, Gene 389:52" }
      }.freeze

      # Said on every answer.
      MOTIF_IS_A_PLACE_TO_LOOK =
        "A consensus match is a place to look, not a bound factor. Whether a factor occupies " \
        "this site in your cells is a ChIP result, and a site occupied in one cell type is " \
        "often empty in another. Where this matters to the design, check the site in the cell " \
        "type you are editing before treating it as present or absent."

      # Said whenever the edit touches an imprinting control region.
      IMPRINTING_WARNING =
        "This edit touches an imprinting control region. The two parental alleles are not " \
        "equivalent here: one carries the methylation mark and the other does not, so an edit " \
        "that looks heterozygous can remove the regulation entirely or leave it untouched " \
        "depending on which allele was cut. An edit here is not a knockout question. Every " \
        "assay that reads both alleles together will look normal."

      # One thing the edit disturbs.
      Finding = Struct.new(:kind, :name, :from, :to, :overlap, :meaning, :claim,
                           keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h
          { kind: kind, name: name, from: from, to: to, overlap: overlap, meaning: meaning,
            claim: claim&.to_h }.compact
        end
      end

      # What an edited region came to.
      Report = Struct.new(:region, :findings, :imprinted, :warnings, :advice, keyword_init: true) do
        # True when the region touches an imprinting control region.
        def imprinted? = !imprinted.empty?

        # The findings of one kind.
        def of_kind(kind) = findings.select { |finding| finding.kind == kind.to_sym }

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { region: region, findings: findings.map(&:to_h), imprinted: imprinted,
            warnings: warnings, advice: advice }
        end
      end

      module_function

      # The motifs this module recognises.
      def motifs = MOTIFS.keys

      # :call-seq:
      #   Regulatory.assess(sequence, chromosome:, start:, stop:, elements: []) -> Report
      #
      # What an edit between +start+ and +stop+ disturbs. +sequence+ is the
      # region's own bases, so that islands and motifs are found in what is
      # actually there; +elements+ are annotated regulatory elements, as the
      # cCRE reader of v2.1.0 returns them.
      def assess(sequence, chromosome:, start:, stop:, elements: [])
        bases = sequence.to_s.upcase
        raise ValidationError, "an edited region needs its sequence" if bases.empty?

        findings = island_findings(bases, chromosome, start) +
                   motif_findings(bases, start) +
                   element_findings(elements, start, stop)
        imprinted = Epigenome::Methylation.imprinted(chromosome, start, stop)
        build(chromosome, start, stop, findings, imprinted)
      end

      # The CpG islands the edit falls in.
      def island_findings(bases, chromosome, start)
        Epigenome::Methylation.islands(bases, chromosome: chromosome, offset: start)
                              .map do |island|
          Finding.new(kind: :cpg_island, name: "CpG island", from: island.start,
                      to: island.stop, overlap: :inside,
                      meaning: "an edit inside a CpG island changes a promoter's own " \
                               "methylation substrate: the island is what keeps the promoter " \
                               "unmethylated, and a shorter island is a different substrate",
                      claim: Evidence.claim("CpG island at #{island.start}–#{island.stop}",
                                            :measured_here,
                                            source: "Gardiner-Garden and Frommer criteria " \
                                                    "applied to the sequence given"))
        end
      end

      # The consensus motifs in the edited region.
      def motif_findings(bases, start)
        MOTIFS.flat_map do |kind, motif|
          bases.enum_for(:scan, motif[:pattern]).map do
            offset = Regexp.last_match.begin(0)
            Finding.new(kind: kind, name: motif[:label], from: start + offset,
                        to: start + offset + Regexp.last_match(0).length - 1,
                        overlap: :match, meaning: motif[:meaning],
                        claim: Evidence.claim(motif[:label], :inferred, source: motif[:citation]))
          end
        end
      end

      # The annotated elements the edit touches.
      def element_findings(elements, start, stop)
        Array(elements).filter_map do |element|
          from = element.respond_to?(:start) ? element.start : element[:start].to_i
          to = element.respond_to?(:stop) ? element.stop : element[:stop].to_i
          next unless from <= stop && start <= to

          Finding.new(kind: :element,
                      name: element.respond_to?(:kind) ? element.kind.to_s : element[:kind].to_s,
                      from: from, to: to,
                      overlap: from >= start && to <= stop ? :removed : :partial,
                      meaning: element_meaning(from, to, start, stop))
        end
      end

      # What touching this element means.
      def element_meaning(from, to, start, stop)
        if from >= start && to <= stop
          "the element lies wholly inside the edit, so it is removed: whatever it was reaching " \
            "loses it, and an enhancer's target is often not the nearest gene"
        else
          "the edit removes part of the element. A part-enhancer is not a weaker enhancer in " \
            "any predictable proportion: it may be unchanged or dead"
        end
      end

      # The report itself.
      def build(chromosome, start, stop, findings, imprinted)
        Report.new(region: "#{chromosome}:#{start}-#{stop}", findings: findings,
                   imprinted: imprinted.map { |locus| imprinted_hash(locus) },
                   warnings: warnings_for(findings, imprinted),
                   advice: advice_for(findings, imprinted))
      end

      # One imprinted locus as the report carries it.
      def imprinted_hash(locus)
        { label: locus[:label], methylated: locus[:methylated], expressed: locus[:expressed],
          disorder: locus[:disorder] }
      end

      # Everything the designer has to be told.
      def warnings_for(findings, imprinted)
        warnings = [MOTIF_IS_A_PLACE_TO_LOOK]
        imprinted.each do |locus|
          warnings << "#{IMPRINTING_WARNING} The region touches #{locus[:label]}, where the " \
                      "#{locus[:methylated]} allele carries the mark (#{locus[:expressed]}). " \
                      "Loss of imprinting here is associated with #{locus[:disorder]}."
        end
        removed = findings.select { |finding| finding.overlap == :removed }
        unless removed.empty?
          warnings << "#{removed.length} annotated element(s) lie wholly inside the edit: " \
                      "#{removed.map(&:name).join(", ")}."
        end
        warnings
      end

      # What to do next.
      def advice_for(findings, imprinted)
        advice = []
        unless imprinted.empty?
          advice << "Phase the alleles: sequence the edited cells in a way that says which " \
                    "parental allele was edited, because the answer depends on it."
          advice << "Read the methylation of the control region itself after the edit, not " \
                    "only the sequence."
        end
        if findings.any? { |finding| finding.kind == :cpg_island }
          advice << "Measure the promoter's methylation after the edit: an island shortened by " \
                    "an edit can gain methylation that the intact island resisted."
        end
        if findings.any? { |finding| finding.kind == :splice_silencer }
          advice << "Read the transcript, not only the DNA: a disturbed silencer shows up as a " \
                    "different exon content, which no genomic assay sees."
        end
        advice
      end

      private_class_method :build, :warnings_for, :advice_for, :element_meaning, :imprinted_hash
    end
  end
end
