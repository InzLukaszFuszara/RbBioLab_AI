# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"
require_relative "track"

module RbBioLab
  module Epigenome
    # Cis-regulatory elements, the genes they are linked to, and the motifs of
    # the factors that bind them.
    #
    # An element is easy to annotate and hard to assign. ENCODE's candidate
    # elements are exactly that — candidates, named from accessibility and
    # marks, not from a demonstrated effect on a gene. The link from an element
    # to its target is weaker still: the Activity-by-Contact model computes it,
    # an eQTL measures a correlation in a population, and a CRISPRi perturbation
    # demonstrates it in one cell type. Those three are not the same claim, so
    # each link carries the evidence level of the method that produced it, and
    # the window shows the level beside the link rather than behind it.
    #
    # No position weight matrix ships with the project. The motif catalogue
    # holds the identifier, the factor, the source and its licence, and the
    # matrix itself is fetched into the user's cache from JASPAR or HOCOMOCO —
    # the same rule the part catalogue has followed since v0.6.
    module Regulatory
      # ENCODE's candidate cis-regulatory element classes.
      CCRE_CLASSES = {
        "PLS" => "promoter-like: high accessibility and H3K4me3, within 200 bp of a start site",
        "pELS" => "proximal enhancer-like: accessible with H3K27ac, 200 bp to 2 kb from a start site",
        "dELS" => "distal enhancer-like: accessible with H3K27ac, beyond 2 kb",
        "CA-CTCF" => "accessible and CTCF-bound, without the enhancer marks",
        "CA-TF" => "accessible with a transcription factor bound, no H3K4me3 or H3K27ac",
        "CA-H3K4me3" => "accessible with H3K4me3, away from a start site",
        "TF" => "a factor is bound, but the region is not called accessible"
      }.freeze

      # How a link between an element and a gene was established, and what the
      # method can support. The evidence level travels with every link.
      LINK_METHODS = {
        abc: { label: "Activity-by-Contact", evidence: :inferred,
               says: "computes a score from the element's activity and its contact " \
                     "frequency with the promoter. It is a model fitted to CRISPRi data, " \
                     "so a high score is a prediction, not an observed effect." },
        eqtl: { label: "eQTL", evidence: :published_once,
                says: "a variant in the element correlates with the gene's expression " \
                      "across a population. Correlation in a population is not a " \
                      "demonstration that editing the element changes the gene." },
        crispri: { label: "CRISPRi perturbation", evidence: :replicated,
                   says: "the element was silenced and the gene's expression changed. " \
                         "This is the strongest link available, and it holds for the " \
                         "cell type it was measured in." },
        hi_c: { label: "chromatin contact", evidence: :inferred,
                says: "the element and the promoter are in contact. Contact is " \
                      "necessary for regulation and nowhere near sufficient." },
        correlation: { label: "activity correlation", evidence: :inferred,
                       says: "the element's activity and the gene's expression vary " \
                             "together across cell types. The weakest link in the set." }
      }.freeze

      # The motif collections, with the terms each is offered under. The
      # matrices themselves are never redistributed with the application.
      MOTIF_SOURCES = {
        jaspar: { label: "JASPAR", licence: "CC BY 4.0",
                  base_url: "https://jaspar.elixir.no",
                  description: "curated, non-redundant profiles for many species" },
        hocomoco: { label: "HOCOMOCO", licence: "WTFPL (the project suggests treating it as CC BY)",
                    base_url: "https://hocomoco.autosome.org",
                    description: "human and mouse models built from ChIP-seq and HT-SELEX" }
      }.freeze

      # A link from an element to a gene, and how it was established.
      Link = Struct.new(:element, :gene, :method_name, :score, :cell_type, keyword_init: true) do
        # The method's declaration.
        def method_declaration = LINK_METHODS.fetch(method_name)

        # The evidence level of the method behind the link.
        def evidence = Evidence.level(method_declaration[:evidence])

        # The link as it is printed, with its evidence level beside it.
        def to_s
          format("%s -> %s  [%s, %s]%s", element, gene, method_declaration[:label], evidence,
                 score ? format("  score %.3f", score) : "")
        end

        # The link as data, for +--json+.
        def to_h
          { element: element, gene: gene, method: method_name, score: score,
            evidence: evidence.name, cell_type: cell_type }.compact
        end
      end

      module_function

      # :call-seq:
      #   Regulatory.ccre_class(name) -> string
      #
      # What one candidate element class means.
      def ccre_class(name)
        CCRE_CLASSES[name.to_s.upcase] ||
          raise(UnknownComponentError,
                "unknown cCRE class #{name.inspect}; known: #{CCRE_CLASSES.keys.join(", ")}")
      end

      # Every candidate element class.
      def ccre_classes = CCRE_CLASSES

      # :call-seq:
      #   Regulatory.read_elements(path, cell_type:) -> track
      #
      # Reads candidate cis-regulatory elements from BED, where the name column
      # carries the class. An unknown class is left as it is rather than
      # rejected: the portals add classes, and a file is data, not a contract.
      def read_elements(path, cell_type:)
        Track.read_bed(path, cell_type: cell_type, assay: :ccre, source: File.basename(path),
                             evidence: :published_once)
      end

      # :call-seq:
      #   Regulatory.elements_at(track, chromosome:, start:, stop:, cell_type:) -> array
      #
      # The candidate elements over a region, each as a claim that names its
      # class and the biosample it was called in.
      def elements_at(track, chromosome:, start:, stop:, cell_type:)
        cell = CellType.agree!(track.cell_type, cell_type)
        track.overlapping(chromosome, start, stop).map do |element|
          klass = element.name.to_s.split("_").last.to_s.upcase
          meaning = CCRE_CLASSES[klass] || "class #{klass}, which this version does not describe"
          Evidence::Claim.new(statement: "#{element.locus}: #{meaning}", level: track.evidence,
                              source: track.source, biosample: cell.label)
        end
      end

      # :call-seq:
      #   Regulatory.read_links(path, cell_type:, method_name: :abc) -> array of link
      #
      # Reads element-to-gene links from a tab-separated file whose columns are
      # the element's locus, the gene and, where the method produces one, a
      # score. The method is named by the caller, because the file does not say
      # how the link was established and the evidence level depends entirely on
      # that.
      def read_links(path, cell_type:, method_name: :abc)
        cell = CellType.require!(cell_type)
        LINK_METHODS.fetch(method_name.to_sym) do
          raise UnknownComponentError, "unknown link method #{method_name.inspect}"
        end
        File.readlines(path, chomp: true).filter_map.with_index(1) do |line, number|
          next if line.strip.empty? || line.start_with?("#")

          fields = line.split(/\t|\s+/)
          raise FormatError, "#{path}:#{number}: expected element and gene" if fields.length < 2

          Link.new(element: fields[0], gene: fields[1], method_name: method_name.to_sym,
                   score: Float(fields[2], exception: false), cell_type: cell.name)
        end
      end

      # :call-seq:
      #   Regulatory.targets_of(links, element) -> array of link
      #
      # The links from one element, strongest evidence first. Ordering by
      # evidence rather than by score is deliberate: an ABC score of 0.9 is a
      # model's output and a CRISPRi result is a measurement.
      def targets_of(links, element)
        links.select { |link| link.element == element }
             .sort_by { |link| [-link.evidence.rank, -(link.score || 0)] }
      end

      # :call-seq:
      #   Regulatory.motif_catalogue -> array of hash
      #
      # What the motif collections offer and under what terms. No matrix is
      # listed, because none ships: a matrix is fetched into the user's cache
      # under the collection's own licence.
      def motif_catalogue
        MOTIF_SOURCES.map do |name, source|
          source.merge(name: name,
                       note: "matrices are fetched into the user's cache and never " \
                             "redistributed with the application")
        end
      end
    end
  end
end
