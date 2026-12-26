# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "../safety/gate"
require_relative "mechanism"
require_relative "target"

module RbBioLab
  module Design
    # Turns a disease mechanism and a target cell type into ranked editing
    # strategies.
    #
    # The planner answers the question that stands between a diagnosis and a
    # guide RNA: what kind of edit is this, and can these cells take it? A
    # correction that needs homology-directed repair is near-useless in a
    # post-mitotic neuron, an allele-specific knockout needs a heterozygous
    # difference to aim at, and silencing a toxic allele leaves the gene in
    # place, which is an advantage for one disease and a failure for another.
    #
    #   plan = RbBioLab::Design::Strategy.plan(
    #     gene: "HBB", consequence: :missense, inheritance: :recessive, cell_type: :hspc
    #   )
    #   plan.mechanism.mechanism        # => :loss_of_function
    #   plan.strategies.first.id        # => :point_correction
    #   plan.strategies.first.rationale
    #
    # The plan is a recommendation with its reasoning attached, never a
    # decision: every strategy carries what it requires, what it risks and the
    # version in which RbBioLab designs it. The safety gate runs before any
    # strategy is produced, so a germline target returns no plan at all.
    module Strategy
      # The editing strategies this version knows, each declared as data.
      #
      # +mechanisms+ lists the disease mechanisms the strategy treats,
      # +modalities+ the editing chemistries that can carry it out, +requires+
      # the properties the target cells must have, and +available+ the RbBioLab
      # version whose design tools cover it.
      CATALOGUE = {
        point_correction: {
          label: "Point correction",
          summary: "Restore the reference base or codon at the variant itself.",
          mechanisms: %i[loss_of_function dominant_negative],
          modalities: %i[base_editing prime_editing hdr],
          requires: %i[precise_edit], consequences: %i[missense nonsense start_loss splice synonymous],
          risks: ["Bystander editing within the base editor's window",
                  "Reversion is impossible once the edit is made"],
          available: "v0.4.0"
        },
        exon_skipping: {
          label: "Exon skipping",
          summary: "Remove or reframe the affected exon so a shortened but working product is made.",
          mechanisms: %i[loss_of_function dominant_negative],
          modalities: %i[nuclease_pair nuclease],
          requires: [], consequences: %i[frameshift nonsense splice in_frame_deletion],
          risks: ["The shortened protein has to retain function",
                  "Two cuts risk deletion, inversion and translocation"],
          available: "v0.4.0"
        },
        gene_addition: {
          label: "Gene addition",
          summary: "Insert a working copy of the coding sequence at a safe harbour or the native locus.",
          mechanisms: %i[loss_of_function],
          modalities: %i[hdr integrase],
          requires: %i[donor_template], consequences: [],
          risks: ["Expression from a safe harbour is not natively regulated",
                  "Insertional mutagenesis at an unintended site"],
          available: "v0.5.0"
        },
        upregulation: {
          label: "Upregulation of a compensating gene",
          summary: "Switch a paralogue or a silenced locus back on with CRISPRa instead of editing DNA.",
          mechanisms: %i[loss_of_function],
          modalities: %i[crispra], requires: [], consequences: [],
          risks: ["Needs a gene that can compensate",
                  "Activation is not permanent unless the regulatory element is edited"],
          available: "v0.6.0"
        },
        regulatory_edit: {
          label: "Regulatory element edit",
          summary: "Edit an enhancer or silencer so the cell changes which gene it expresses " \
                   "— the BCL11A erythroid enhancer approach.",
          mechanisms: %i[loss_of_function],
          modalities: %i[nuclease base_editing], requires: [], consequences: [],
          risks: ["The compensating programme has to exist in this cell type",
                  "Enhancers are cell-type specific, so off-tissue effects differ"],
          available: "v0.4.0"
        },
        allele_specific_knockout: {
          label: "Allele-specific knockout",
          summary: "Cut only the disease allele, using the variant itself or a linked SNP in the " \
                   "PAM or seed region.",
          mechanisms: %i[gain_of_function dominant_negative],
          modalities: %i[nuclease], requires: %i[heterozygous_difference], consequences: [],
          risks: ["Needs a PAM or seed difference between the alleles",
                  "Discrimination has to be measured, not assumed"],
          available: "v0.4.0"
        },
        silencing: {
          label: "Transcriptional silencing",
          summary: "Repress the toxic allele with CRISPRi or an epigenome editor, leaving the DNA intact.",
          mechanisms: %i[gain_of_function dominant_negative],
          modalities: %i[crispri epigenome_editing], requires: [], consequences: [],
          risks: ["Repression may not be allele-specific",
                  "Durability of the silenced state has to be shown"],
          available: "v0.6.0"
        },
        knockout: {
          label: "Knockout of both alleles",
          summary: "Disrupt the gene outright, which only treats a disease whose product is purely toxic.",
          mechanisms: %i[gain_of_function],
          modalities: %i[nuclease], requires: [], consequences: [],
          risks: ["Removes the normal function of the gene as well",
                  "Indel spectrum is not uniform across the edited population"],
          available: "v0.4.0"
        },
        rna_targeting: {
          label: "RNA targeting",
          summary: "Cut or edit the transcript with Cas13 instead of the genome.",
          mechanisms: %i[gain_of_function dominant_negative],
          modalities: %i[rna_knockdown rna_base_editing], requires: [], consequences: [],
          risks: ["The effect lasts only as long as the editor is present",
                  "Collateral cleavage has to be excluded in the target cells"],
          available: "v0.6.0"
        }
      }.freeze

      # How each editing chemistry is named in reports and in the wizard.
      MODALITY_LABELS = {
        hdr: "homology-directed repair", base_editing: "base editing",
        prime_editing: "prime editing", nuclease: "nuclease cut",
        nuclease_pair: "paired nuclease cuts", integrase: "integrase insertion",
        crispra: "CRISPRa activation", crispri: "CRISPRi repression",
        epigenome_editing: "epigenome editing", rna_knockdown: "Cas13 knockdown",
        rna_base_editing: "RNA base editing"
      }.freeze

      # One strategy, scored and reasoned for the plan it belongs to.
      Candidate = Struct.new(:id, :label, :summary, :modalities, :score, :rationale, :risks,
                             :cautions, :available, keyword_init: true) do
        # True when nothing in the target context argues against the strategy.
        def unreserved? = cautions.empty?

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            id: id, label: label, summary: summary, modalities: modalities, score: score,
            rationale: rationale, risks: risks, cautions: cautions, available: available
          }
        end
      end

      # A whole plan: the mechanism, the target, the ranked strategies and the
      # somatic-sufficiency finding.
      Plan = Struct.new(:gene, :mechanism, :target, :strategies, :somatic, :verdict,
                        keyword_init: true) do
        # The highest-ranked strategy.
        def recommended = strategies.first

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            gene: gene, mechanism: mechanism.to_h, target: target.to_h,
            strategies: strategies.map(&:to_h), somatic: somatic, safety: verdict.to_h,
            model_version: Design::Scoring::MODEL_VERSION
          }
        end
      end

      module_function

      # :call-seq:
      #   Strategy.plan(gene:, consequence:, cell_type:, ...) -> Plan
      #
      # Classifies the mechanism, resolves the target context and ranks the
      # strategies that treat it. Keyword arguments are those of
      # Mechanism.classify plus +cell_type+, +cell_autonomous+ and
      # +allele_difference+ (true when the alleles differ where a guide could
      # tell them apart). Raises RbBioLab::SafetyRefusal for a germline target.
      def plan(gene:, consequence:, cell_type:, inheritance: :unknown, zygosity: nil,
               evidence: [], last_exon: false, cell_autonomous: true, allele_difference: nil)
        context = Target.context(cell_type)
        finding = Mechanism.classify(gene: gene, consequence: consequence, inheritance: inheritance,
                                     zygosity: zygosity, evidence: evidence, last_exon: last_exon)
        verdict = Safety::Gate.enforce!(gene: gene, cell_type: context.id,
                                        tissue: context.tissue,
                                        intent: "#{finding.mechanism} correction",
                                        delivery: context.delivery.first)
        allele_difference = zygosity.to_s == "heterozygous" if allele_difference.nil?

        Plan.new(gene: gene, mechanism: finding, target: context, verdict: verdict,
                 somatic: Target.somatic_sufficiency(context, cell_autonomous: cell_autonomous),
                 strategies: rank(finding, context, allele_difference))
      end

      # :call-seq:
      #   Strategy.rank(finding, context, allele_difference) -> array of Candidate
      #
      # The strategies that treat +finding+, scored against +context+ and sorted
      # best first. An uncertain mechanism is planned for as a loss of function
      # *and* a gain of function, because both have to stay on the table until an
      # assay decides.
      def rank(finding, context, allele_difference)
        mechanisms = if finding.uncertain?
                       %i[loss_of_function gain_of_function dominant_negative]
                     else
                       [finding.mechanism]
                     end
        candidates = CATALOGUE.filter_map do |id, definition|
          next unless definition[:mechanisms].intersect?(mechanisms)

          candidate(id, definition, finding, context, allele_difference)
        end
        candidates.sort_by { |item| [-item.score, item.id.to_s] }
      end

      # Builds and scores one Candidate.
      def candidate(id, definition, finding, context, allele_difference)
        cautions = cautions_for(definition, finding, context, allele_difference)
        Candidate.new(
          id: id, label: definition[:label], summary: definition[:summary],
          modalities: modalities_for(definition, context), available: definition[:available],
          risks: definition[:risks], cautions: cautions,
          score: score_for(definition, finding, context, cautions),
          rationale: rationale_for(definition, finding, context)
        )
      end

      # Modalities that can carry the strategy out in these cells: homology-directed
      # repair is dropped where the cells cannot perform it.
      def modalities_for(definition, context)
        definition[:modalities].reject { |modality| modality == :hdr && !context.hdr_competent? }
      end

      # :call-seq:
      #   Strategy.modality_labels(definition, context) -> array of string
      #
      # The usable chemistries of a strategy, named as a reader reads them.
      def modality_labels(definition, context)
        modalities_for(definition, context).map do |modality|
          MODALITY_LABELS.fetch(modality, modality.to_s.tr("_", " "))
        end
      end

      # What argues against the strategy in this context.
      def cautions_for(definition, finding, context, allele_difference)
        cautions = []
        if definition[:requires].include?(:heterozygous_difference) && !allele_difference
          cautions << "No heterozygous difference was given, so there may be nothing to aim at " \
                      "that distinguishes the two alleles."
        end
        if definition[:modalities] == [:hdr] && !context.hdr_competent?
          cautions << "#{context.label}s do not perform homology-directed repair efficiently; " \
                      "this needs an integrase or a dividing cell population."
        end
        if definition[:requires].include?(:precise_edit) && !precise_consequence?(definition, finding)
          cautions << "#{Mechanism.phrase(finding.inputs[:consequence]).capitalize} is not corrected " \
                      "by changing a single base; reframing or replacement is needed."
        end
        cautions << "The mechanism is uncertain, so this strategy is one of two incompatible bets." if
          finding.uncertain?
        cautions
      end

      # True when the variant is the kind of change a precise edit can undo.
      def precise_consequence?(definition, finding)
        definition[:consequences].empty? ||
          definition[:consequences].include?(finding.inputs[:consequence])
      end

      # The score: how well the strategy fits the mechanism and the cells, 0 to 100.
      def score_for(definition, finding, context, cautions)
        score = definition[:mechanisms].include?(finding.mechanism) ? 70 : 50
        score += 10 if definition[:consequences].include?(finding.inputs[:consequence])
        score += 5 if definition[:modalities].intersect?(modality_fit(context))
        score += 5 if context.ex_vivo?
        score -= 15 * cautions.length
        score.clamp(0, 100)
      end

      # Modalities that suit the cell cycle of the target context.
      def modality_fit(context)
        context.dividing? ? %i[hdr nuclease nuclease_pair] : %i[base_editing prime_editing crispri crispra]
      end

      # The reasoning shown beside the strategy in the wizard and the reports.
      def rationale_for(definition, finding, context)
        [
          "#{definition[:label]} addresses #{finding.mechanism.to_s.tr("_", " ")}, which is what " \
          "#{finding.inputs[:gene]} shows here (#{finding.confidence} confidence).",
          "In #{context.label.downcase}s (#{context.mode.to_s.tr("_", " ")}, " \
          "#{context.cell_cycle.to_s.tr("_", " ")}) the usable chemistries are " \
          "#{modality_labels(definition, context).join(", ")}.",
          "RbBioLab designs this strategy in #{definition[:available]}."
        ]
      end

      private_class_method :candidate, :cautions_for, :precise_consequence?, :score_for,
                           :modality_fit, :rationale_for
    end
  end
end
