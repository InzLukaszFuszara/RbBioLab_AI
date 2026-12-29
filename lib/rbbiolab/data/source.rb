# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  # The reference-data layer: the registry of external sources, the on-disk
  # cache that makes the application work offline, and the clients that fill it.
  #
  # KNOWLEDGE.md §4: datasets are never redistributed with the software. They
  # are fetched into the user's cache under their own licence, each carries an
  # attribution string that goes into any report built from it, and a dataset
  # with research-use-only or non-commercial terms is marked +restricted+.
  module Data
    # An external reference-data source and the terms it comes with.
    #
    #   RbBioLab::Data::Source[:ensembl].attribution
    #   # => "Data from Ensembl (https://www.ensembl.org), Apache-2.0."
    #
    class Source
      # [Symbol] registry key.
      attr_reader :name
      # [String] human-readable name used in attributions.
      attr_reader :title
      # [String] base URL of the service or download.
      attr_reader :base_url
      # [String] licence or terms, as an SPDX id where one applies.
      attr_reader :licence
      # [Boolean] whether the terms restrict use, e.g. research-use-only.
      attr_reader :restricted
      # [Float] smallest interval in seconds between two requests.
      attr_reader :min_interval
      # [String] what the source provides, for the UI.
      attr_reader :description

      # :call-seq:
      #   Source.new(name:, title:, base_url:, licence:, description:,
      #              restricted: false, min_interval: 0.1) -> source
      #
      # Builds an immutable source description. Prefer Source.[] to look up a
      # registered source; this is for a deployment that adds one of its own.
      def initialize(name:, title:, base_url:, licence:, description:,
                     restricted: false, min_interval: 0.1)
        @name = name.to_sym
        @title = title.freeze
        @base_url = base_url.freeze
        @licence = licence.freeze
        @restricted = restricted
        @min_interval = Float(min_interval)
        @description = description.freeze
        freeze
      end

      # The attribution line that goes into every report built from this source.
      def attribution
        line = "Data from #{@title} (#{@base_url}), #{@licence}."
        @restricted ? "#{line} Restricted terms: check your licence before use." : line
      end

      # True when the terms restrict use.
      def restricted? = @restricted

      # The registered sources, keyed by Symbol.
      REGISTRY = {
        ensembl: new(
          name: :ensembl, title: "Ensembl", base_url: "https://rest.ensembl.org",
          licence: "Apache-2.0 (no restriction on use; attribution requested)",
          description: "Genes, transcripts, regulatory features, sequence",
          min_interval: 0.07
        ),
        ncbi: new(
          name: :ncbi, title: "NCBI E-utilities", base_url: "https://eutils.ncbi.nlm.nih.gov/entrez/eutils",
          licence: "US Government public domain for NCBI-generated content",
          description: "RefSeq records, ClinVar, gene summaries",
          min_interval: 0.34
        ),
        uniprot: new(
          name: :uniprot, title: "UniProt", base_url: "https://rest.uniprot.org",
          licence: "CC BY 4.0",
          description: "Protein entries, domains, isoform mapping"
        ),
        clinvar: new(
          name: :clinvar, title: "ClinVar", base_url: "https://www.ncbi.nlm.nih.gov/clinvar",
          licence: "Public, with submitter-level attribution",
          description: "Variant clinical significance"
        ),
        gnomad: new(
          name: :gnomad, title: "gnomAD", base_url: "https://gnomad.broadinstitute.org",
          licence: "CC0-style free use; citation requested",
          description: "Population allele frequencies"
        ),
        gtex: new(
          name: :gtex, title: "GTEx", base_url: "https://gtexportal.org",
          licence: "Open summary data; individual-level data is controlled access",
          description: "Tissue expression"
        ),
        hpa: new(
          name: :hpa, title: "Human Protein Atlas", base_url: "https://www.proteinatlas.org",
          licence: "CC BY-SA 4.0",
          description: "Tissue and cell expression of proteins"
        ),
        depmap: new(
          name: :depmap, title: "DepMap", base_url: "https://depmap.org",
          licence: "CC BY 4.0",
          description: "Gene essentiality across cell lines"
        ),
        omim: new(
          name: :omim, title: "OMIM", base_url: "https://www.omim.org",
          licence: "Restricted: a licence is required for bulk use",
          description: "Gene-disease relationships", restricted: true
        ),
        hpo: new(
          name: :hpo, title: "Human Phenotype Ontology", base_url: "https://hpo.jax.org",
          licence: "HPO custom open licence",
          description: "Phenotype terms"
        ),
        rcsb: new(
          name: :rcsb, title: "RCSB Protein Data Bank", base_url: "https://files.rcsb.org",
          licence: "CC0 1.0 for the coordinate data",
          description: "Experimental structures of proteins and complexes"
        ),
        alphafold: new(
          name: :alphafold, title: "AlphaFold Protein Structure Database",
          base_url: "https://alphafold.ebi.ac.uk",
          licence: "CC BY 4.0",
          description: "Predicted structures with per-residue confidence"
        ),
        encode: new(
          name: :encode, title: "ENCODE", base_url: "https://www.encodeproject.org",
          licence: "Unrestricted use once released; citation requested",
          description: "Chromatin accessibility, histone marks, cCREs and segmentations"
        ),
        roadmap: new(
          name: :roadmap, title: "Roadmap Epigenomics",
          base_url: "https://egg2.wustl.edu/roadmap",
          licence: "NIH-funded, open; citation requested",
          description: "Reference epigenomes with 15-state ChromHMM segmentations"
        ),
        blueprint: new(
          name: :blueprint, title: "BLUEPRINT",
          base_url: "https://projects.ensembl.org/blueprint",
          licence: "Processed data open; most raw data is managed access through the EGA",
          description: "Haematopoietic epigenomes, including primary CD34+ cells",
          restricted: true
        ),
        ihec: new(
          name: :ihec, title: "IHEC Data Portal", base_url: "https://epigenomesportal.ca",
          licence: "Per-consortium terms; some member datasets are controlled access",
          description: "Reference epigenomes of the member consortia in one index",
          restricted: true
        ),
        jaspar: new(
          name: :jaspar, title: "JASPAR", base_url: "https://jaspar.elixir.no",
          licence: "CC BY 4.0",
          description: "Transcription-factor binding profiles"
        ),
        hocomoco: new(
          name: :hocomoco, title: "HOCOMOCO", base_url: "https://hocomoco.autosome.org",
          licence: "WTFPL, which the project suggests treating as CC BY",
          description: "Human and mouse transcription-factor binding models"
        ),
        mondo: new(
          name: :mondo, title: "MONDO", base_url: "https://mondo.monarchinitiative.org",
          licence: "CC BY 4.0",
          description: "Disease ontology"
        ),
        # The proteome sources of v2.5.0. Each licence below was read from the
        # project's own licence page or data-availability statement on
        # 2026-12-29, not from memory: these terms change, and a wrong one here
        # would be an instruction to break someone's licence.
        interpro: new(
          name: :interpro, title: "InterPro", base_url: "https://www.ebi.ac.uk/interpro",
          licence: "CC0 1.0 for the InterPro data, which includes the Pfam entries",
          description: "Protein families, domains and functional sites"
        ),
        proteinatlas: new(
          name: :proteinatlas, title: "Human Protein Atlas", base_url: "https://www.proteinatlas.org",
          licence: "CC BY 4.0; some third-party data inside it carries its own terms",
          description: "Protein abundance and subcellular localisation across tissues"
        ),
        paxdb: new(
          name: :paxdb, title: "PaxDb", base_url: "https://pax-db.org",
          licence: "CC BY 4.0",
          description: "Absolute protein abundance in parts per million, by tissue"
        ),
        string: new(
          name: :string, title: "STRING", base_url: "https://string-db.org",
          licence: "CC BY 4.0",
          description: "Functional protein-protein association networks with scores"
        ),
        biogrid: new(
          name: :biogrid, title: "BioGRID", base_url: "https://downloads.thebiogrid.org",
          licence: "MIT; cite the contributing authors as well as the repository",
          description: "Curated physical and genetic interactions"
        ),
        corum: new(
          name: :corum, title: "CORUM", base_url: "https://mips.helmholtz-muenchen.de/corum",
          licence: "CC BY 4.0",
          description: "Experimentally characterised mammalian protein complexes"
        ),
        reactome: new(
          name: :reactome, title: "Reactome", base_url: "https://reactome.org",
          licence: "CC0 1.0 for the data; the software is Apache-2.0",
          description: "Curated pathways and reactions"
        ),
        phosphosite: new(
          name: :phosphosite, title: "PhosphoSitePlus", base_url: "https://www.phosphosite.org",
          licence: "Research use only under Cell Signaling Technology's terms; not " \
                   "redistributable, and commercial use needs their agreement",
          description: "Experimentally observed post-translational modification sites",
          restricted: true
        ),
        dbptm: new(
          name: :dbptm, title: "dbPTM", base_url: "https://awi.cuhk.edu.cn/dbPTM",
          licence: "Free for academic use; the site states no redistribution licence",
          description: "Post-translational modification sites collected from the literature",
          restricted: true
        ),
        iedb: new(
          name: :iedb, title: "Immune Epitope Database", base_url: "https://www.iedb.org",
          licence: "CC BY 4.0 for the database, under the IEDB terms of use",
          description: "Experimentally characterised B- and T-cell epitopes with assay outcomes"
        ),
        pride: new(
          name: :pride, title: "PRIDE Archive", base_url: "https://www.ebi.ac.uk/pride",
          licence: "CC0 1.0 as the ProteomeXchange default; a submitter may set other terms",
          description: "Mass-spectrometry proteomics datasets and their identifications"
        ),
        peptideatlas: new(
          name: :peptideatlas, title: "PeptideAtlas", base_url: "https://peptideatlas.org",
          licence: "CC0 1.0 as the ProteomeXchange default; check the build's own statement",
          description: "Reprocessed peptide identifications and spectral libraries"
        ),
        massive: new(
          name: :massive, title: "MassIVE", base_url: "https://massive.ucsd.edu",
          licence: "CC0 1.0 as the ProteomeXchange default; a submitter may set other terms",
          description: "Mass-spectrometry datasets, reanalyses and DIA libraries"
        )
      }.freeze

      class << self
        # :call-seq:
        #   Source[name] -> source
        #
        # Looks up a registered source, raising UnknownComponentError when it is
        # not registered.
        def [](name)
          REGISTRY.fetch(name.to_sym) do
            raise UnknownComponentError, "unknown data source #{name.inspect}; known: #{names.join(", ")}"
          end
        end

        # Every registered source.
        def all = REGISTRY.values

        # Names of every registered source.
        def names = REGISTRY.keys

        # Sources whose terms restrict use.
        def restricted = all.select(&:restricted?)

        # :call-seq:
        #   Source.attributions(names) -> array of string
        #
        # The attribution lines for the sources a report was built from.
        def attributions(names)
          Array(names).map { |name| self[name].attribution }
        end
      end
    end
  end
end
