# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"
require_relative "effectors"

module RbBioLab
  module Epigenome
    # Where a gene starts being transcribed, which is the coordinate an
    # epigenome editor is placed against.
    #
    # A repressor or an activator is not aimed at a cut site; it is aimed at a
    # window measured from the transcription start site. That makes the TSS the
    # single most load-bearing number in the design, and it is a number that
    # often has more than one value: most human genes have several annotated
    # start sites, they differ between cell types, and CAGE shows which of them
    # is actually used — in the cells CAGE was run in.
    #
    # So this module never answers with one position when the data holds
    # several. It returns every start site it was given, says which has the most
    # support and in what cells, and warns in words that picking one is a guess.
    #
    #   sites = RbBioLab::Epigenome::Promoter.read_annotation("tss.bed",
    #                                                         cell_type: :k562)
    #   gene  = RbBioLab::Epigenome::Promoter.gene(sites, "MYOD1")
    #   gene.ambiguous?   # => true
    #   gene.dominant.position
    #
    module Promoter
      # How far apart two annotated start sites have to be before choosing
      # between them changes the design. An effector window is a few hundred
      # bases wide, so two sites 50 nt apart share almost all of it.
      SAME_PROMOTER = 100

      # Said whenever a gene has more than one usable start site.
      AMBIGUITY_WARNING =
        "This gene has more than one transcription start site far enough apart to need " \
        "different guides. A single position here is a guess: the start site a gene uses " \
        "differs between cell types, and the effector window is measured from whichever " \
        "one is used in yours. Design against each of them, or measure the start site in " \
        "your own cells with CAGE or 5' RNA-seq before committing to one."

      # Said when the start sites came from annotation alone.
      NO_CAGE_WARNING =
        "These start sites come from annotation, which lists what has been seen in some " \
        "tissue, not what is used in yours. Nothing here says which of them your cells use."

      # One transcription start site.
      Site = Struct.new(:gene, :chromosome, :position, :strand, :source, :evidence,
                        :support, :cell_type, :name, keyword_init: true) do
        # The site as a 1-based locus, the way the interface shows coordinates.
        def locus = "#{chromosome}:#{position + 1}"

        # True when CAGE or another measurement of use backs this site.
        def measured? = !support.nil?

        # The site as a claim carrying its evidence level.
        def claim
          counted = support ? "#{support} CAGE tags" : "annotated, with no measurement of use"
          Evidence.claim("#{gene} start site at #{locus} on the #{strand} strand: #{counted}",
                         evidence, source: source, biosample: cell_type&.to_s)
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { gene: gene, chromosome: chromosome, position: position, strand: strand,
            source: source, evidence: evidence, support: support,
            cell_type: cell_type, name: name }.compact
        end
      end

      # Every start site of one gene, and what can be said about choosing
      # between them.
      class Gene
        # [String] the gene's name, as it was given.
        attr_reader :name
        # [Array<Site>] its start sites, most supported first.
        attr_reader :sites

        # :call-seq:
        #   Gene.new(name, sites) -> gene
        #
        # Groups the start sites of one gene. Promoter.gene builds one.
        def initialize(name, sites)
          @name = name.to_s.freeze
          @sites = sites.sort_by { |site| [-(site.support || -1), site.position] }.freeze
          freeze
        end

        # The start site with the most measured support, or the first annotated
        # one where nothing measured use. Never the only answer: see +ambiguous?+.
        def dominant = @sites.first

        # The start sites far enough from the dominant one to need their own
        # guides.
        def alternatives
          @sites.drop(1).select do |site|
            (site.position - dominant.position).abs >= SAME_PROMOTER
          end
        end

        # True when choosing one start site changes which guides are designed.
        def ambiguous? = !alternatives.empty?

        # True when any site carries a measurement of use.
        def measured? = @sites.any?(&:measured?)

        # What the designer has to be told before a position is used.
        def warnings
          notes = []
          notes << AMBIGUITY_WARNING if ambiguous?
          notes << NO_CAGE_WARNING unless measured?
          notes
        end

        # One claim per start site.
        def claims = @sites.map(&:claim)

        # Hash form for reports and windows.
        def to_h
          { gene: name, sites: @sites.map(&:to_h), ambiguous: ambiguous?,
            measured: measured?, warnings: warnings }
        end
      end

      module_function

      # :call-seq:
      #   Promoter.read_annotation(path, cell_type: nil, source: nil) -> array of Site
      #
      # Start sites from a BED file whose fourth column names the gene and whose
      # sixth gives the strand. The start of the feature is taken as the start
      # site, on either strand, because that is how a TSS BED is written.
      def read_annotation(path, cell_type: nil, source: nil)
        read_rows(path, 4).map do |fields, line|
          strand = fields[5]
          raise FormatError, "a start site needs a strand: #{line}" if strand.nil?

          Site.new(gene: gene_of(fields[3]), chromosome: fields[0],
                   position: Integer(fields[1]), strand: strand == "-" ? :minus : :plus,
                   source: source || File.basename(path.to_s), evidence: :inferred,
                   cell_type: cell_type && CellType.find(cell_type).name, name: fields[3])
        end
      end

      # :call-seq:
      #   Promoter.read_cage(path, cell_type:, source: nil) -> array of Site
      #
      # Start sites measured by CAGE: the same columns, with the fifth read as
      # the tag count that says how much the site is used. CAGE is a
      # measurement in one biosample, so the biosample is required — a start
      # site measured in the wrong cells is exactly as wrong as a chromatin
      # state measured in the wrong cells.
      def read_cage(path, cell_type:, source: nil)
        biosample = CellType.require!(cell_type)
        read_rows(path, 5).map do |fields, _line|
          Site.new(gene: gene_of(fields[3]), chromosome: fields[0],
                   position: Integer(fields[1]), strand: fields[5] == "-" ? :minus : :plus,
                   source: source || File.basename(path.to_s), evidence: :measured_here,
                   support: Integer(Float(fields[4])), cell_type: biosample.name,
                   name: fields[3])
        end
      end

      # :call-seq:
      #   Promoter.gene(sites, name) -> Gene
      #
      # The start sites of one gene, grouped. Raises UnknownComponentError when
      # the files hold none for that name.
      def gene(sites, name)
        wanted = name.to_s.upcase
        found = Array(sites).select { |site| site.gene.to_s.upcase == wanted }
        if found.empty?
          raise UnknownComponentError,
                "no start site for #{name} in the files given; " \
                "genes present: #{Array(sites).map(&:gene).uniq.sort.join(", ")}"
        end

        Gene.new(name, found)
      end

      # The gene names the given sites cover.
      def genes(sites) = Array(sites).map(&:gene).uniq.sort

      # :call-seq:
      #   Promoter.distance(site, position) -> Integer
      #
      # Distance from a start site to a genomic position, counted along the
      # gene's own direction of transcription: negative upstream, positive
      # downstream. This is the number every effector window is expressed in.
      def distance(site, position)
        site.strand == :minus ? site.position - position : position - site.position
      end

      # :call-seq:
      #   Promoter.window(site, effector) -> Range
      #
      # The genomic positions an effector can work from, for this start site.
      # The window is written as distances along transcription, so on the minus
      # strand it lands on the other side of the start site.
      def window(site, effector)
        found = effector.is_a?(Effectors::Effector) ? effector : Effectors[effector]
        edges = [found.window.first, found.window.last].map do |offset|
          site.strand == :minus ? site.position - offset : site.position + offset
        end
        edges.min..edges.max
      end

      # Rows of a BED-like file, with the column count each reader needs.
      def read_rows(path, columns)
        File.readlines(path.to_s).filter_map do |line|
          next if line.strip.empty? || line.start_with?("#", "track", "browser")

          fields = line.strip.split(/\s+/)
          raise FormatError, "expected #{columns}+ columns: #{line.strip}" if fields.length < columns

          [fields, line.strip]
        end
      end

      # The gene a feature name belongs to: everything before the first dot or
      # comma, so that "MYOD1.1" and "MYOD1,p1" group with "MYOD1".
      def gene_of(name) = name.to_s.split(/[.,]/).first

      private_class_method :read_rows, :gene_of
    end
  end
end
