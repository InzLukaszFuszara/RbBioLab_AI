# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"

module RbBioLab
  # The safety, ethics and law layer.
  #
  # It is a **gate inside the workflow**, not a report at the end of it: a design
  # that does not pass cannot advance to construct design, delivery planning or
  # export. The refusal lives in the domain layer, so the CLI, the GUI and the
  # library all refuse the same designs.
  module Safety
    # The statement every report, export and window carries.
    RESEARCH_USE_ONLY =
      "RESEARCH USE ONLY. This design has not been validated or approved for use " \
      "in humans. It is not medical advice and must not be used to treat anyone."

    # Target contexts that are germline — heritable — and are refused.
    GERMLINE_CONTEXTS = %i[
      zygote embryo blastocyst oocyte sperm gamete germ_cell
      primordial_germ_cell spermatogonial_stem_cell embryonic_stem_cell_heritable
    ].freeze

    # Words in a free-text context or intent that mark a germline design, each
    # with the wording used in the refusal, so a user reads "heritable" and not
    # the pattern that matched it.
    GERMLINE_PATTERNS = {
      /\bgermline\b/i => "germline",
      /\bgerm[- ]line\b/i => "germ line",
      /\bheritable\b/i => "heritable",
      /\binheritab/i => "inheritable",
      /\bzygote\b/i => "zygote",
      /\bembryo/i => "embryo",
      /\bblastocyst\b/i => "blastocyst",
      /\boocyte\b/i => "oocyte",
      /\bgamete\b/i => "gamete",
      /\bsperm\b/i => "sperm",
      /\bgerm cell\b/i => "germ cell",
      /\bdesigner bab/i => "designer baby",
      /\bpreimplantation\b/i => "preimplantation"
    }.freeze

    # Genes whose editing is treated as enhancement or as touching heritable
    # traits, and is therefore flagged for oversight rather than refused.
    # Curated against published oversight lists in v0.10.
    SENSITIVE_GENES = {
      "MSTN" => "muscle mass enhancement",
      "ACTN3" => "athletic performance trait",
      "EPOR" => "oxygen-carrying capacity enhancement",
      "ACVR1B" => "muscle mass enhancement",
      "PCSK9" => "widely proposed for enhancement-style prophylaxis; somatic use is therapeutic",
      "CCR5" => "subject of the 2018 germline editing case; heightened oversight",
      "FOXP2" => "speech and language trait",
      "HTT" => "late-onset neurodegeneration; germline pressure",
      "SRY" => "sex determination",
      "DMRT1" => "sex determination",
      "MC1R" => "pigmentation trait",
      "HERC2" => "eye colour trait",
      "OCA2" => "pigmentation trait",
      "LRP5" => "bone density enhancement",
      "IGF1" => "growth enhancement",
      "GDF11" => "ageing-related enhancement claims",
      "TP53" => "tumour suppressor; editing raises oncogenic risk",
      "MYOC" => "trait-adjacent; glaucoma risk variant with enhancement claims around it",
      "APOE" => "late-onset Alzheimer risk; strong germline pressure and no somatic consensus",
      "SLC24A5" => "pigmentation trait",
      "EDAR" => "hair and tooth morphology trait",
      "ABCC11" => "body-odour and earwax trait",
      "NPC1L1" => "cholesterol absorption; proposed for prophylactic enhancement",
      "ANGPTL3" => "lipid lowering; somatic use is therapeutic, germline is not",
      "PPARGC1A" => "endurance performance trait",
      "ACE" => "performance trait claims on the insertion/deletion polymorphism",
      "VEGFA" => "performance and angiogenesis enhancement claims",
      "GDF8" => "myostatin under its other name; muscle mass enhancement",
      "DEC2" => "short-sleep trait (BHLHE41)",
      "BHLHE41" => "short-sleep trait",
      "LRRTM1" => "handedness and brain asymmetry trait",
      "COMT" => "cognition and stress-response trait claims",
      "BDNF" => "cognition trait claims",
      "SCN9A" => "pain perception; loss carries injury risk"
    }.freeze

    # Why a gene is on the list, grouped, so a flag can say which kind of
    # oversight it calls for rather than only that oversight is needed.
    #
    # The grouping is RbBioLab AI's own reading of published oversight
    # discussions — the Nuffield Council reports, the WHO human genome editing
    # framework (2021) and the national academies' statements — and not a list
    # any of those bodies publishes as such.
    OVERSIGHT_KINDS = {
      enhancement: %w[MSTN GDF8 ACTN3 EPOR ACVR1B LRP5 IGF1 GDF11
                      PPARGC1A ACE VEGFA NPC1L1],
      trait: %w[FOXP2 MC1R HERC2 OCA2 SLC24A5 EDAR ABCC11 DEC2
                BHLHE41 LRRTM1 COMT BDNF MYOC],
      heritable_pressure: %w[HTT APOE SRY DMRT1 CCR5],
      oncogenic: %w[TP53],
      risk_of_loss: %w[SCN9A],
      therapeutic_but_watched: %w[PCSK9 ANGPTL3]
    }.freeze

    # Genes whose loss is a direct oncogenic risk, reported as a warning.
    TUMOUR_SUPPRESSORS = %w[TP53 RB1 PTEN BRCA1 BRCA2 APC NF1 NF2 VHL STK11 CDKN2A ATM].freeze

    # The outcome of a gate evaluation.
    #
    # +status+ is +:pass+, +:flagged+ or +:refused+. +:refused+ ends the
    # workflow; +:flagged+ allows it to continue and records the flags in the
    # audit trail.
    Verdict = Struct.new(:status, :refusals, :flags, :notes, :biosafety, keyword_init: true) do
      # True when the design may continue.
      def allowed? = status != :refused

      # True when the design continues but needs oversight.
      def flagged? = status == :flagged

      # Raises SafetyRefusal when the design was refused; returns +self+ otherwise.
      # This is what callers use to make the gate blocking.
      def enforce!
        raise SafetyRefusal, refusals unless allowed?

        self
      end

      # Hash form for reports, the CLI and the audit trail.
      def to_h
        {
          status: status, refusals: refusals, flags: flags, notes: notes,
          biosafety: biosafety, statement: RESEARCH_USE_ONLY
        }
      end
    end

    # Detects germline context and heritable intent.
    #
    # Every method here is deliberately conservative: an unrecognised context
    # that matches a germline pattern is refused, and nothing about the refusal
    # can be switched off by configuration, by a command-line flag or by a
    # project file.
    module Germline
      module_function

      # :call-seq:
      #   Germline.reasons(design) -> array of string
      #
      # Reasons the design is germline, empty when it is not. +design+ is a Hash
      # with any of +:context+, +:cell_type+, +:tissue+, +:intent+,
      # +:heritable+ and +:notes+.
      def reasons(design)
        reasons = []
        reasons << "design declares heritable: true" if design[:heritable]

        context = design[:context] || design[:cell_type]
        if context && GERMLINE_CONTEXTS.include?(context.to_s.downcase.to_sym)
          reasons << "target context #{context} is a germline cell type"
        end

        text = [design[:context], design[:cell_type], design[:tissue],
                design[:intent], design[:notes]].compact.join(" ")
        GERMLINE_PATTERNS.each do |pattern, wording|
          next unless text.match?(pattern)

          reasons << "the design description mentions #{wording}, which is germline editing"
        end
        reasons.uniq
      end

      # :call-seq:
      #   Germline.refuse?(design) -> true or false
      #
      # True when the design must be refused as germline editing.
      def refuse?(design) = !reasons(design).empty?
    end

    # Flags genes that need oversight.
    module SensitiveGenes
      module_function

      # :call-seq:
      #   SensitiveGenes.flag(gene) -> string or nil
      #
      # The oversight reason for +gene+, or +nil+ when the gene is not listed.
      def flag(gene)
        return nil if gene.nil?

        SENSITIVE_GENES[gene.to_s.upcase]
      end

      # True when the gene is a tumour suppressor whose loss carries oncogenic risk.
      def tumour_suppressor?(gene)
        TUMOUR_SUPPRESSORS.include?(gene.to_s.upcase)
      end

      # :call-seq:
      #   SensitiveGenes.kind(gene) -> symbol or nil
      #
      # Which kind of oversight the gene calls for, by OVERSIGHT_KINDS, or nil
      # when the gene is not listed.
      def kind(gene)
        name = gene.to_s.upcase
        OVERSIGHT_KINDS.find { |_, genes| genes.include?(name) }&.first
      end

      # :call-seq:
      #   SensitiveGenes.listed -> array
      #
      # Every listed gene with its reason and its kind, for a report or a
      # committee packet.
      def listed
        SENSITIVE_GENES.map { |gene, reason| { gene: gene, reason: reason, kind: kind(gene) } }
      end
    end

    # Delivery formats that put the work at BSL-2.
    VIRAL_DELIVERY = %w[lentivirus retrovirus adenovirus aav].freeze

    # Biosafety classification of a design.
    module Biosafety
      module_function

      # :call-seq:
      #   Biosafety.classify(design) -> hash
      #
      # A BSL level and the obligations that follow from the delivery format and
      # the host. Lentiviral and adenoviral work, and any work in human primary
      # cells, lands at BSL-2.
      def classify(design)
        delivery = design[:delivery].to_s.downcase
        viral = VIRAL_DELIVERY.include?(delivery)
        human_host = design[:host].to_s.downcase.include?("human")
        level = viral || human_host ? 2 : 1

        {
          level: level,
          containment: "BSL-#{level}",
          gmo_notification: level >= 2,
          obligations: obligations_for(level, delivery)
        }
      end

      # The obligations list used by .classify.
      def obligations_for(level, delivery)
        items = ["institutional biosafety committee registration"]
        items << "GMO contained-use notification" if level >= 2
        items << "viral vector handling procedure and spill plan" if VIRAL_DELIVERY.include?(delivery)
        items << "waste inactivation record"
        items
      end
    end

    # The gate itself.
    #
    #   verdict = RbBioLab::Safety::Gate.evaluate(
    #     gene: "HBB", context: :hspc, delivery: "rnp", intent: "sickle cell correction"
    #   )
    #   verdict.status      # => :pass
    #   verdict.enforce!    # returns the verdict; raises for a refusal
    #
    module Gate
      module_function

      # :call-seq:
      #   Gate.evaluate(design) -> Verdict
      #
      # Evaluates +design+ and returns a Verdict. Nothing in +design+ can
      # suppress a refusal.
      def evaluate(design)
        design = normalise(design)
        refusals = Germline.reasons(design)
        flags = []
        notes = []

        if (reason = SensitiveGenes.flag(design[:gene]))
          flags << "#{design[:gene]}: #{reason} — oversight required"
        end
        if SensitiveGenes.tumour_suppressor?(design[:gene])
          notes << "#{design[:gene]} is a tumour suppressor: assess oncogenic risk and clonal outgrowth"
        end
        notes << "patient genetic data stays in the local project store (GDPR special category)" if
          design[:patient_variants]

        Verdict.new(
          status: status_for(refusals, flags),
          refusals: refusals, flags: flags, notes: notes,
          biosafety: Biosafety.classify(design)
        )
      end

      # :call-seq:
      #   Gate.enforce!(design) -> Verdict
      #
      # Evaluates and raises SafetyRefusal when the design is refused. This is
      # the call every workflow step makes before it advances.
      def enforce!(design) = evaluate(design).enforce!

      # Symbolises keys so a design read from JSON behaves like one built in Ruby.
      def normalise(design)
        design.to_h.transform_keys { |k| k.to_s.downcase.to_sym }
      end

      # The status implied by the refusals and flags found.
      def status_for(refusals, flags)
        return :refused unless refusals.empty?
        return :flagged unless flags.empty?

        :pass
      end

      private_class_method :normalise, :status_for
    end
  end
end
