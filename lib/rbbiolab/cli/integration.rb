# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the integration module, added in v2.12.0: +chain+,
    # +disagree+, +allelic+, +verify+ and +threshold+.
    #
    # +disagree+ is the one the chain exists for: it writes the sentence that
    # two levels read separately never produce.
    module Integration
      private

      # +chain+: the levels with the user's own measurements on them.
      def command_chain(options)
        answer = RbBioLab::Integration::Chain.build(options[:measurements] || {},
                                                    cell_type: options[:cell_type].to_s)
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        answer[:levels].each do |level|
          @out.puts("#{level[:label]}: #{level[:direction]}")
          @out.puts("  measured by: #{level[:measured_by]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +disagree+: where the levels disagree, and what each points at.
      def command_disagree(options)
        answer = RbBioLab::Integration::Disagreement.find(options[:measurements] || {},
                                                          cell_type: options[:cell_type].to_s)
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        answer[:findings].each do |finding|
          @out.puts("#{finding[:statement]}  (#{finding[:severity]})")
          @out.puts("  points at:   #{finding[:points_at]}")
          @out.puts("  settled by:  #{finding[:settled_by]}")
        end
        @out.puts("the levels measured here agree") if answer[:agreeing]
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +allelic+: the two alleles read separately.
      def command_allelic(options)
        edited = options[:edited_allele] or
          raise Error, "give --edited-allele, the edited allele's reading"
        other = options[:other_allele] or
          raise Error, "give --other-allele, the other allele's reading"
        answer = RbBioLab::Integration::Allelic.assess(
          edited: edited, other: other, kind: options[:allelic_kind] || "expression",
          phased: options[:phased] ? true : false
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts(answer[:reading])
        answer[:requirements].each { |line| @out.puts("  needs: #{line}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +verify+: durability measured in parallel, planned or read back.
      def command_verify(options)
        return command_verify_series(options) if options[:series]

        answer = RbBioLab::Integration::Verification.plan(
          levels: if Array(options[:levels]).empty?
                    %w[methylation transcript protein]
                  else
                    Array(options[:levels])
                  end,
          time_points: if Array(options[:time_points]).empty?
                         [0, 14, 28]
                       else
                         Array(options[:time_points])
                       end
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts("#{answer[:parallel]} level(s) at days #{answer[:time_points].join(", ")}")
        answer[:levels].each { |level| @out.puts("  #{level[:label]}: #{level[:measured_by]}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # What a finished series says.
      def command_verify_series(options)
        series = options[:series].transform_values { |value| value.to_s.split("|") }
        answer = RbBioLab::Integration::Verification.read(series)
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        answer[:holding].each do |level, holding|
          @out.puts("#{level}: #{holding_text(holding)}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # What one level's series did, in words.
      def holding_text(holding)
        return "one time point, so no trend" if holding.nil?

        holding ? "held" : "moved"
      end

      # +threshold+: how much protein the phenotype needed, in the system
      # measured and never in a person.
      def command_threshold(options)
        response = options[:response] or
          raise Error, "give --response, the protein=readout pairs you measured"
        answer = RbBioLab::Integration::Threshold.fit(
          response, system: options[:model_system].to_s,
                    readout: options[:readout] || "readout"
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        @out.puts(answer[:threshold] ? "threshold near #{answer[:threshold]}, between " \
          "#{answer[:bracketed_by].join(" and ")}" : "no threshold found across these points")
        answer[:notes].each { |line| @out.puts(line) }
      end
    end
  end
end
