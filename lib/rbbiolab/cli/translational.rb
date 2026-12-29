# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the translational path: +milestones+, +gate+, +models+,
    # +studies+, +estimate+ and +dossier+.
    module Translational
      private

      # +milestones+: the path from a target to a trial.
      def command_milestones(options)
        steps = options[:milestone] ? [translate_step(options)] : Translate::Milestone.path
        steps.each do |step|
          @out.puts(format("MILESTONE %d %s", step.order, step.label))
          step.needs.each { |need| @out.puts("  NEEDS     #{need}") }
          step.exit_criteria.each { |item| @out.puts("  EXIT      #{item}") }
          step.evidence.each { |item| @out.puts("  EVIDENCE  #{item[:key]} — #{item[:what]}") }
          @out.puts("  NOTE      #{step.note}")
        end
      end

      # +gate+: judge a milestone on the evidence that is recorded.
      def command_gate(options)
        name = options[:milestone] || raise(Error, "give --milestone NAME")
        evidence = options[:evidence_file] ? read_json(options[:evidence_file]) : {}
        verdict = Translate::Decision.judge(name, evidence: evidence)
        @out.puts("MILESTONE   #{verdict.milestone}")
        @out.puts("OUTCOME     #{verdict.outcome}")
        @out.puts("MEANING     #{verdict.meaning}")
        verdict.findings.each do |item|
          @out.puts("  #{item.state.to_s.upcase.ljust(9)} #{item.key} — #{item.reason}")
        end
        @out.puts("NOTE        #{verdict.note}")
      end

      # +models+: the animal models, and what each one cannot answer.
      def command_models(options)
        models = translate_models(options)
        models.each do |model|
          @out.puts("MODEL       #{model.label} (#{model.species})")
          @out.puts("  MODELS    #{model.models_what}")
          model.answers.each { |item| @out.puts("  ANSWERS   #{item}") }
          model.cannot_answer.each { |item| @out.puts("  CANNOT    #{item}") }
          @out.puts("  SOURCE    #{model.reference}")
        end
        return unless options[:models]

        Translate::AnimalModel.gaps(options[:models]).each do |gap|
          @out.puts("GAP         #{gap} — no model in this set answers it")
        end
      end

      # +studies+: the safety studies this product needs.
      def command_studies(options)
        plan = Translate::Toxicology.plan(
          delivery: options[:delivery] || :rnp, cells: options[:cells],
          expanded: options[:expanded] ? true : false, systemic: !options[:local]
        )
        plan.studies.each do |study|
          @out.puts("STUDY       #{study.label}")
          @out.puts("  QUESTION  #{study.question}")
          @out.puts("  STANDARD  #{study.standard}")
          @out.puts("  WHEN      #{study.when_needed}")
          @out.puts("  NOTE      #{study.note}")
        end
        plan.warnings.each { |item| @out.puts("WARNING     #{item}") }
        plan.notes.each { |item| @out.puts("NOTE        #{item}") }
      end

      # +estimate+: how long the programme takes, and what it costs if quoted.
      def command_estimate(options)
        span = Translate::Estimate.duration(options[:milestone] && [options[:milestone]],
                                            parallel: !options[:serial])
        @out.puts("MONTHS      #{span.months.first} to #{span.months.last}")
        @out.puts("SERIAL      #{span.serial_months.first} to #{span.serial_months.last}")
        span.clocks.each do |name, clock|
          @out.puts("CLOCK       #{name}: #{clock[:days]} days — #{clock[:basis]}")
        end
        span.basis.each { |item| @out.puts("BASIS       #{item}") }
        print_costing(options)
      end

      # +dossier+: the submission dossier this project can support.
      def command_dossier(options)
        project = project_from(options)
        document = Translate::Dossier.assemble(
          project, design: packet_design(project, options),
                   jurisdiction: options[:jurisdiction] || :pl, delivery: options[:delivery],
                   cells: options[:cells], held: options[:held] || []
        )
        paths = Translate::Dossier.write(document, options[:output] || "dossier")
        document.modules.each do |mod|
          @out.puts(format("MODULE    %d %s — %d outstanding", mod.number, mod.title,
                           mod.outstanding.length))
        end
        paths.each { |path| @out.puts("WROTE       #{path}") }
        @out.puts("NOTE        #{document.statement}")
      end

      # The costing, where quotes were given, and the refusal to invent one
      # where they were not.
      def print_costing(options)
        return unless options[:quotes]

        quotes = read_json(options[:quotes])
        costing = Translate::Estimate.cost(quotes: quotes)
        costing.priced.each do |name, value|
          @out.puts("QUOTED      #{name}: #{value} #{costing.currency}")
        end
        @out.puts("TOTAL       #{costing.total} #{costing.currency}") if costing.total
        @out.puts("NOTE        #{costing.note}")
      end

      # One milestone named by --milestone.
      def translate_step(options) = Translate::Milestone.find(options[:milestone])

      # The models named by --models, or those that answer --question, or all.
      def translate_models(options)
        return options[:models].map { |name| Translate::AnimalModel.find(name) } if options[:models]
        return Translate::AnimalModel.for(options[:question]) if options[:question]

        Translate::AnimalModel::MODELS.keys.map { |name| Translate::AnimalModel.find(name) }
      end
    end
  end
end
