# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../io"

module RbBioLab
  module IO
    # Reader for GFF3 annotation files: genes, transcripts, exons, UTRs, CDS and
    # regulatory features.
    #
    #   annotations = RbBioLab::IO::Gff3.read("HBB.gff3")
    #   gene = annotations.genes.first
    #   gene.transcripts.first.exons.length
    #
    # Coordinates in the file are 1-based inclusive; every feature this reader
    # produces is **0-based half-open**, like the rest of the domain layer.
    module Gff3
      # One feature of the file.
      Feature = Struct.new(:kind, :seqid, :start, :stop, :strand, :id, :parent, :attributes,
                           keyword_init: true) do
        # Length of the feature in bases.
        def length = stop - start

        # The display name: +Name+, else +gene_name+, else the id.
        def name = attributes["Name"] || attributes["gene_name"] || id

        # The biotype, e.g. +protein_coding+.
        def biotype = attributes["biotype"] || attributes["gene_biotype"]

        # True when the feature is on the minus strand.
        def minus? = strand == :minus
      end

      # A gene with its transcripts.
      Gene = Struct.new(:feature, :transcripts, keyword_init: true) do
        # Delegates to the underlying feature.
        def id = feature.id
        # Display name of the gene.
        def name = feature.name
        # 0-based start of the gene.
        def start = feature.start
        # 0-based half-open end of the gene.
        def stop = feature.stop
        # Strand of the gene.
        def strand = feature.strand
        # The longest transcript, the usual default for a design.
        def canonical_transcript = transcripts.max_by { |t| t.exons.sum(&:length) }
      end

      # A transcript with its exons, CDS parts and UTRs.
      Transcript = Struct.new(:feature, :exons, :cds, :utrs, keyword_init: true) do
        # Transcript id.
        def id = feature.id
        # Display name of the transcript.
        def name = feature.name
        # Strand of the transcript.
        def strand = feature.strand
        # Total exonic length.
        def length = exons.sum(&:length)
        # True when the transcript has coding parts.
        def coding? = !cds.empty?
      end

      # Everything read from one file.
      Annotations = Struct.new(:genes, :regulatory, :features, keyword_init: true) do
        # The gene with this id or name, or +nil+.
        def gene(name_or_id)
          genes.find { |g| g.id == name_or_id || g.name == name_or_id }
        end

        # Features that overlap the half-open range <tt>[from, to)</tt> on +seqid+.
        def overlapping(seqid, from, to)
          features.select { |f| f.seqid == seqid && f.start < to && f.stop > from }
        end
      end

      # Feature kinds treated as transcripts.
      TRANSCRIPT_KINDS = %w[mRNA transcript lnc_RNA miRNA ncRNA rRNA snRNA snoRNA tRNA].freeze

      # Feature kinds treated as regulatory elements.
      REGULATORY_KINDS = %w[promoter enhancer silencer CTCF_binding_site TF_binding_site
                            open_chromatin_region regulatory_region].freeze

      module_function

      # :call-seq:
      #   Gff3.read(path) -> Annotations
      #
      # Reads a GFF3 file, gzipped or plain.
      def read(path)
        text = if path.to_s.end_with?(".gz")
                 require "zlib"
                 Zlib::GzipReader.open(path, &:read)
               else
                 File.read(path)
               end
        parse(text)
      end

      # :call-seq:
      #   Gff3.parse(text) -> Annotations
      #
      # Parses GFF3 +text+. Raises FormatError when a data line does not have
      # nine tab-separated columns.
      def parse(text)
        features = text.to_s.each_line.filter_map { |line| feature_for(line) }
        by_parent = features.group_by(&:parent)

        genes = features.select { |f| %w[gene pseudogene].include?(f.kind) }
                        .map { |gene| build_gene(gene, by_parent) }
        regulatory = features.select { |f| REGULATORY_KINDS.include?(f.kind) }

        Annotations.new(genes: genes, regulatory: regulatory, features: features)
      end

      # One Feature from a data line, or +nil+ for a comment or blank line.
      def feature_for(line)
        return nil if line.start_with?("#") || line.strip.empty?

        columns = line.chomp.split("\t")
        raise FormatError, "GFF3 line has #{columns.length} columns, expected 9" unless columns.length == 9

        attributes = parse_attributes(columns[8])
        Feature.new(
          kind: columns[2], seqid: columns[0],
          start: columns[3].to_i - 1, stop: columns[4].to_i,
          strand: columns[6] == "-" ? :minus : :plus,
          id: attributes["ID"], parent: attributes["Parent"], attributes: attributes
        )
      end

      # The attribute column as a Hash, with percent-decoding.
      def parse_attributes(column)
        column.to_s.split(";").each_with_object({}) do |pair, attributes|
          key, value = pair.split("=", 2)
          next if key.nil? || value.nil?

          attributes[key.strip] = decode(value)
        end
      end

      # Percent-decodes a GFF3 attribute value.
      def decode(value)
        value.gsub(/%([0-9A-Fa-f]{2})/) { [Regexp.last_match(1).hex].pack("C") }
      end

      # Assembles a gene with its transcripts and their parts.
      def build_gene(gene, by_parent)
        transcripts = (by_parent[gene.id] || [])
                      .select { |f| TRANSCRIPT_KINDS.include?(f.kind) }
                      .map { |transcript| build_transcript(transcript, by_parent) }
        Gene.new(feature: gene, transcripts: transcripts)
      end

      # Assembles a transcript from the features that name it as their parent.
      def build_transcript(transcript, by_parent)
        parts = by_parent[transcript.id] || []
        Transcript.new(
          feature: transcript,
          exons: parts.select { |f| f.kind == "exon" }.sort_by(&:start),
          cds: parts.select { |f| f.kind == "CDS" }.sort_by(&:start),
          utrs: parts.select { |f| f.kind.end_with?("UTR") }.sort_by(&:start)
        )
      end

      private_class_method :build_gene, :build_transcript
    end
  end
end
