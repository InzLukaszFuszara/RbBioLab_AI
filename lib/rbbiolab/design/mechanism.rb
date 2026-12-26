# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"

module RbBioLab
  module Design
    # Classifies the disease mechanism of a variant: loss of function, gain of
    # function, or dominant negative.
    #
    # This is the first decision of a genome-editing project and the one that
    # the rest of the design follows from. Knocking out an allele treats a
    # toxic gain of function and does nothing for a loss of function; supplying
    # a working copy treats a loss of function and leaves a dominant-negative
    # protein in place. Getting it wrong does not produce a worse design, it
    # produces a design aimed at the wrong thing.
    #
    #   finding = RbBioLab::Design::Mechanism.classify(
    #     gene: "HBB", consequence: :missense, inheritance: :recessive
    #   )
    #   finding.mechanism   # => :loss_of_function
    #   finding.confidence  # => :moderate
    #   finding.rationale   # => ["A missense variant ...", ...]
    #
    # The classifier reasons from the variant consequence, the inheritance
    # pattern, the zygosity and any functional evidence the user supplies. It
    # reports +:uncertain+ rather than guessing, because an honest "we do not
    # know yet" sends the user to a functional assay, and a confident wrong
    # answer sends them to the bench with the wrong construct.
    module Mechanism
      # The mechanisms this version distinguishes.
      MECHANISMS = %i[loss_of_function gain_of_function dominant_negative uncertain].freeze

      # Variant consequences the classifier understands, and whether each one
      # destroys the product of the allele it sits on.
      CONSEQUENCES = {
        nonsense: "premature stop codon",
        frameshift: "frameshift",
        splice: "splice-site disruption",
        start_loss: "loss of the start codon",
        missense: "amino-acid substitution",
        in_frame_deletion: "in-frame deletion",
        synonymous: "synonymous substitution",
        repeat_expansion: "repeat expansion",
        copy_number_gain: "copy-number gain",
        copy_number_loss: "copy-number loss",
        promoter: "regulatory variant in the promoter",
        utr: "variant in an untranslated region"
      }.freeze

      # Consequences that remove the function of the allele they sit on.
      NULL_CONSEQUENCES = %i[nonsense frameshift splice start_loss copy_number_loss].freeze

      # Inheritance patterns the classifier understands.
      INHERITANCE = %i[recessive dominant x_linked mitochondrial de_novo somatic unknown].freeze

      # Functional evidence a user can supply, which outranks the heuristics.
      EVIDENCE = {
        haploinsufficiency: :loss_of_function,
        toxic_gain: :gain_of_function,
        constitutive_activation: :gain_of_function,
        antimorph: :dominant_negative,
        poison_subunit: :dominant_negative,
        neomorph: :gain_of_function
      }.freeze

      # What the classifier concluded, and why.
      Finding = Struct.new(:mechanism, :confidence, :rationale, :inputs, :next_steps,
                           keyword_init: true) do
        # True when the classifier could not decide and a functional assay is needed.
        def uncertain? = mechanism == :uncertain

        # True when the allele's product is lost.
        def loss_of_function? = mechanism == :loss_of_function

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            mechanism: mechanism, confidence: confidence, rationale: rationale,
            inputs: inputs, next_steps: next_steps
          }
        end
      end

      module_function

      # :call-seq:
      #   Mechanism.phrase(consequence) -> string
      #
      # A variant consequence with its article, so the rationale reads as
      # English: "an amino-acid substitution", "a frameshift".
      def phrase(consequence)
        description = CONSEQUENCES.fetch(consequence.to_s.downcase.to_sym) do
          raise UnknownComponentError, "unknown variant consequence #{consequence.inspect}"
        end
        "#{description.start_with?(/[aeiou]/i) ? "an" : "a"} #{description}"
      end

      # :call-seq:
      #   Mechanism.classify(gene:, consequence:, inheritance: :unknown, ...) -> Finding
      #
      # Classifies one variant. +consequence+ is a key of CONSEQUENCES,
      # +inheritance+ one of INHERITANCE, +zygosity+ +:heterozygous+,
      # +:homozygous+ or +:compound_heterozygous+, +evidence+ an array of keys
      # of EVIDENCE, and +last_exon+ true when a truncating variant sits where
      # nonsense-mediated decay will not reach it.
      def classify(gene:, consequence:, inheritance: :unknown, zygosity: nil,
                   evidence: [], last_exon: false)
        consequence = consequence.to_s.downcase.to_sym
        CONSEQUENCES.key?(consequence) or
          raise UnknownComponentError, "unknown variant consequence #{consequence.inspect}"
        inheritance = inheritance.to_s.downcase.to_sym

        inputs = { gene: gene, consequence: consequence, inheritance: inheritance,
                   zygosity: zygosity, evidence: Array(evidence).map(&:to_sym), last_exon: last_exon }
        decide(inputs)
      end

      # Builds the Finding for the normalised inputs of .classify.
      def decide(inputs)
        mechanism, confidence, rationale = from_evidence(inputs) || from_consequence(inputs)
        Finding.new(mechanism: mechanism, confidence: confidence, rationale: rationale,
                    inputs: inputs, next_steps: next_steps_for(mechanism, inputs))
      end

      # Functional evidence, when the user supplied any, decides the mechanism.
      def from_evidence(inputs)
        hit = inputs[:evidence].find { |key| EVIDENCE.key?(key) }
        return nil unless hit

        [EVIDENCE[hit], :high,
         ["Functional evidence for #{hit.to_s.tr("_", " ")} was supplied, which establishes " \
          "#{EVIDENCE[hit].to_s.tr("_", " ")} directly.",
          *consequence_sentence(inputs)]]
      end

      # The heuristics used when no functional evidence is available.
      def from_consequence(inputs)
        consequence = inputs[:consequence]
        rationale = consequence_sentence(inputs)

        case consequence
        when :repeat_expansion then expansion_call(inputs, rationale)
        when :copy_number_gain
          [:gain_of_function, :moderate,
           rationale + ["Extra copies raise the dose of an intact product, which is a gain of function."]]
        when *NULL_CONSEQUENCES then null_call(inputs, rationale)
        when :missense, :in_frame_deletion then missense_call(inputs, rationale)
        when :synonymous, :utr, :promoter
          [:loss_of_function, :low,
           rationale + ["A variant outside the coding sequence usually lowers expression, which is a " \
                        "partial loss of function, but its effect has to be measured."]]
        end
      end

      # A repeat expansion: dominant expansions are toxic, recessive ones silence.
      def expansion_call(inputs, rationale)
        if %i[dominant de_novo].include?(inputs[:inheritance])
          [:gain_of_function, :high,
           rationale + ["A dominantly inherited repeat expansion acts through a toxic RNA or protein " \
                        "species, which is a gain of function."]]
        else
          [:loss_of_function, :moderate,
           rationale + ["A recessive repeat expansion silences the gene it sits in, which is a loss " \
                        "of function."]]
        end
      end

      # A truncating or deleting variant.
      def null_call(inputs, rationale)
        if inputs[:last_exon] && %i[dominant de_novo].include?(inputs[:inheritance])
          [:dominant_negative, :moderate,
           rationale + ["The variant escapes nonsense-mediated decay in the last exon, so a shortened " \
                        "protein is made and can poison the normal one."]]
        elsif %i[dominant de_novo].include?(inputs[:inheritance])
          [:loss_of_function, :high,
           rationale + ["Nonsense-mediated decay removes the transcript, so one working allele is left " \
                        "and the disease is haploinsufficiency."]]
        else
          [:loss_of_function, :high,
           rationale + ["The allele makes no product, and the inheritance pattern is consistent with " \
                        "loss of function."]]
        end
      end

      # A missense or in-frame variant, where the heuristics are weakest.
      def missense_call(inputs, rationale)
        case inputs[:inheritance]
        when :recessive, :x_linked
          [:loss_of_function, :moderate,
           rationale + ["A substitution that causes disease only when both copies are affected acts " \
                        "by reducing or abolishing function."]]
        when :dominant, :de_novo
          [:uncertain, :low,
           rationale + ["A dominant substitution can act by haploinsufficiency, by a toxic gain of " \
                        "function or as a dominant negative, and these cannot be told apart from the " \
                        "variant alone."]]
        else
          [:uncertain, :low,
           rationale + ["Without an inheritance pattern, a substitution does not imply a mechanism."]]
        end
      end

      # The opening sentence of every rationale, describing what was given.
      def consequence_sentence(inputs)
        parts = ["#{inputs[:gene]} carries #{phrase(inputs[:consequence])}"]
        parts << "inherited as #{inputs[:inheritance].to_s.tr("_", " ")}" unless
          inputs[:inheritance] == :unknown
        parts << "#{inputs[:zygosity].to_s.tr("_", " ")} in the patient" if inputs[:zygosity]
        ["#{parts.join(", ")}."]
      end

      # What the user should do next, which matters most when the call is uncertain.
      def next_steps_for(mechanism, inputs)
        steps = []
        if mechanism == :uncertain
          steps << "Run a functional assay (expression of the variant against the wild type, " \
                   "or a rescue experiment) before choosing an editing strategy."
          steps << "Check ClinVar and the gene's constraint metrics for an established mechanism."
        end
        steps << "Confirm the inheritance pattern in the family." if inputs[:inheritance] == :unknown
        steps << "Confirm whether the variant escapes nonsense-mediated decay." if
          NULL_CONSEQUENCES.include?(inputs[:consequence]) && !inputs[:last_exon]
        steps
      end

      private_class_method :decide, :from_evidence, :from_consequence, :expansion_call,
                           :null_call, :missense_call, :consequence_sentence, :next_steps_for
    end
  end
end
