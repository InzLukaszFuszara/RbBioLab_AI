# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "fileutils"
require_relative "../errors"
require_relative "../version"
require_relative "gate"
require_relative "gmo"
require_relative "consent"
require_relative "data_protection"
require_relative "ethics"
require_relative "jurisdiction"

module RbBioLab
  module Safety
    # The submission packet: everything a committee is given, assembled from
    # what the project already holds.
    #
    #   packet = RbBioLab::Safety::Packet.assemble(project, design: design,
    #                                              consent: record, study: :human_material)
    #   packet.complete?       # => false while a required document is missing
    #   RbBioLab::Safety::Packet.write(packet, "submission/")
    #
    # The packet is written as Markdown, one file per section, because a
    # committee reads documents and because a file a person can open is a file
    # a person can check. What RbBioLab AI can fill in, it fills in: the gate's
    # verdict, the biosafety classification, the GMO regime, the state of the
    # consent record, where the genetic data sits, and the regulatory path.
    # What only the investigator can write — the protocol, the brochure, the
    # insurance — is listed as missing and stays missing.
    module Packet
      # One section of the packet.
      Section = Struct.new(:name, :title, :lines, :source, keyword_init: true)

      # The assembled packet.
      Document = Struct.new(:title, :study, :committee, :sections, :missing, :statement,
                            :created_at, keyword_init: true) do
        # True when no required document is outstanding.
        def complete? = missing.empty?

        # The names of the sections RbBioLab AI filled in.
        def filled = sections.map(&:name)
      end

      module_function

      # :call-seq:
      #   Packet.assemble(project, design:, consent: nil, study: nil, provided: [],
      #                   jurisdiction: :pl) -> document
      #
      # Everything the project can answer, and what it cannot. Raises
      # SafetyRefusal when the design is refused: a refused design does not get
      # a submission packet, because there is nothing to submit.
      def assemble(project, design:, consent: nil, study: nil, provided: [], jurisdiction: :pl)
        verdict = Gate.enforce!(design)
        study = (study || Ethics.study_for(design)).to_sym
        submission = Ethics.review(study, provided: provided)
        Document.new(
          title: "Submission packet — #{project.name}", study: study,
          committee: submission.committee,
          sections: sections_for(project, design: design, verdict: verdict, consent: consent,
                                          submission: submission, jurisdiction: jurisdiction),
          missing: submission.missing, statement: RESEARCH_USE_ONLY,
          created_at: Time.now.utc.iso8601
        ).freeze
      end

      # :call-seq:
      #   Packet.write(document, directory) -> array
      #
      # Writes the packet, one Markdown file per section plus an index, and
      # returns the paths.
      def write(document, directory)
        FileUtils.mkdir_p(directory)
        paths = document.sections.map do |section|
          path = File.join(directory, "#{section.name}.md")
          File.write(path, section_text(section))
          path
        end
        index = File.join(directory, "README.md")
        File.write(index, index_text(document))
        [index, *paths]
      end

      # The sections RbBioLab AI can fill in.
      def sections_for(project, parts)
        design = parts[:design]
        [gate_section(parts[:verdict]), biosafety_section(parts[:verdict], design),
         gmo_section(design), consent_section(parts[:consent]),
         data_section(project, parts[:consent]), committee_section(parts[:submission]),
         path_section(design, parts[:jurisdiction])]
      end

      # The gate's own verdict.
      def gate_section(verdict)
        Section.new(name: "01-safety-gate", title: "Safety gate", source: "Safety::Gate",
                    lines: ["Status: #{verdict.status}.",
                            *verdict.flags.map { |flag| "Flagged: #{flag}" },
                            *verdict.notes.map { |note| "Note: #{note}" }])
      end

      # Containment and what follows from it.
      def biosafety_section(verdict, design)
        biosafety = verdict.biosafety
        Section.new(name: "02-biosafety", title: "Biosafety", source: "Safety::Biosafety",
                    lines: ["Containment: #{biosafety[:containment]}.",
                            "Delivery: #{design[:delivery] || "not stated"}.",
                            *biosafety[:obligations].map { |item| "Obligation: #{item}" }])
      end

      # The GMO regime, if any.
      def gmo_section(design)
        obligation = Gmo.classify(delivery: design[:delivery] || :rnp, host: design[:host])
        lines = ["Regime: #{obligation.regime}.",
                 *(obligation.containment ? ["Category: #{obligation.containment}."] : []),
                 *obligation.steps.map { |step| "Step: #{step}" },
                 *obligation.notes.map { |note| "Note: #{note}" }]
        Section.new(name: "03-gmo", title: "Genetically modified organisms",
                    source: "Safety::Gmo", lines: lines)
      end

      # What the consent record carries.
      def consent_section(consent)
        return no_consent_section if consent.nil?

        review = Consent.review(consent)
        missing = review.missing.map { |item| "Missing: #{item[:element]} — #{item[:why]}" }
        Section.new(name: "04-consent", title: "Consent", source: "Safety::Consent",
                    lines: ["Complete: #{review.complete?}.", *missing,
                            *review.warnings.map { |warning| "Warning: #{warning}" },
                            *review.notes])
      end

      # The consent section when no record was given.
      def no_consent_section
        Section.new(name: "04-consent", title: "Consent", source: "Safety::Consent",
                    lines: ["No consent record was given to RbBioLab AI."])
      end

      # Where the genetic data sits.
      def data_section(project, consent)
        check = DataProtection.check(project, consent: consent)
        Section.new(name: "05-data-protection", title: "Genetic data under the GDPR",
                    source: "Safety::DataProtection",
                    lines: ["Special category: #{check.special_category?}.",
                            "Ground: #{check.ground}.",
                            *check.obligations.map { |item| "Obligation: #{item}" },
                            *check.findings.map { |item| "Finding: #{item}" },
                            *check.notes])
      end

      # The committee and what it is owed.
      def committee_section(submission)
        Section.new(name: "06-committee", title: "Committee", source: "Safety::Ethics",
                    lines: ["Committee: #{submission.committee}.",
                            "Basis: #{submission.basis}.",
                            *submission.documents.map { |doc| document_line(doc) },
                            *submission.missing.map { |doc| "MISSING: #{doc[:name]}" },
                            *submission.notes])
      end

      # One document line of the committee section.
      def document_line(doc) = "Document: #{doc[:name]} — #{doc[:purpose]}"

      # The regulatory path.
      def path_section(design, jurisdiction)
        path = Jurisdiction.path(jurisdiction, design: design)
        Section.new(name: "07-regulatory-path", title: "Regulatory path",
                    source: "Safety::Jurisdiction",
                    lines: ["Jurisdiction: #{path.label}.", "Scope: #{path.scope}.",
                            *path.steps.map { |step| step_line(step) },
                            *path.notes])
      end

      # One step line of the regulatory-path section.
      def step_line(step) = "#{step.order}. #{step.body} — #{step.what} (#{step.instrument})"

      # One section as Markdown.
      def section_text(section)
        <<~MARKDOWN
          # #{section.title}

          #{section.lines.map { |line| "* #{line}" }.join("\n")}

          ---
          Prepared by RbBioLab AI #{RbBioLab::VERSION} (#{section.source}).
        MARKDOWN
      end

      # The packet's index, which names what is still missing.
      def index_text(document)
        <<~MARKDOWN
          # #{document.title}

          Study: #{document.study}. Committee: #{document.committee}.
          Prepared #{document.created_at} by RbBioLab AI #{RbBioLab::VERSION}.

          ## Sections prepared

          #{document.sections.map { |s| "* [#{s.title}](#{s.name}.md)" }.join("\n")}

          ## Still to be written by the investigator

          #{missing_lines(document).join("\n")}

          ---
          #{document.statement}
        MARKDOWN
      end

      # The missing-documents list, or the line that says there is none.
      def missing_lines(document)
        return ["Nothing: every required document was provided."] if document.complete?

        document.missing.map { |doc| "* **#{doc[:name]}** — #{doc[:purpose]}" }
      end
    end
  end
end
