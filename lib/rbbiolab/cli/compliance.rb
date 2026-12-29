# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the complete safety gate: +gmo+, +consent+, +privacy+,
    # +committee+, +programme+ and +packet+.
    module Compliance
      private

      # +gmo+: whether the work makes a modified organism, and what follows.
      def command_gmo(options)
        obligation = RbBioLab::Safety::Gmo.classify(
          delivery: options[:delivery] || :rnp, host: options[:host],
          release: options[:release] ? true : false
        )
        @out.puts("REGIME      #{obligation.regime}")
        @out.puts("CONTAINMENT #{obligation.containment}") if obligation.containment
        @out.puts("AUTHORITY   #{obligation.authority}") if obligation.authority
        obligation.instruments.each { |item| @out.puts("INSTRUMENT  #{item}") }
        obligation.steps.each { |step| @out.puts("STEP        #{step}") }
        obligation.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +consent+: what a consent record carries and what is missing from it.
      def command_consent(options)
        record = read_json(options[:consent] || raise(Error, "give --consent PATH"))
        review = RbBioLab::Safety::Consent.review(record, protocol: options[:intent])
        @out.puts("COMPLETE    #{review.complete?}")
        @out.puts("AGE         #{review.age_years} years") if review.age_years
        review.missing.each { |item| @out.puts("MISSING     #{item[:element]} — #{item[:why]}") }
        review.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        review.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +privacy+: where the project's genetic data sits, and on what ground.
      def command_privacy(options)
        project = project_from(options)
        check = RbBioLab::Safety::DataProtection.check(project, consent: consent_from(options))
        @out.puts("SPECIAL     #{check.special_category?}")
        @out.puts("GROUND      #{check.ground}")
        check.obligations.each { |item| @out.puts("OBLIGATION  #{item}") }
        check.findings.each { |item| @out.puts("FINDING     #{item}") }
        check.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +committee+: which committee decides, and what it is owed.
      def command_committee(options)
        study = options[:study] || RbBioLab::Safety::Ethics.study_for(design_from(options))
        submission = RbBioLab::Safety::Ethics.review(study, provided: options[:documents] || [])
        @out.puts("STUDY       #{submission.study}")
        @out.puts("COMMITTEE   #{submission.committee}")
        @out.puts("BASIS       #{submission.basis}")
        submission.documents.each { |doc| @out.puts("DOCUMENT    #{doc[:name]} — #{doc[:purpose]}") }
        submission.missing.each { |doc| @out.puts("MISSING     #{doc[:name]}") }
        submission.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +programme+: what a development programme has to produce.
      def command_programme(options)
        plan = RbBioLab::Safety::Programme.plan(options[:jurisdiction] || :eu)
        @out.puts("ROUTE       #{plan.label}")
        @out.puts("ENTRY       #{plan.entry}")
        plan.expedited.each { |item| @out.puts("EXPEDITED   #{item}") }
        plan.stages.each do |stage|
          @out.puts(format("STAGE     %d %s", stage.order, stage.label))
          stage.outputs.each { |output| @out.puts("  OUTPUT    #{output}") }
          @out.puts("  STANDARD  #{stage.standard}")
        end
        plan.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # +packet+: assemble the committee submission packet.
      def command_packet(options)
        project = project_from(options)
        document = RbBioLab::Safety::Packet.assemble(
          project, design: packet_design(project, options), consent: consent_from(options),
                   study: options[:study]&.to_sym, provided: options[:documents] || [],
                   jurisdiction: options[:jurisdiction] || :pl
        )
        paths = RbBioLab::Safety::Packet.write(document, options[:output] || "submission")
        @out.puts("STUDY       #{document.study}")
        @out.puts("COMMITTEE   #{document.committee}")
        paths.each { |path| @out.puts("WROTE       #{path}") }
        document.missing.each { |doc| @out.puts("MISSING     #{doc[:name]} — #{doc[:purpose]}") }
        @out.puts("NOTE        A missing document is not filled in by RbBioLab AI; the " \
                  "investigator writes it.")
      end

      # The design the packet is assembled for. A project that holds patient
      # data is research on human material whether or not the flag was given,
      # so the design says so and the committee is chosen accordingly.
      def packet_design(project, options)
        design = design_from(options)
        return design unless RbBioLab::Safety::DataProtection.check(project).special_category?

        design.merge(patient_variants: true)
      end

      # The consent record named by --consent, or nil.
      def consent_from(options) = options[:consent] && read_json(options[:consent])

      # A JSON file as a symbol-keyed hash.
      def read_json(path) = JSON.parse(File.read(path), symbolize_names: true)
    end
  end
end
