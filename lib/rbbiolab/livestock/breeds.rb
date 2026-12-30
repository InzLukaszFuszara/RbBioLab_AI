# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Livestock
    # The farm-animal reference genomes the application fetches from, and whose
    # genome each of them actually is.
    #
    # A reference assembly of a livestock species is one animal of one breed,
    # and the breed is recorded here because it changes what the reference can
    # be used for:
    #
    # * The allele you intend to install may already be the reference allele.
    #   The ovine reference is a Rambouillet ewe carrying R171 in _PRNP_; a
    #   design read off the reference would look finished before it started.
    # * The breed in the assembly is often not the breed in the project. A
    #   Holstein disease allele is being designed against a Hereford reference.
    # * One assembly is a single haplotype of a cross. The chicken reference
    #   GRCg7b is the maternal (broiler) haplotype of a broiler × White Leghorn
    #   cross, so it is one bird's one chromosome set, not a breed average.
    #
    #   RbBioLab::Livestock::Breeds[:cattle].breed   # => "Hereford"
    #   RbBioLab::Livestock::Breeds[:sheep].notes    # the R171 warning
    #
    # Every figure here was read from the provider's own assembly and BioSample
    # records in the run that added it; the requests are recorded in
    # examples/livestock/provenance.json.
    class Breeds
      # One reference genome of one farm species.
      class Breed
        # [Symbol] registry key, e.g. +:cattle+.
        attr_reader :name
        # [String] the common name of the species.
        attr_reader :animal
        # [String] the binomial.
        attr_reader :species
        # [String, nil] the species key the provider's REST service uses.
        attr_reader :provider_species
        # [String] the assembly's name.
        attr_reader :assembly
        # [String] the assembly's accession.
        attr_reader :accession
        # [String] the breed of the animal the assembly was built from.
        attr_reader :breed
        # [String] that animal's sex, as its BioSample records it.
        attr_reader :sex
        # [Integer] named chromosomes in the assembly's karyotype.
        attr_reader :chromosomes
        # [Integer] nominal gestation or incubation, in days.
        attr_reader :gestation_days
        # [String] who serves the assembly, and under what terms.
        attr_reader :provider
        # [Array<String>] what a design in this genome has to account for.
        attr_reader :notes

        # :call-seq:
        #   Breed.new(name:, animal:, species:, assembly:, accession:, breed:, sex:,
        #             chromosomes:, gestation_days:, provider:, provider_species: nil,
        #             notes: []) -> breed
        #
        # Builds one immutable reference-genome entry. Prefer Breeds.[] for a
        # registered species; this is for a project that brings its own.
        def initialize(name:, animal:, species:, assembly:, accession:, breed:, sex:,
                       chromosomes:, gestation_days:, provider:, provider_species: nil, notes: [])
          @name = name.to_sym
          @animal = animal.freeze
          @species = species.freeze
          @provider_species = provider_species&.freeze
          @assembly = assembly.freeze
          @accession = accession.freeze
          @breed = breed.freeze
          @sex = sex.freeze
          @chromosomes = Integer(chromosomes)
          @gestation_days = Integer(gestation_days)
          @provider = provider.freeze
          @notes = notes.map(&:freeze).freeze
          freeze
        end

        # The sentence a window prints above everything else.
        def headline
          "#{@animal} (#{@species}): #{@assembly} is one #{@breed} #{@sex}, " \
            "#{@chromosomes} named chromosomes"
        end

        # The registry entry as a Hash.
        def to_h
          { name: @name, animal: @animal, species: @species, assembly: @assembly,
            accession: @accession, breed: @breed, sex: @sex, chromosomes: @chromosomes,
            gestation_days: @gestation_days, provider: @provider, notes: @notes }
        end
      end

      # What is said about every answer this registry takes part in.
      STANDING_NOTES = [
        "A reference assembly is one animal of one breed. It says what that animal carried, " \
        "not what the animal in front of you carries.",
        "Gestation and incubation are nominal husbandry figures for the species, given so that " \
        "a plan can be read in generations; they are not measurements made here.",
        "A generation is the unit of this work: a founder is tested, bred and tested again, so " \
        "an edit is a programme rather than an experiment."
      ].freeze

      # The five farm species of the livestock projects, each read from its
      # provider's assembly record and the BioSample of the animal behind it.
      REGISTRY = {
        cattle: Breed.new(
          name: :cattle, animal: "cattle", species: "Bos taurus", provider_species: "bos_taurus",
          assembly: "ARS-UCD2.0", accession: "GCA_002263795.4 (RefSeq GCF_002263795.3)",
          breed: "Hereford", sex: "female", chromosomes: 32, gestation_days: 283,
          provider: "Ensembl and NCBI",
          notes: ["The reference animal is a Hereford cow; the recessive disease alleles of " \
                  "dairy cattle segregate in Holsteins, so the reference carries the healthy " \
                  "allele and says nothing about the frequency of the other one.",
                  "A few elite sires are behind much of the population, which is why a " \
                  "recessive allele spreads before anyone sees a homozygote."]
        ),
        pig: Breed.new(
          name: :pig, animal: "pig", species: "Sus scrofa", provider_species: "sus_scrofa",
          assembly: "Sscrofa11.1", accession: "GCA_000003025.6 (RefSeq GCF_000003025.6)",
          breed: "Duroc", sex: "female", chromosomes: 21, gestation_days: 114,
          provider: "Ensembl and NCBI",
          notes: ["Commercial pigs are crossbred, so a commercial animal is not the Duroc in " \
                  "the assembly and may differ from it at the target site.",
                  "A litter makes a founder's mosaicism visible quickly: siblings of one " \
                  "mating can be genotyped side by side."]
        ),
        sheep: Breed.new(
          name: :sheep, animal: "sheep", species: "Ovis aries", provider_species: "ovis_aries",
          assembly: "ARS-UI_Ramb_v3.0", accession: "GCA_016772045.2 (RefSeq GCF_016772045.2)",
          breed: "Rambouillet", sex: "female", chromosomes: 29, gestation_days: 147,
          provider: "Ensembl and NCBI",
          notes: ["The reference ewe carries R at PRNP codon 171, the residue associated with " \
                  "resistance to classical scrapie, while the RefSeq transcript the scrapie " \
                  "literature numbers from carries Q: at this locus the reference is already " \
                  "the allele a design would set out to install.",
                  "Codons 136, 154 and 171 segregate together in one exon, so a guide placed " \
                  "at one of them sits beside the others."]
        ),
        goat: Breed.new(
          name: :goat, animal: "goat", species: "Capra hircus", provider_species: "capra_hircus",
          assembly: "ARS1", accession: "GCA_001704415.1 (RefSeq GCF_001704415.1)",
          breed: "San Clemente", sex: "male", chromosomes: 30, gestation_days: 150,
          provider: "Ensembl and NCBI",
          notes: ["The reference is a San Clemente buck, a feral landrace, and not one of the " \
                  "dairy breeds scrapie genotyping is usually run in.",
                  "In goats the resistance allele of PRNP is K222, a different codon from the " \
                  "sheep haplotypes: the species do not share the test."]
        ),
        chicken: Breed.new(
          name: :chicken, animal: "chicken", species: "Gallus gallus",
          provider_species: "gallus_gallus", assembly: "bGalGal1.mat.broiler.GRCg7b",
          accession: "GCA_016699485.1 (RefSeq GCF_016699485.2)",
          breed: "broiler (maternal haplotype of a broiler x White Leghorn cross)", sex: "female",
          chromosomes: 42, gestation_days: 21,
          provider: "Ensembl and NCBI",
          notes: ["GRCg7b is one haplotype of one bird: the paternal White Leghorn haplotype " \
                  "is the separate assembly GRCg7w, so the two parents are two references.",
                  "Editing in the chicken usually goes through primordial germ cells in " \
                  "culture, so the edited cells are characterised before any bird exists.",
                  "The 21 days are incubation, not gestation."]
        )
      }.freeze

      class << self
        # :call-seq:
        #   Breeds[name] -> breed
        #
        # Looks up a registered farm species.
        def [](name)
          REGISTRY.fetch(name.to_s.downcase.to_sym) do
            raise UnknownComponentError,
                  "unknown farm species #{name.inspect}; known: #{names.join(", ")}"
          end
        end

        # Every registered species.
        def all = REGISTRY.values

        # The names of every registered species.
        def names = REGISTRY.keys

        # :call-seq:
        #   Breeds.farm?(species) -> true or false
        #
        # True when the name is one of the farm species this module serves. Any
        # other species, a human one included, is not served here.
        def farm?(species)
          key = species.to_s.downcase.tr(" ", "_").to_sym
          REGISTRY.key?(key) ||
            REGISTRY.each_value.any? { |breed| breed.species.downcase.tr(" ", "_").to_sym == key }
        end

        # :call-seq:
        #   Breeds.require_farm!(species) -> breed
        #
        # Returns the registered species, or refuses by name. The refusal is
        # what keeps this module to farm animals: nothing here is a route to a
        # human design, and the germline refusal elsewhere is untouched.
        def require_farm!(species)
          return self[species] if REGISTRY.key?(species.to_s.downcase.to_sym)

          match = REGISTRY.each_value.find do |breed|
            breed.species.casecmp?(species.to_s) || breed.animal.casecmp?(species.to_s)
          end
          return match if match

          raise UnknownComponentError,
                "#{species} is not a farm species this module works on; known: #{names.join(", ")}"
        end
      end
    end
  end
end
