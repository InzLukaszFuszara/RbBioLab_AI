# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"
require_relative "guide_chromatin"

module RbBioLab
  module Gui
    # The windows of the Home and Design tabs: what each command asks for, and
    # what it answers.
    #
    # A window is a list of parameter keys and a runner. The keys are the ones
    # the command line takes, so the window cannot ask for something the
    # command line does not understand; the runner calls the same domain code
    # the command line calls, so the two front ends cannot drift into
    # answering differently. What is left here is the shape of the answer —
    # which columns, and which sentences go with them.
    #
    # Every answer carries the scoring model's version, because a built-in
    # heuristic must never be mistaken for a licensed predictor.
    module DesignWindows
      # The version of the built-in scoring, printed with every ranked answer.
      MODEL = "model #{Design::Scoring::MODEL_VERSION}".freeze

      # What each command asks for, and whether it can run without it.
      ASKS = {
        target_context: { keys: %i[cell_type], required: %i[cell_type] },
        mechanism: { keys: %i[gene consequence inheritance zygosity evidence last_exon],
                     required: %i[consequence] },
        strategy: { keys: %i[gene consequence cell_type inheritance zygosity evidence last_exon],
                    required: %i[consequence cell_type] },
        wizard: { keys: %i[gene consequence cell_type inheritance zygosity evidence last_exon],
                  required: %i[consequence cell_type] },
        find_guides: { keys: %i[nuclease top max_mismatches gene context delivery intent
                                cell_type accessibility nucleosome methylation_track tracks
                                chromosome sequence_start],
                       required: [] },
        scan_offtargets: { keys: %i[spacer max_mismatches max_bulge top], required: %i[spacer] },
        repair_outcomes: { keys: %i[cut_site top], required: %i[cut_site] },
        base_editor: { keys: %i[position from to editor top], required: %i[position to] },
        prime_editor: { keys: %i[position from to delete top], required: %i[position] },
        modulator: { keys: %i[tss effector orientation top], required: %i[tss] },
        integrase: { keys: %i[position cargo system], required: %i[position] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # Whether a command is long enough to run off the main loop. Only one is
      # today: a genome is read record by record, and a window that stops
      # drawing for a minute looks like a window that has crashed.
      def long?(id, document) = id.to_sym == :scan_offtargets && !document[:genome].nil?

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        id = id.to_sym
        asks = ASKS.fetch(id)
        form = Form.new(id, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # :call-seq:
      #   DesignWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds and what the window has
      # open, and returns the answer to show. Raises RbBioLab::Error with a
      # sentence the user can act on when something it needs is not open.
      def run(id, document, values, token = nil)
        return run_scan_offtargets(document, values, token) if id.to_sym == :scan_offtargets

        send("run_#{id}", document, values)
      end

      # The sequence every design command works on, or the sentence that says
      # how to open one.
      def sequence(document)
        document.sequence ||
          raise(Error, "open a target sequence first: Home ▸ Open FASTA, or Open GenBank")
      end

      # :call-seq:
      #   DesignWindows.plan(document, values) -> Design::Strategy::Plan
      #
      # The strategy plan itself, for the wizard, which walks its steps rather
      # than showing a table.
      def plan(_document, values)
        RbBioLab.plan_strategy(
          gene: values[:gene] || "the target gene", consequence: values[:consequence],
          cell_type: values[:cell_type], inheritance: values[:inheritance] || :unknown,
          zygosity: values[:zygosity], evidence: values[:evidence] || [],
          last_exon: values.fetch(:last_exon, false)
        )
      end

      # +target context+: what editing these cells can and cannot do. A
      # germline context is refused here by the safety gate, and the refusal
      # is shown as a refusal — no setting in this window can change it.
      def run_target_context(document, values)
        context = Design::Target.context(values[:cell_type])
        document.set(:cell_type, context.id.to_s)
        Result.report("#{context.label} — #{context.tissue}",
                      ["Mode: #{context.mode}", "Cell cycle: #{context.cell_cycle}",
                       "HDR: #{context.hdr_competent? ? "available" : "not available"}",
                       "Delivery used in these cells: #{Array(context.delivery).join(", ")}",
                       "Edit fraction the therapy needs: #{context.required_edit_fraction}",
                       *context.notes])
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{values[:cell_type]}", e.reasons)
      end

      # +mechanism+: what the variant does, with the sentences behind the
      # verdict. An uncertain classification is a verdict and is shown as one,
      # because a guess printed as a mechanism is worse than an open question.
      def run_mechanism(_document, values)
        finding = Design::Mechanism.classify(
          gene: values[:gene] || "the target gene", consequence: values[:consequence],
          inheritance: values[:inheritance] || :unknown, zygosity: values[:zygosity],
          evidence: values[:evidence] || [], last_exon: values.fetch(:last_exon, false)
        )
        Result.report("#{finding.mechanism} (#{finding.confidence} confidence)",
                      [*finding.rationale, "Next: #{finding.next_steps.join("; ")}"])
      end

      # +strategy+: the mechanism and the ranked strategies, with the sentences
      # that justify them — the rationale is the answer, not an ornament.
      def run_strategy(_document, values)
        plan = RbBioLab.plan_strategy(
          gene: values[:gene] || "the target gene", consequence: values[:consequence],
          cell_type: values[:cell_type], inheritance: values[:inheritance] || :unknown,
          zygosity: values[:zygosity], evidence: values[:evidence] || [],
          last_exon: values.fetch(:last_exon, false)
        )
        rows = plan.strategies.map do |candidate|
          [candidate.label, candidate.score,
           candidate.modalities.map do |modality|
             Design::Strategy::MODALITY_LABELS.fetch(modality, modality.to_s)
           end.join(", "), candidate.available]
        end
        Result.table("#{plan.gene}: #{plan.mechanism.mechanism} " \
                     "(#{plan.mechanism.confidence} confidence)",
                     %w[STRATEGY SCORE MODALITIES FROM], rows,
                     notes: Wizard.rationale(plan) + [MODEL])
      end

      # +guides+: the candidates, with the patient column where a VCF is open.
      def run_find_guides(document, values)
        design = values.slice(:gene, :context, :delivery, :intent).compact
        ranked = RbBioLab.design_guides(
          sequence(document),
          nuclease: values[:nuclease] || document[:nuclease] || "SpCas9", top: values[:top],
          max_mismatches: values[:max_mismatches] || 3,
          design: design.empty? ? nil : design,
          variants: document.variants.empty? ? nil : document.variants,
          chromosome: values[:chromosome] || document[:chromosome], sample: document[:sample],
          chromatin: GuideChromatin.option(values)
        )
        document.guides = ranked
        shown = { assessed: ranked.any? { |entry| entry[:assessment] },
                  read: ranked.any? { |entry| entry[:chromatin] } }
        rows = ranked.map { |entry| guide_row(entry, shown) }
        Result.table("Candidates", guide_columns(shown), rows,
                     notes: guide_notes(ranked) + GuideChromatin.notes(ranked) + [MODEL])
      end

      # One candidate as a row. The chromatin term is a column of its own
      # beside the sequence score, never multiplied into it on screen: the two
      # disagree often, and which is wrong is the user's question.
      def guide_row(entry, shown)
        guide = entry[:guide]
        row = [guide.spacer, guide.pam, guide.strand, guide.start,
               format("%.3f", entry[:on_target]), format("%.3f", entry[:specificity]),
               entry[:off_targets].length]
        row << (entry[:chromatin]&.column || "no data") if shown[:read]
        shown[:assessed] ? row << (entry[:assessment]&.status || :valid) : row
      end

      # The candidate table's headings.
      def guide_columns(shown)
        columns = %w[SPACER PAM STRAND START ON-TGT SPEC OFF]
        columns += %w[CHROMATIN] if shown[:read]
        shown[:assessed] ? columns + %w[PATIENT] : columns
      end

      # Why a patient's variants invalidated or altered a candidate.
      def guide_notes(ranked)
        ranked.filter_map do |entry|
          assessment = entry[:assessment]
          next if assessment.nil? || assessment.status == :valid

          "#{entry[:guide].spacer}: #{assessment.status} — #{assessment.reasons.join("; ")}"
        end
      end

      # +offtargets+: a reference held in memory, or a genome read record by
      # record. The aligned site is beside the guide for every hit, so a
      # bulge's frame shift is not read as a row of mismatches.
      def run_scan_offtargets(document, values, token = nil)
        guide = Design::Guide.new(spacer: values[:spacer], pam: "NGG", start: 0,
                                  stop: values[:spacer].length, strand: :plus,
                                  nuclease: document[:nuclease] || "SpCas9")
        rows = offtarget_rows(guide, document, values, token)
        Result.table("Off-targets of #{values[:spacer]}",
                     %w[RECORD POSITION STRAND MM BULGE PROTOSPACER SCORE], rows,
                     notes: ["#{rows.length} site(s) within the budget", MODEL])
      end

      # The hits, from the genome where one is open and from the reference
      # otherwise.
      def offtarget_rows(guide, document, values, token = nil)
        budget = { max_mismatches: values[:max_mismatches] || 3,
                   max_bulge: values[:max_bulge] || 0 }
        if document[:genome]
          entries = Design::OffTarget.scan_file(guide, document[:genome],
                                                top: values[:top] || 50, **budget)
          token&.check!
          entries.map { |entry| offtarget_row(entry[:record], entry[:position], entry[:hit]) }
        else
          reference = if document[:reference]
                        IO::Fasta.read(document[:reference]).first.to_s
                      else
                        sequence(document).to_s
                      end
          hits = Design::OffTarget.scan(guide, reference, **budget)
          hits = hits.first(values[:top]) if values[:top]
          hits.map { |hit| offtarget_row(nil, hit.position, hit) }
        end
      end

      # One hit as a row.
      def offtarget_row(record, position, hit)
        [record || "—", position, hit.strand, hit.mismatches, hit.bulge_label || "—",
         hit.protospacer, format("%.4f", hit.score)]
      end

      # +outcomes+: what the cut is likely to leave behind.
      def run_repair_outcomes(document, values)
        prediction = Design::RepairOutcome.predict(sequence(document),
                                                   cut_site: values[:cut_site],
                                                   top: values[:top] || 10)
        rows = prediction.outcomes.map do |outcome|
          [outcome.label, format("%.2f%%", outcome.frequency * 100),
           outcome.frameshift? ? "frameshift" : "in frame"]
        end
        Result.table("Repair outcomes at #{prediction.cut_site}",
                     %w[OUTCOME FREQUENCY READING-FRAME], rows,
                     notes: ["frameshift #{(prediction.frameshift_probability * 100).round(1)}%, " \
                             "precision #{(prediction.precision * 100).round(1)}%",
                             *prediction.notes, MODEL])
      end

      # +editors+: the base editors that make this change, and their
      # bystanders — an edit with no bystander column is an edit half reported.
      def run_base_editor(document, values)
        target = sequence(document)
        from = values[:from] || target.to_s[values[:position]]
        plans = Design::BaseEditor.plan(target, position: values[:position], from: from,
                                                to: values[:to], editors: values[:editor],
                                                top: values[:top] || 10)
        raise Error, "no base editor makes #{from}>#{values[:to]}; try prime editing instead" if plans.empty?

        rows = plans.map do |plan|
          [plan.editor.name, plan.guide.spacer, plan.guide.pam, plan.guide.strand,
           plan.window_position, plan.bystanders.length, plan.fringe.length,
           format("%.3f", plan.score)]
        end
        Result.table("Base editors for #{from}>#{values[:to]} at #{values[:position]}",
                     %w[EDITOR SPACER PAM STRAND POS BYSTANDERS OUTSIDE SCORE], rows,
                     notes: plans.first.notes + [MODEL])
      end

      # +pegrna+: a substitution, an insertion or a deletion.
      def run_prime_editor(document, values)
        plans = Design::PrimeEditor.design(sequence(document), edit: prime_edit(values),
                                                               top: values[:top] || 5)
        raise Error, "no pegRNA can reach that position in this sequence" if plans.empty?

        rows = plans.map do |plan|
          [plan.guide.spacer, plan.pbs, plan.rt_template, plan.nick_to_edit,
           format("%.3f", plan.score)]
        end
        Result.table("pegRNAs at #{values[:position]}",
                     %w[SPACER PBS RT-TEMPLATE NICK-TO-EDIT SCORE], rows,
                     notes: plans.first.warnings + [MODEL])
      end

      # The edit a prime-editing window is to write.
      def prime_edit(values)
        position = values[:position]
        return Design::PrimeEditor.deletion(position: position, length: values[:delete]) if
          values[:delete]

        to = values[:to] or raise Error, "give what to write (--to), or how much to delete"
        return Design::PrimeEditor.insertion(position: position, sequence: to) if to.length > 1

        Design::PrimeEditor.substitution(position: position, to: to, from: values[:from])
      end

      # +modulate+: CRISPRa, CRISPRi or an epigenome effector against a TSS.
      def run_modulator(document, values)
        effector = (values[:effector] || :KRAB).to_sym
        orientation = (values[:orientation] || :plus).to_sym
        plans = Design::Modulator.plan(sequence(document), tss: values[:tss], effector: effector,
                                                           orientation: orientation, top: values[:top] || 10)
        raise Error, "no guide lands in that effector's window" if plans.empty?

        rows = plans.map do |plan|
          [plan.guide.spacer, plan.guide.strand, plan.distance_to_tss,
           plan.in_optimum? ? "yes" : "no", format("%.3f", plan.score)]
        end
        Result.table("Modulation around TSS #{values[:tss]}",
                     %w[SPACER STRAND TSS-DIST OPTIMUM SCORE], rows,
                     notes: plans.first.notes + [MODEL])
      end

      # +insert+: a large insertion through a serine integrase, with the
      # pseudo-sites it may also land in.
      def run_integrase(document, values)
        plan = Design::Integrase.plan(sequence(document), position: values[:position],
                                                          cargo_length: values[:cargo] || 1_000,
                                                          system: (values[:system] || :Bxb1).to_sym)
        lines = plan.steps.map { |step| "#{step.order}. #{step.description}" }
        lines += plan.pseudo_sites.map do |site|
          "Pseudo-site at #{site.position} (#{site.strand}, #{(site.identity * 100).round}% identity)"
        end
        lines += plan.warnings.map { |warning| "WARNING #{warning}" }
        Result.report("#{plan.system.name}: attB #{plan.system.att_b_length} bp", lines)
      end
    end
  end
end
