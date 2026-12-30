# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the farm-animal module, added in v3.5.0: +herds+,
    # +variation+, +founder+ and +carriers+.
    #
    # +variation+ is the one the module exists for: a guide designed on a
    # reference assembly is a guide designed on one animal of one breed, and
    # the variants segregating around it decide whether it cuts in the next one.
    module Livestock
      private

      # +herds+: the farm reference genomes and whose genome each one is.
      def command_herds(options)
        breeds = if options[:species]
                   [RbBioLab::Livestock::Breeds.require_farm!(options[:species])]
                 else
                   RbBioLab::Livestock::Breeds.all
                 end
        return @out.puts(JSON.pretty_generate(breeds.map(&:to_h))) if options[:json]

        breeds.each do |breed|
          @out.puts(breed.headline)
          @out.puts("  assembly:  #{breed.assembly} (#{breed.accession})")
          @out.puts("  animal:    one #{breed.breed} #{breed.sex}, from #{breed.provider}")
          @out.puts("  per generation: #{breed.gestation_days} days")
          breed.notes.each { |note| @out.puts("  #{note}") }
        end
        RbBioLab::Livestock::Breeds::STANDING_NOTES.each { |note| @out.puts(note) }
      end

      # +variation+: where the breed's own variants fall in one guide.
      def command_variation(options)
        spacer = options[:spacer] or raise Error, "give --spacer"
        variants = options[:segregating] or
          raise Error, "give --segregating label=position, from your own genotyping"
        report = RbBioLab::Livestock::Haplotype.compare(
          spacer, sequence: sequence_from(options),
                  variants: variants.to_h { |label, position| [label.to_s, Integer(position)] },
                  nuclease: options[:nuclease] || "SpCas9"
        )
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        @out.puts(report.summary)
        report.overlaps.each { |overlap| @out.puts("  #{overlap.sentence}") }
        report.notes.each { |note| @out.puts(note) }
      end

      # +founder+: what the first animal is, and what is still owed.
      def command_founder(options)
        species = options[:species] or raise Error, "give --species"
        plan = RbBioLab::Livestock::Founder.plan(options[:founder_route] || "zygote_injection",
                                                 species: species)
        return @out.puts(JSON.pretty_generate(plan.to_h)) if options[:json]

        @out.puts(plan.summary)
        @out.puts("  reagents go to: #{plan.route.target}")
        @out.puts("  published route: #{plan.route.reference}")
        plan.route.strengths.each { |line| @out.puts("  easier: #{line}") }
        plan.route.limits.each { |line| @out.puts("  harder: #{line}") }
        plan.outstanding.each_with_index { |line, i| @out.puts("  #{i + 1}. #{line}") }
        plan.notes.each { |note| @out.puts(note) }
      end

      # +carriers+: the published surveys of one allele, and the user's counts.
      def command_carriers(options)
        name = options[:disease_allele] or raise Error, "give --disease-allele"
        allele = RbBioLab::Livestock::Carriers.allele(name)
        surveys = RbBioLab::Livestock::Carriers.surveys(allele.name)
        count = carriers_count(options[:genotypes])
        return carriers_json(allele, surveys, count) if options[:json]

        @out.puts("#{allele.title}: #{allele.change}")
        @out.puts("  #{allele.phenotype}")
        @out.puts("  #{allele.inheritance}")
        surveys.each do |survey|
          @out.puts("  #{survey.sentence}")
          @out.puts("    #{survey.note}") if survey.note
        end
        carriers_own(count)
        RbBioLab::Livestock::Carriers::STANDING_NOTES.each { |note| @out.puts(note) }
      end

      # The user's own genotype counts, or nil when none were given.
      def carriers_count(genotypes)
        counts = Array(genotypes).map(&:to_i)
        return nil if counts.empty?
        raise Error, "give --genotypes REFERENCE,CARRIERS,HOMOZYGOUS" if counts.length > 3

        RbBioLab::Livestock::Carriers.count(reference: counts[0], heterozygous: counts[1] || 0,
                                            variant: counts[2] || 0)
      end

      # Prints what the user's own counts say, when they gave any.
      def carriers_own(count)
        return @out.puts("  no genotype counts of your own were given") if count.nil?

        @out.puts("  your own counts: #{count.summary}")
        @out.puts("  Hardy-Weinberg expects #{count.expected_heterozygous} carriers in " \
                  "#{count.animals} animals, #{count.affected_per_thousand} homozygotes " \
                  "per thousand random matings")
      end

      # The JSON form of a carrier report.
      def carriers_json(allele, surveys, count)
        @out.puts(JSON.pretty_generate({ allele: allele.to_h, surveys: surveys.map(&:to_h),
                                         own_counts: count&.to_h,
                                         notes: RbBioLab::Livestock::Carriers::STANDING_NOTES }))
      end
    end
  end
end
