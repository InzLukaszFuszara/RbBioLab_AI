# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"

module RbBioLab
  class CLI
    # The commands of the safety, ethics and law layer: +safety+ and +legal+.
    #
    # They live apart from the rest because the gate is not one feature area
    # among others: every other command runs behind it.
    module Regulatory
      private

      # +safety+: run the gate on a design and print its verdict.
      def command_safety(options)
        verdict = Safety::Gate.evaluate(design_from(options))

        if options[:json]
          @out.puts JSON.pretty_generate(verdict.to_h)
        else
          print_verdict(verdict)
        end
        raise SafetyRefusal, verdict.refusals unless verdict.allowed?
      end

      # The verdict as lines.
      def print_verdict(verdict)
        @out.puts("status: #{verdict.status}")
        verdict.refusals.each { |reason| @out.puts("  REFUSED  #{reason}") }
        verdict.flags.each { |flag| @out.puts("  FLAGGED  #{flag}") }
        verdict.notes.each { |note| @out.puts("  NOTE     #{note}") }
        @out.puts("  containment: #{verdict.biosafety[:containment]}")
      end

      # The design a safety or regulatory command evaluates.
      def design_from(options)
        { gene: options[:gene], context: options[:context] || options[:tissue],
          cell_type: options[:cell_type], delivery: options[:delivery],
          intent: options[:intent] }.compact
      end
    end
  end
end
