# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "fileutils"
require "time"

require_relative "../errors"
require_relative "../translate"
require_relative "../safety/gate"
require_relative "../safety/gmo"
require_relative "toxicology"

module RbBioLab
  module Translate
    # The submission dossier, laid out the way an authority reads it.
    #
    #   dossier = RbBioLab::Translate::Dossier.assemble(project, design: design)
    #   dossier.modules.map(&:title)
    #   RbBioLab::Translate::Dossier.write(dossier, "artifacts/dossier")
    #
    # A clinical-trial application for an edited cell or gene product is read
    # in the Common Technical Document's five modules, and the quality,
    # non-clinical and clinical parts are written to Annex I of Regulation
    # (EU) No 536/2014 and to Part IV of Annex I to Directive 2001/83/EC.
    #
    # RbBioLab AI can fill in only what the project actually holds: the design
    # and its safety gate, the GMO classification, the editing and off-target
    # results with their denominators, the protocol versions and the audit
    # trail. Everything else — the protocol, the investigator's brochure, the
    # quality dossier from the manufacturer, the insurance — is listed by name
    # as outstanding and stays outstanding. A section nobody has written does
    # not become written by appearing in an index.
    #
    # The dossier is a skeleton to work from. It is not a submission, it is
    # not reviewed, and nothing here is filed with anyone.
    module Dossier
      # What the whole document says about itself.
      STATEMENT = "Skeleton of a clinical-trial application, assembled from this " \
                  "project's records. Not a submission, not legal advice, and not " \
                  "a statement that the package suffices. Nothing is filed by " \
                  "RbBioLab AI."

      # One part of a module.
      Part = Struct.new(:name, :title, :lines, :source, :outstanding, keyword_init: true) do
        # True when nothing in this part is waiting on someone else.
        def ready? = outstanding.empty?
      end

      # One CTD module.
      Module_ = Struct.new(:number, :name, :title, :basis, :parts, keyword_init: true) do
        # Everything this module is still waiting on.
        def outstanding = parts.flat_map(&:outstanding)
      end

      # The assembled dossier.
      Document = Struct.new(:title, :project, :jurisdiction, :modules, :outstanding,
                            :statement, :created_at, keyword_init: true) do
        # True when every part is filled, which a real dossier rarely is here.
        def complete? = outstanding.empty?
      end

      # The five modules and what each is written to.
      MODULES = {
        administrative: { number: 1, title: "Module 1 — Administrative information",
                          basis: "Regulation (EU) No 536/2014, Annex I, sections A to G" },
        summaries: { number: 2, title: "Module 2 — Summaries",
                     basis: "the overviews that introduce modules 3 to 5" },
        quality: { number: 3, title: "Module 3 — Quality (IMPD-Q)",
                   basis: "Directive 2001/83/EC, Annex I, Part IV; the ATMP guideline" },
        non_clinical: { number: 4, title: "Module 4 — Non-clinical",
                        basis: "Regulation (EU) No 536/2014, Annex I, section F" },
        clinical: { number: 5, title: "Module 5 — Clinical",
                    basis: "Regulation (EU) No 536/2014, Annex I, sections D and E" }
      }.freeze

      # Written by the sponsor, the manufacturer or the investigator, never here.
      THEIRS = {
        administrative: ["cover letter", "application form", "proof of the fee",
                         "the ethics committee's opinion", "insurance or indemnity",
                         "labelling of the investigational product"],
        summaries: ["quality overall summary", "non-clinical overview",
                    "clinical overview"],
        quality: ["drug substance and drug product description",
                  "manufacturing process and controls",
                  "batch analysis and release specification",
                  "potency assay validation", "stability data",
                  "environmental risk assessment for a GMO product"],
        non_clinical: ["GLP toxicology report", "biodistribution study report",
                       "tumorigenicity assessment, where it applies",
                       "immunogenicity assessment"],
        clinical: ["clinical trial protocol", "investigator's brochure",
                   "informed consent documents", "previous clinical experience, if any",
                   "the long-term follow-up plan"]
      }.freeze

      module_function

      # :call-seq:
      #   Dossier.assemble(project, design:, jurisdiction: :pl, delivery: nil,
      #                    cells: nil, held: []) -> document
      #
      # The dossier this project can support. +held+ names the sponsor's
      # documents that already exist, so they drop off the outstanding list.
      # Raises SafetyRefusal for a refused design: there is nothing to submit.
      def assemble(project, design:, jurisdiction: :pl, delivery: nil, cells: nil, held: [])
        verdict = Safety::Gate.enforce!(design)
        held = held.map { |item| item.to_s.downcase }
        parts = { design: design, verdict: verdict, delivery: delivery || design[:delivery],
                  cells: cells || design[:cells], held: held, project: project }
        Document.new(title: "Clinical-trial application — #{project.name}",
                     project: project.name, jurisdiction: jurisdiction.to_sym,
                     modules: modules_for(parts),
                     outstanding: outstanding_for(held), statement: STATEMENT,
                     created_at: Time.now.utc.iso8601).freeze
      end

      # :call-seq:
      #   Dossier.write(document, directory) -> array
      #
      # Writes one Markdown file per module plus an index, and returns the paths.
      def write(document, directory)
        FileUtils.mkdir_p(directory)
        paths = document.modules.map do |mod|
          path = File.join(directory, format("%02d-%s.md", mod.number, mod.name))
          File.write(path, module_text(document, mod))
          path
        end
        index = File.join(directory, "README.md")
        File.write(index, index_text(document))
        [index, *paths]
      end

      # Every module, in the order an assessor reads them.
      def modules_for(parts)
        MODULES.map do |name, meta|
          Module_.new(number: meta[:number], name: name, title: meta[:title],
                      basis: meta[:basis], parts: send(:"#{name}_parts", parts)).freeze
        end
      end

      # Module 1: what the project knows about itself.
      def administrative_parts(parts)
        [Part.new(name: "identification", title: "Trial and product identification",
                  lines: ["Project: #{parts[:project].name}",
                          "Gene: #{parts[:design][:gene] || "not recorded"}",
                          "Delivery: #{parts[:delivery] || "not recorded"}",
                          "Jurisdiction: Poland and the European Union"],
                  source: "the project record", outstanding: still_theirs(:administrative,
                                                                          parts[:held])).freeze]
      end

      # Module 2: the summaries are written by people; the project supplies the
      # editing result they summarise.
      def summaries_parts(parts)
        [Part.new(name: "editing-summary", title: "Summary of the editing strategy",
                  lines: ["Strategy: #{parts[:design][:strategy] || "not recorded"}",
                          "Safety gate: #{parts[:verdict].status}",
                          "Every editing figure in this dossier carries the reads " \
                          "behind it; a figure without its denominator is not quoted."],
                  source: "the project record and the safety gate",
                  outstanding: still_theirs(:summaries, parts[:held])).freeze]
      end

      # Module 3: the GMO classification, which follows from the delivery.
      def quality_parts(parts)
        classification = Safety::Gmo.classify(delivery: parts[:delivery] || :rnp,
                                              host: parts[:cells])
        [Part.new(name: "gmo-status", title: "GMO status of the investigational product",
                  lines: [gmo_line(classification), *Array(classification.notes)],
                  source: "Safety::Gmo",
                  outstanding: still_theirs(:quality, parts[:held])).freeze]
      end

      # How the GMO regime reads this product, in one line.
      def gmo_line(classification)
        return "No GMO regime arises for the formulation itself." unless classification.notifiable?

        "Regime: #{classification.regime}, category #{classification.category}; " \
          "the authority is #{classification.authority}."
      end

      # Module 4: the studies this product needs, named but not written.
      def non_clinical_parts(parts)
        plan = Toxicology.plan(delivery: parts[:delivery] || :rnp, cells: parts[:cells])
        [Part.new(name: "study-list", title: "Non-clinical studies this product requires",
                  lines: plan.studies.map { |study| "#{study.label} — #{study.question}" } +
                         plan.warnings,
                  source: "Translate::Toxicology",
                  outstanding: still_theirs(:non_clinical, parts[:held])).freeze]
      end

      # Module 5: the clinical part, where RbBioLab AI supplies nothing but a
      # reminder of what it will not supply.
      def clinical_parts(parts)
        [Part.new(name: "clinical", title: "Clinical documentation",
                  lines: ["RbBioLab AI writes no part of module 5.",
                          "It does not calculate a starting dose for a person; the " \
                          "non-clinical package and the investigators justify it.",
                          "Long-term follow-up is expected where the vector integrates " \
                          "or the cells persist."],
                  source: "none — this module is written by the investigators",
                  outstanding: still_theirs(:clinical, parts[:held])).freeze]
      end

      # The documents of one module that the sponsor has not said it holds.
      def still_theirs(name, held)
        THEIRS.fetch(name).reject { |item| held.include?(item.downcase) }
      end

      # Everything outstanding across the whole dossier.
      def outstanding_for(held)
        THEIRS.keys.flat_map { |name| still_theirs(name, held) }
      end

      # One module as Markdown.
      def module_text(document, mod)
        lines = ["# #{mod.title}", "", "Written to #{mod.basis}.", ""]
        mod.parts.each do |part|
          lines += ["## #{part.title}", "", *part.lines.map { |line| "* #{line}" }, "",
                    "Source: #{part.source}.", ""]
          lines += ["Outstanding:", "",
                    *part.outstanding.map { |item| "* #{item} — not on record" }, ""]
        end
        "#{(lines + [document.statement]).join("\n")}\n"
      end

      # The index that opens the dossier.
      def index_text(document)
        lines = ["# #{document.title}", "", document.statement, "",
                 "Assembled #{document.created_at}.", "", "## Modules", ""]
        document.modules.each do |mod|
          lines << format("* [%s](%02d-%s.md) — %d outstanding", mod.title, mod.number,
                          mod.name, mod.outstanding.length)
        end
        lines += ["", "## Outstanding across the dossier", "",
                  *document.outstanding.map { |item| "* #{item}" }]
        "#{lines.join("\n")}\n"
      end
    end
  end
end
