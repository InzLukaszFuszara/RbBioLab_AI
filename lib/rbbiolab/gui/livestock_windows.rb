# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Livestock group, added in v3.5.0: the farm reference
    # genomes and whose genome each one is, one guide against the variants that
    # segregate around it, what an edited founder is, and how common a disease
    # allele is in a breed.
    #
    # What these windows hold to:
    #
    # * **The reference is one animal.** The breeds window names the breed and
    #   the sex of the animal behind every assembly, and says where the
    #   reference already carries the allele a project means to install.
    # * **A variant in the PAM is a guide that does not cut.** The haplotype
    #   window separates that from a variant in the seed and from one that
    #   merely changes the codon.
    # * **A founder is not a line.** The founder window prints what is still
    #   owed — more than one tissue, the whole region sequenced, transmission,
    #   segregation — and gives no efficiency and no timetable.
    # * **A frequency belongs to its population.** The carriers window lists the
    #   surveys one by one with their breed, country and number of animals, and
    #   never averages them.
    # * **No field in these windows reaches a person.** These are farm species;
    #   any other species is refused by name and the germline refusal elsewhere
    #   is untouched.
    module LivestockWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        herds: { keys: [], required: [] },
        variation: { keys: %i[spacer segregating nuclease], required: %i[spacer segregating] },
        founder: { keys: %i[founder_route species], required: %i[species] },
        carriers: { keys: %i[disease_allele genotypes], required: %i[disease_allele] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { variation: { nuclease: "SpCas9" },
                   founder: { founder_route: "zygote_injection" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { herds: "Farm reference genomes",
          variation: "One guide against the breed's variants",
          founder: "What the first animal is",
          carriers: "How common the allele is" }.fetch(id.to_sym, id.to_s.capitalize)
      end

      # None of this work is long: a registry lookup, or one scan of a locus.
      def long?(_id, _document) = false

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The sequence these commands work on, or the sentence that says how to
      # open one.
      def sequence(document)
        document.sequence ||
          raise(Error, "open the locus first: Home ▸ Open FASTA, or Open GenBank")
      end

      # +herds+: the farm reference genomes, with the breed each one is. The
      # window lists all five, as the crop-genome window lists all five crops;
      # +--species+ narrows the list on the command line, where a run is a line
      # of text rather than a table on screen.
      def run_herds(_document, _values)
        breeds = Livestock::Breeds.all
        rows = breeds.map do |breed|
          [breed.animal, breed.assembly, breed.breed, breed.sex, breed.chromosomes.to_s,
           breed.gestation_days.to_s]
        end
        notes = breeds.flat_map { |breed| breed.notes.map { |note| "#{breed.animal}: #{note}" } }
        Result.table("#{rows.length} farm reference genome#{"s" unless rows.length == 1}",
                     %w[ANIMAL ASSEMBLY BREED SEX CHROMOSOMES DAYS], rows,
                     notes: notes + Livestock::Breeds::STANDING_NOTES)
      end

      # +variation+: where the breed's own variants fall in this guide.
      def run_variation(document, values)
        locus = sequence(document)
        report = Livestock::Haplotype.compare(values[:spacer], sequence: locus,
                                                               variants: positions(values[:segregating]),
                                                               nuclease: values[:nuclease] || "SpCas9")
        rows = report.overlaps.map do |overlap|
          [overlap.label, overlap.position.to_s, overlap.verdict.to_s,
           overlap.offset&.to_s || "—", overlap.base || "—"]
        end
        Result.table(variation_title(report), %w[VARIANT POSITION VERDICT OFFSET BASE], rows,
                     notes: report.overlaps.map(&:sentence) + report.notes)
      end

      # The title says whether this guide survives the breed's variation.
      def variation_title(report)
        return "#{report.summary} — the guide is not in this sequence" unless report.found?

        case report.worst
        when :breaks_pam then "#{report.summary} — a variant breaks the PAM"
        when :in_seed then "#{report.summary} — a variant sits in the seed"
        when :in_tail then "#{report.summary} — a variant sits in the PAM-distal tail"
        else "#{report.summary} — no variant given falls in this guide"
        end
      end

      # The variants the form names, as label=position pairs.
      def positions(segregating)
        entries = segregating.is_a?(Hash) ? segregating : {}
        raise Error, "name the variants as label=position, from your own genotyping" if entries.empty?

        entries.to_h do |label, position|
          value = Integer(position.to_s, exception: false)
          raise Error, "#{label}: #{position.inspect} is not a position in the open sequence" if
            value.nil?

          [label.to_s, value]
        end
      end

      # +founder+: what the first animal is, and what is still owed.
      def run_founder(_document, values)
        plan = Livestock::Founder.plan(values[:founder_route] || "zygote_injection",
                                       species: values[:species])
        Result.report(plan.summary,
                      ["Reagents go to: #{plan.route.target}",
                       "Published route: #{plan.route.reference}",
                       "", "What this route makes easy:", *plan.route.strengths,
                       "", "What it makes hard:", *plan.route.limits,
                       "", "Still owed before this is a line:",
                       *plan.outstanding.each_with_index.map { |line, i| "#{i + 1}. #{line}" }],
                      notes: plan.notes)
      end

      # +carriers+: the published surveys, and the user's own counts beside them.
      def run_carriers(_document, values)
        allele = Livestock::Carriers.allele(values[:disease_allele])
        surveys = Livestock::Carriers.surveys(allele.name)
        rows = surveys.map do |survey|
          [survey.breed, survey.country, survey.animals&.to_s || "not stated",
           survey.measure == :carriers ? "carriers" : "allele", "#{survey.percent}%",
           survey.reference.split(",").first]
        end
        Result.table("#{allele.title}: #{surveys.length} published survey#{"s" unless surveys.length == 1}",
                     %w[BREED WHERE ANIMALS MEASURE VALUE SOURCE], rows,
                     notes: ["#{allele.change}; #{allele.phenotype}", allele.inheritance] +
                            surveys.filter_map(&:note) + own_counts(values[:genotypes]) +
                            Livestock::Carriers::STANDING_NOTES)
      end

      # What the user's own genotype counts say, or the line that says none
      # were given. A count is never invented: without it the window reports
      # the published surveys alone.
      def own_counts(genotypes)
        counts = Array(genotypes).map(&:to_i)
        return ["No genotype counts of your own were given, so nothing here is about your herd."] if
          counts.empty?

        raise Error, "give the counts as REFERENCE,CARRIERS,HOMOZYGOUS" if counts.length > 3

        count = Livestock::Carriers.count(reference: counts[0], heterozygous: counts[1] || 0,
                                          variant: counts[2] || 0)
        ["Your own counts: #{count.summary}",
         "Hardy-Weinberg would expect #{count.expected_heterozygous} carriers in " \
         "#{count.animals} animals and #{count.affected_per_thousand} homozygotes per " \
         "thousand matings taken at random."]
      end
    end
  end
end
