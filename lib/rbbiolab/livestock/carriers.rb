# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  module Livestock
    # How common a disease allele is in a breed, study by study, and what the
    # user's own genotype counts say.
    #
    # A recessive disease allele in livestock is a population fact before it is
    # a molecular one: it spreads through a few sires, and it is seen as
    # affected calves only once it is already common. This class keeps the
    # published surveys of the alleles the livestock tutorials work on and
    # reports them **one by one, with their breed, their country and the number
    # of animals behind them**. It never averages them into one prevalence,
    # because a frequency belongs to the population it was measured in.
    #
    #   RbBioLab::Livestock::Carriers.surveys(:blad).first.value   # => 0.15
    #   count = RbBioLab::Livestock::Carriers.count(reference: 184, heterozygous: 16)
    #   count.allele_frequency                                     # => 0.04
    #
    # Two different numbers are reported in this literature and they are not
    # interchangeable: the proportion of animals that are carriers, and the
    # frequency of the allele. Each survey says which one it gives.
    class Carriers
      # One published survey.
      class Survey
        # [Symbol] which allele was surveyed.
        attr_reader :allele
        # [String] the breed it was surveyed in.
        attr_reader :breed
        # [String] where.
        attr_reader :country
        # [Integer, nil] how many animals, nil when the report does not say.
        attr_reader :animals
        # [Symbol] +:carriers+ or +:allele_frequency+.
        attr_reader :measure
        # [Float] the value, as a proportion.
        attr_reader :value
        # [String] the published work this entry was read from.
        attr_reader :reference
        # [String, nil] anything the figure cannot be read without.
        attr_reader :note

        # :call-seq:
        #   Survey.new(allele:, breed:, country:, measure:, value:, reference:,
        #              animals: nil, note: nil) -> survey
        #
        # Builds one immutable survey entry. Carriers.surveys returns these.
        def initialize(allele:, breed:, country:, measure:, value:, reference:,
                       animals: nil, note: nil)
          @allele = allele.to_sym
          @breed = breed.freeze
          @country = country.freeze
          @animals = animals
          @measure = measure.to_sym
          @value = Float(value)
          @reference = reference.freeze
          @note = note&.freeze
          freeze
        end

        # The value as a percentage, rounded the way the sources write it.
        def percent = (@value * 100).round(1)

        # The sentence a window prints for this survey.
        def sentence
          counted = @animals ? "#{@animals} animals" : "a number of animals the report does not state"
          "#{@breed}, #{@country}: #{percent}% " \
            "#{@measure == :carriers ? "carriers" : "allele frequency"} in #{counted} " \
            "(#{@reference})"
        end

        # The entry as a Hash.
        def to_h
          { allele: @allele, breed: @breed, country: @country, animals: @animals,
            measure: @measure, value: @value, percent: percent, reference: @reference,
            note: @note }
        end
      end

      # One allele this class knows surveys for.
      class Allele
        # [Symbol] the registry key.
        attr_reader :name
        # [String] what the allele is called.
        attr_reader :title
        # [String] the species it segregates in.
        attr_reader :species
        # [String] the gene and the change.
        attr_reader :change
        # [String] what homozygotes have.
        attr_reader :phenotype
        # [String] how the allele behaves.
        attr_reader :inheritance

        # :call-seq:
        #   Allele.new(name:, title:, species:, change:, phenotype:, inheritance:) -> allele
        #
        # Builds one immutable allele entry. Carriers.allele looks these up.
        def initialize(name:, title:, species:, change:, phenotype:, inheritance:)
          @name = name.to_sym
          @title = title.freeze
          @species = species.freeze
          @change = change.freeze
          @phenotype = phenotype.freeze
          @inheritance = inheritance.freeze
          freeze
        end

        # The entry as a Hash.
        def to_h
          { name: @name, title: @title, species: @species, change: @change,
            phenotype: @phenotype, inheritance: @inheritance }
        end
      end

      # What a set of genotype counts says.
      class Count
        # [Integer] animals homozygous for the reference allele.
        attr_reader :reference
        # [Integer] heterozygotes, which is what a carrier is.
        attr_reader :heterozygous
        # [Integer] animals homozygous for the variant.
        attr_reader :variant
        # [Array<String>] what the counts do not settle.
        attr_reader :notes

        # :call-seq:
        #   Count.new(reference:, heterozygous:, variant: 0, notes: []) -> count
        #
        # Builds the answer for one set of genotype counts. Carriers.count makes
        # these; the counts are the user's own genotyping results.
        def initialize(reference:, heterozygous:, variant: 0, notes: [])
          @reference = Integer(reference)
          @heterozygous = Integer(heterozygous)
          @variant = Integer(variant)
          @notes = notes.map(&:freeze).freeze
          raise ArgumentError, "no animals were counted" if animals.zero?

          freeze
        end

        # How many animals were genotyped, which every figure below is over.
        def animals = @reference + @heterozygous + @variant

        # The proportion of animals that carry one copy.
        def carrier_frequency = @heterozygous.fdiv(animals)

        # The frequency of the variant allele itself.
        def allele_frequency = ((2 * @variant) + @heterozygous).fdiv(2 * animals)

        # Homozygous variants expected per thousand matings taken at random in
        # this population, under Hardy-Weinberg.
        def affected_per_thousand = ((allele_frequency**2) * 1000).round(2)

        # Heterozygotes Hardy-Weinberg expects in a sample this size.
        def expected_heterozygous
          (2 * allele_frequency * (1 - allele_frequency) * animals).round(1)
        end

        # The headline a window prints.
        def summary
          "#{@heterozygous} carriers in #{animals} animals: carrier frequency " \
            "#{(carrier_frequency * 100).round(1)}%, allele frequency " \
            "#{allele_frequency.round(4)}"
        end

        # The counts and what follows from them, as a Hash.
        def to_h
          { reference: @reference, heterozygous: @heterozygous, variant: @variant,
            animals: animals, carrier_frequency: carrier_frequency,
            allele_frequency: allele_frequency, affected_per_thousand: affected_per_thousand,
            expected_heterozygous: expected_heterozygous, notes: @notes }
        end
      end

      # The alleles of the five livestock projects.
      ALLELES = {
        blad: Allele.new(
          name: :blad, title: "bovine leukocyte adhesion deficiency (BLAD)", species: "Bos taurus",
          change: "ITGB2 (CD18) c.383A>G, aspartate 128 to glycine",
          phenotype: "homozygotes cannot recruit neutrophils and die young of infection",
          inheritance: "autosomal recessive; carriers are clinically normal"
        ),
        cvm: Allele.new(
          name: :cvm, title: "complex vertebral malformation (CVM)", species: "Bos taurus",
          change: "SLC35A3, valine 180 to phenylalanine",
          phenotype: "homozygous calves are aborted or born with fused, misshapen vertebrae",
          inheritance: "autosomal recessive; carriers are clinically normal"
        ),
        prnp_arr: Allele.new(
          name: :prnp_arr, title: "ovine PRNP ARR haplotype", species: "Ovis aries",
          change: "PRNP A136 R154 R171, the resistance-associated haplotype",
          phenotype: "ARR/ARR sheep are the genotype group least susceptible to classical scrapie",
          inheritance: "codominant at the haplotype level; the protective effect needs two copies"
        ),
        prnp_k222: Allele.new(
          name: :prnp_k222, title: "caprine PRNP K222", species: "Capra hircus",
          change: "PRNP Q222K",
          phenotype: "K222 carriers are reported resistant to classical scrapie in goats",
          inheritance: "the goat allele is a different codon from the sheep haplotypes"
        )
      }.freeze

      # The surveys this version carries, each read from the paper it names.
      SURVEYS = [
        Survey.new(allele: :blad, breed: "Holstein", country: "United States", measure: :carriers,
                   value: 0.15, reference: "Shuster et al. 1992, PNAS 89:9225-9229",
                   note: "The figure is for bulls; the same paper gives 6% for cows, and every " \
                         "carrier found traced back to one bull used in the 1950s and 1960s."),
        Survey.new(allele: :blad, breed: "Holstein", country: "United States", measure: :carriers,
                   value: 0.06, reference: "Shuster et al. 1992, PNAS 89:9225-9229",
                   note: "Cows, in the same survey as the 15% for bulls."),
        Survey.new(allele: :cvm, breed: "Holstein", country: "China (south)", animals: 342,
                   measure: :carriers, value: 0.029,
                   reference: "Wang et al. 2011, Genetics and Molecular Research 10:2443-2448",
                   note: "217 cows and 125 bulls: 2.3% of the cows and 4.0% of the bulls."),
        Survey.new(allele: :cvm, breed: "Holstein", country: "Turkey (Thrace)", measure: :carriers,
                   value: 0.032, reference: "Avanus and Altinel 2017, J Vet Sci 18:465-470",
                   note: "The same study gives the mutant allele frequency as 0.016, which is " \
                         "the other way of reporting the same population."),
        Survey.new(allele: :prnp_arr, breed: "mixed sheep breeds", country: "Italy (Sicily)",
                   animals: 10_960, measure: :allele_frequency, value: 0.439,
                   reference: "Migliore et al. 2019, J Vet Diagn Invest 31:629-633",
                   note: "Genotyping run under the European scrapie eradication plan, so the " \
                         "population has been selected towards ARR already."),
        Survey.new(allele: :prnp_arr, breed: "Menz", country: "Ethiopia", measure: :allele_frequency,
                   value: 0.02, reference: "Teferedegn et al. 2020, BMC Vet Res 16:122",
                   note: "The same study found 0.05 in Afar sheep and no ARR/ARR animal at all."),
        Survey.new(allele: :prnp_k222, breed: "mixed goat breeds",
                   country: "Italy (Sicily and Calabria)", animals: 1_822,
                   measure: :allele_frequency, value: 0.123,
                   reference: "Migliore et al. 2019, J Vet Diagn Invest 31:629-633")
      ].freeze

      # What every answer from this class carries.
      STANDING_NOTES = [
        "A frequency belongs to the population it was measured in. These surveys are reported " \
        "one by one and are never averaged into a prevalence.",
        "A carrier frequency and an allele frequency are different numbers; each survey says " \
        "which one it gives.",
        "The Hardy-Weinberg figures assume random mating. In a breed served by a few sires " \
        "that assumption is the first thing to be wrong, so they are a floor to think from, " \
        "not an expectation.",
        "Whether an animal is a carrier is a genotyping result. Nothing here says anything " \
        "about any individual animal."
      ].freeze

      class << self
        # :call-seq:
        #   Carriers.allele(name) -> Allele
        #
        # Looks up one registered allele.
        def allele(name)
          ALLELES.fetch(name.to_s.downcase.to_sym) do
            raise UnknownComponentError,
                  "unknown allele #{name.inspect}; known: #{ALLELES.keys.join(", ")}"
          end
        end

        # Every registered allele.
        def alleles = ALLELES.values

        # :call-seq:
        #   Carriers.surveys(name) -> Array<Survey>
        #
        # The published surveys of one allele, in the order they were added.
        def surveys(name)
          key = allele(name).name
          SURVEYS.select { |survey| survey.allele == key }
        end

        # :call-seq:
        #   Carriers.count(reference:, heterozygous:, variant: 0) -> Count
        #
        # Works out carrier and allele frequencies from genotype counts the user
        # measured. Raises ArgumentError when nothing was counted.
        def count(reference:, heterozygous:, variant: 0)
          Count.new(reference: reference, heterozygous: heterozygous, variant: variant,
                    notes: STANDING_NOTES)
        end
      end
    end
  end
end
