# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Crop
    # The crop reference genomes the application knows how to fetch from, and
    # what each of them makes hard.
    #
    # A crop genome is not a human genome with different gene names. Three
    # properties change what a design means, and each of them is recorded here
    # rather than left for the user to remember:
    #
    # * **Ploidy.** In bread wheat one gene is three genes. A guide that is
    #   perfect on the A copy and mismatched on the D copy knocks out one third
    #   of the function, and the window has to say so.
    # * **Which sequence is in the assembly.** A plantain is AAB; Ensembl Plants
    #   carries the A genome of _Musa acuminata_ and no B genome at all, so a
    #   target in the B genome cannot be scanned against the reference here. A
    #   missing genome is named as missing, never quietly scanned against the
    #   genome that is present.
    # * **What the edit is.** The susceptibility loci crop work edits are the
    #   plant's own genes and its own integrated sequences; the disease is caused
    #   by a pathogen that is not in this registry.
    #
    #   RbBioLab::Crop::Genomes[:wheat].subgenomes   # => ["A", "B", "D"]
    #   RbBioLab::Crop::Genomes[:banana].missing     # => ["B genome (Musa balbisiana)"]
    #
    # Every figure here was read from the provider's own assembly record in the
    # run that added it, and the request that returned it is in
    # examples/crops/provenance.json; none of it is typed from memory.
    class Genomes
      # One reference genome.
      class Genome
        # [Symbol] registry key, e.g. +:wheat+.
        attr_reader :name
        # [String] the crop's common name.
        attr_reader :crop
        # [String] the binomial.
        attr_reader :species
        # [String, nil] the species key this provider's REST service uses.
        attr_reader :provider_species
        # [String] the assembly's name.
        attr_reader :assembly
        # [String] the assembly's accession.
        attr_reader :accession
        # [String] who serves it, and under what terms.
        attr_reader :provider
        # [Integer] how many copies of the basic genome the crop carries.
        attr_reader :ploidy
        # [String] the genome formula, e.g. "AABBDD".
        attr_reader :formula
        # [Array<String>] the subgenome labels, empty for a diploid.
        attr_reader :subgenomes
        # [Integer, nil] nuclear chromosomes in the assembly, nil when the
        # assembly publishes no karyotype.
        attr_reader :chromosomes
        # [Array<String>] what a design in this genome has to account for.
        attr_reader :notes
        # [Array<String>] sequence this registry cannot get for the crop.
        attr_reader :missing

        # :call-seq:
        #   Genome.new(name:, crop:, species:, assembly:, accession:, provider:,
        #              ploidy:, formula:, provider_species: nil, subgenomes: [],
        #              chromosomes: nil, notes: [], missing: []) -> genome
        #
        # Builds one immutable reference genome. Prefer Genomes.[] to look up a
        # registered crop; this is for a project that brings its own.
        def initialize(name:, crop:, species:, assembly:, accession:, provider:, ploidy:, formula:,
                       provider_species: nil, subgenomes: [], chromosomes: nil, notes: [], missing: [])
          @name = name.to_sym
          @crop = crop.freeze
          @species = species.freeze
          @provider_species = provider_species&.freeze
          @assembly = assembly.freeze
          @accession = accession.freeze
          @provider = provider.freeze
          @ploidy = Integer(ploidy)
          @formula = formula.freeze
          @subgenomes = subgenomes.map(&:freeze).freeze
          @chromosomes = chromosomes
          @notes = notes.map(&:freeze).freeze
          @missing = missing.map(&:freeze).freeze
          freeze
        end

        # True when the crop carries more than one copy of the basic genome.
        def polyploid? = @ploidy > 2

        # How many copies of a gene a design has to reach, which in a
        # polyploid is the number of subgenomes and not one.
        def copies = @subgenomes.empty? ? 1 : @subgenomes.length

        # True when some sequence of this crop cannot be fetched here.
        def incomplete? = !@missing.empty?

        # The sentence a design window prints above everything else.
        def headline
          "#{@crop} (#{@species}), #{@formula}: a target gene is #{copies} " \
            "#{copies == 1 ? "copy" : "copies"} in #{@assembly}"
        end

        # The registry entry as a Hash.
        def to_h
          { name: @name, crop: @crop, species: @species, assembly: @assembly,
            accession: @accession, provider: @provider, ploidy: @ploidy, formula: @formula,
            subgenomes: @subgenomes, chromosomes: @chromosomes, copies: copies,
            notes: @notes, missing: @missing }
        end
      end

      # The genomes of the five crop projects, each read from its provider.
      REGISTRY = {
        rice: Genome.new(
          name: :rice, crop: "rice", species: "Oryza sativa Japonica Group",
          provider_species: "oryza_sativa", assembly: "IRGSP-1.0", accession: "GCA_001433935.1",
          provider: "Ensembl Plants REST, Apache-2.0", ploidy: 2, formula: "AA",
          chromosomes: 12,
          notes: ["Gene identifiers are RAP-DB locus ids (Os08g0535200), not Ensembl stable ids.",
                  "Bacterial blight is edited in the promoter: the sequence that matters sits " \
                  "upstream of the gene, so a design must be run on the gene region expanded 5'."]
        ),
        wheat: Genome.new(
          name: :wheat, crop: "bread wheat", species: "Triticum aestivum",
          provider_species: "triticum_aestivum", assembly: "IWGSC", accession: "GCA_900519105.1",
          provider: "Ensembl Plants REST, Apache-2.0", ploidy: 6, formula: "AABBDD",
          subgenomes: %w[A B D], chromosomes: 21,
          notes: ["One gene is three homoeologs, one per subgenome; a knockout phenotype " \
                  "usually needs all three.",
                  "A guide perfect on one homoeolog may be mismatched on another: check the " \
                  "spacer against every copy before trusting a single design.",
                  "The assembly also carries an unplaced-sequence region (Un), so a scan " \
                  "restricted to the 21 chromosomes is not a whole-genome scan."]
        ),
        tomato: Genome.new(
          name: :tomato, crop: "tomato", species: "Solanum lycopersicum",
          assembly: "SLM_r2.1", accession: "NC_090803.1 (chromosome 4)",
          provider: "NCBI Nucleotide, US Government public domain", ploidy: 2, formula: "AA",
          chromosomes: 12,
          notes: ["Published work names ITAG loci (Solyc04g049090); this registry reaches the " \
                  "locus through the NCBI gene record and its chromosome accession, and the " \
                  "two namings have to be matched by hand."]
        ),
        cassava: Genome.new(
          name: :cassava, crop: "cassava", species: "Manihot esculenta",
          provider_species: "manihot_esculenta", assembly: "M.esculenta_v8",
          accession: "GCA_001659605.2", provider: "Ensembl Plants REST, Apache-2.0",
          ploidy: 2, formula: "AA", chromosomes: 18,
          notes: ["The assembly's chromosomes are named by their INSDC accessions " \
                  "(CM004387.2 and on), not 1 to 18.",
                  "Cassava is clonally propagated, so an edited plant is multiplied as it is: " \
                  "a mosaic plant stays mosaic, and the mosaicism assay is not optional."]
        ),
        banana: Genome.new(
          name: :banana, crop: "banana and plantain", species: "Musa acuminata",
          provider_species: "musa_acuminata", assembly: "Musa_acuminata_v2",
          accession: "GCA_904845865.1", provider: "Ensembl Plants REST, Apache-2.0",
          ploidy: 3, formula: "AAB in plantain; the assembly is an A genome",
          subgenomes: %w[A1 A2 B],
          notes: ["The reference is an A genome. A plantain such as Gonja Manjaya is AAB, " \
                  "so neither its B genome nor its copy number is in the reference.",
                  "This assembly's Ensembl record publishes no karyotype, so the chromosome " \
                  "count is not stated here.",
                  "The target of the published work is an integrated virus (eBSV), which is " \
                  "in the plant's genome and is not one of the plant's genes."],
          missing: ["B genome (Musa balbisiana)",
                    "the eBSV integrations themselves, which are absent from the A genome"]
        )
      }.freeze

      class << self
        # :call-seq:
        #   Genomes[name] -> genome
        #
        # Looks up a registered crop genome.
        def [](name)
          REGISTRY.fetch(name.to_s.downcase.to_sym) do
            raise UnknownComponentError,
                  "unknown crop genome #{name.inspect}; known: #{names.join(", ")}"
          end
        end

        # Every registered crop genome.
        def all = REGISTRY.values

        # Names of every registered crop genome.
        def names = REGISTRY.keys

        # Every registered polyploid.
        def polyploids = all.select(&:polyploid?)
      end
    end
  end
end
