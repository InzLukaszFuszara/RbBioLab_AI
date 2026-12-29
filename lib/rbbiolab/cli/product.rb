# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the product-characterisation module, added in v2.11.0:
    # +attributes+, +impurities+, +stability+, +biomarkers+ and +durability+.
    #
    # None of them sets a limit, and none says a value is acceptable. They
    # report the measurement, what it was compared against, and what it does not
    # establish.
    module Product
      private

      # +attributes+: the quality attributes of a product, with the user's own
      # measurements beside them and nothing judged.
      def command_attributes(options)
        answer = RbBioLab::Product::Attributes.panel(options[:product] || "rnp",
                                                     measured: options[:attributes] || {})
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        answer[:attributes].each do |attribute|
          @out.puts("#{attribute[:label]}#{"  measured: #{attribute[:measured]}" if
                                           attribute[:measured]}")
          @out.puts("  measured by:   #{attribute[:measured_by]}")
          @out.puts("  tells you:     #{attribute[:tells]}")
          @out.puts("  does not tell: #{attribute[:does_not_tell]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +impurities+: what else is in the vial, with each assay's blind spot.
      def command_impurities(options)
        answer = RbBioLab::Product::Impurities.report(
          measured: options[:impurities] || {}, enzymes: Array(options[:enzymes])
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        answer[:measured].each do |entry|
          @out.puts("#{entry[:label]}: #{entry[:stated_as]}")
          @out.puts("  blind spot: #{entry[:blind_spot]}")
        end
        @out.puts("not measured: #{answer[:not_measured].join(", ")}") unless
          answer[:not_measured].empty?
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +stability+: where the protein is liable to change, or what a study has
      # to record.
      def command_stability(options)
        return command_stability_study(options) if options[:conditions]

        path = options[:residues] or
          raise Error, "give --residues, the protein's sequence from your own file"
        answer = RbBioLab::Product::Stability.scan(read_residues(path),
                                                   kinds: Array(options[:liabilities]))
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("#{answer[:sites].length} liable site(s) in #{answer[:residues]} residues")
        answer[:by_kind].each { |kind, count| @out.puts("  #{kind}: #{count}") }
        answer[:sites].first(40).each do |site|
          @out.puts("  #{site[:residues]} at #{site[:position]}  #{site[:label]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # What a stability study has to record.
      def command_stability_study(options)
        answer = RbBioLab::Product::Stability.study(conditions: Array(options[:conditions]))
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("conditions: #{answer[:conditions].join(", ")}")
        answer[:records].each { |line| @out.puts("  record: #{line}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +biomarkers+: what the patient's blood is asked, and what each answer
      # is worth.
      def command_biomarkers(options)
        markers = RbBioLab::Product::Biomarkers
        return command_one_biomarker(options, markers) if options[:biomarker]

        answer = markers.plan(panels: if Array(options[:panels]).empty?
                                        markers.panels
                                      else
                                        Array(options[:panels])
                                      end,
                              route: options[:delivery])
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        answer[:markers].each { |marker| print_marker(marker) }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # One biomarker, in full.
      def command_one_biomarker(options, markers)
        marker = markers[options[:biomarker]]
        return @out.puts(JSON.pretty_generate(marker.to_h)) if options[:json]

        print_marker(marker.to_h)
        @out.puts(markers::NOT_A_CLINICAL_DECISION)
      end

      # One biomarker, as the command line prints it.
      def print_marker(marker)
        @out.puts("#{marker[:label]}  (#{marker[:panel]}, evidence #{marker[:level]})")
        @out.puts("  sample:   #{marker[:measured_in]}, #{marker[:window]}")
        @out.puts("  handling: #{marker[:handling]}")
        @out.puts("  says:     #{marker[:what_it_says]}")
        @out.puts("  does not: #{marker[:what_it_does_not]}")
      end

      # +durability+: whether an epigenetic effect holds, which is its own
      # question.
      def command_durability(options)
        mark = options[:mark] or
          raise Error, "give --mark, the epigenetic mark whose durability is in question"
        answer = RbBioLab::Product::Durability.assess(
          mark: mark, dividing: options[:dividing] ? true : false,
          interval_days: options[:interval], per_cell: options[:per_cell] ? true : false
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("#{answer[:mark]}: #{answer[:answer].to_s.tr("_", " ")}")
        answer[:questions].each { |key, question| @out.puts("  #{key}: #{question}") }
        answer[:notes].each { |line| @out.puts(line) }
      end
    end
  end
end
