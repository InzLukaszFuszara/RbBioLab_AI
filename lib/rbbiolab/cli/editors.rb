# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"

module RbBioLab
  class CLI
    # The commands that design an editor rather than a cut: base editing,
    # prime editing, CRISPRa and CRISPRi, large insertions, and the repair
    # outcomes a nuclease would leave behind.
    #
    # They live apart from the core commands because each one prints a
    # different shape of answer — a window, a pegRNA, a placement, a protocol,
    # a spectrum — and those printers are most of the code.
    module Editors
      private

      # +editors+: base-editor plans for one substitution.
      def command_editors(options)
        sequence = sequence_from(options)
        position = options[:position] or raise Error, "give --position"
        to = options[:to] or raise Error, "give --to"
        from = options[:from] || sequence.to_s[position]
        plans = Design::BaseEditor.plan(sequence, position: position, from: from, to: to,
                                                  editors: options[:editor], top: options[:top] || 10)
        raise Error, "no base editor makes #{from}>#{to}; try prime editing (rbbiolab pegrna)" if
          plans.empty?

        options[:json] ? @out.puts(JSON.pretty_generate(plans.map(&:to_h))) : print_base_edits(plans)
      end

      # The human-readable base-editor table.
      def print_base_edits(plans)
        @out.printf("%-20s %-26s %-6s %-4s %-10s %s\n",
                    "EDITOR", "SPACER", "STRAND", "POS", "BYSTANDER", "SCORE")
        plans.each do |plan|
          @out.printf("%-20s %-26s %-6s %-4d %-10d %.3f\n", plan.editor.name, plan.guide.spacer,
                      plan.guide.strand, plan.window_position, plan.bystanders.length, plan.score)
        end
        @out.puts
        plans.first.notes.each { |note| @out.puts("  #{note}") }
      end

      # +pegrna+: prime-editing designs for a substitution, insertion or deletion.
      def command_pegrna(options)
        sequence = sequence_from(options)
        position = options[:position] or raise Error, "give --position"
        plans = Design::PrimeEditor.design(sequence, edit: edit_from(options, position),
                                                     top: options[:top] || 5)
        raise Error, "no pegRNA can reach that position in this sequence" if plans.empty?

        options[:json] ? @out.puts(JSON.pretty_generate(plans.map(&:to_h))) : print_pegrnas(plans)
      end

      # The edit a +pegrna+ run is to write.
      def edit_from(options, position)
        return Design::PrimeEditor.deletion(position: position, length: options[:delete]) if
          options[:delete]

        to = options[:to] or raise Error, "give --to or --delete"
        return Design::PrimeEditor.insertion(position: position, sequence: to) if to.length > 1

        Design::PrimeEditor.substitution(position: position, to: to, from: options[:from])
      end

      # The human-readable pegRNA table.
      def print_pegrnas(plans)
        @out.printf("%-26s %-6s %-6s %-18s %-26s %s\n",
                    "SPACER", "STRAND", "NICK", "PBS", "RT TEMPLATE", "SCORE")
        plans.each do |plan|
          @out.printf("%-26s %-6s %-6d %-18s %-26s %.3f\n", plan.guide.spacer, plan.guide.strand,
                      plan.nick_to_edit, plan.pbs, plan.rt_template, plan.score)
        end
        best = plans.first
        @out.puts
        @out.puts("  3' extension: #{best.extension}")
        nick = best.pe3 ? "#{best.pe3.kind} at #{best.pe3.distance} nt" : "none found"
        @out.puts("  nicking guide: #{nick}")
        best.warnings.each { |warning| @out.puts("  WARNING #{warning}") }
      end

      # +modulate+: CRISPRa, CRISPRi or epigenome guides against a TSS.
      def command_modulate(options)
        sequence = sequence_from(options)
        tss = options[:tss] or raise Error, "give --tss"
        plans = Design::Modulator.plan(sequence, tss: tss, effector: options[:effector] || :KRAB,
                                                 orientation: (options[:orientation] || :plus).to_sym,
                                                 top: options[:top] || 10)
        raise Error, "no guide lands in that effector's window" if plans.empty?

        if options[:json]
          @out.puts JSON.pretty_generate(plans.map(&:to_h))
        else
          @out.printf("%-26s %-6s %-9s %-9s %s\n", "SPACER", "STRAND", "TSS DIST", "OPTIMUM", "SCORE")
          plans.each do |plan|
            @out.printf("%-26s %-6s %-9d %-9s %.3f\n", plan.guide.spacer, plan.guide.strand,
                        plan.distance_to_tss, plan.in_optimum? ? "yes" : "no", plan.score)
          end
          @out.puts
          plans.first.notes.each { |note| @out.puts("  #{note}") }
        end
      end

      # +insert+: a large insertion through a serine integrase.
      def command_insert(options)
        sequence = sequence_from(options)
        position = options[:position] or raise Error, "give --position"
        plan = Design::Integrase.plan(sequence, position: position,
                                                cargo_length: options[:cargo] || 1_000,
                                                system: options[:system] || :Bxb1)
        if options[:json]
          @out.puts JSON.pretty_generate(plan.to_h)
        else
          @out.puts("system: #{plan.system.name} (attB #{plan.system.att_b_length} bp)")
          plan.steps.each { |step| @out.puts("  #{step.order}. #{step.description}") }
          plan.pseudo_sites.each do |site|
            @out.puts("  PSEUDO-SITE at #{site.position} (#{site.strand}, " \
                      "#{(site.identity * 100).round}% identity)")
          end
          plan.warnings.each { |warning| @out.puts("  WARNING #{warning}") }
        end
      end

      # +outcomes+: predicted repair products at a cut site.
      def command_outcomes(options)
        sequence = sequence_from(options)
        cut = options[:cut_site] or raise Error, "give --cut-site"
        prediction = Design::RepairOutcome.predict(sequence, cut_site: cut, top: options[:top] || 10)

        if options[:json]
          @out.puts JSON.pretty_generate(prediction.to_h)
        else
          @out.puts("cut site:   #{prediction.cut_site}")
          @out.puts("frameshift: #{(prediction.frameshift_probability * 100).round(1)}%")
          @out.puts("precision:  #{(prediction.precision * 100).round(1)}%")
          @out.puts
          prediction.outcomes.each do |outcome|
            @out.printf("%-34s %6.2f%%  %s\n", outcome.label, outcome.frequency * 100,
                        outcome.frameshift? ? "frameshift" : "in frame")
          end
          @out.puts
          prediction.notes.each { |note| @out.puts("  #{note}") }
        end
      end
    end
  end
end
