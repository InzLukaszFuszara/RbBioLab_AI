# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../consequence"

module RbBioLab
  module Consequence
    # What survives a truncation, and whether what survives is dangerous.
    #
    # This is the case where a good knockout score is the wrong answer. A
    # frameshift two thirds of the way along a gene can leave a protein that
    # still carries its oligomerisation domain and its DNA-binding domain but
    # has lost the catalytic one. Such a product joins the complex, occupies the
    # site and does nothing — a dominant-negative, which is worse than the
    # heterozygous loss the edit was meant to create.
    #
    # The answer is a classification with the features behind it, never a
    # probability. Whether a given truncated protein poisons its complex is a
    # laboratory result.
    module Truncation
      # The domain roles this module reasons about, and what losing or keeping
      # each one means.
      ROLES = {
        catalytic: { keeping: "the activity is retained",
                     losing: "the activity is lost, which is usually the point of the edit" },
        binding: { keeping: "the product still binds its target, which is how a truncated " \
                            "protein occupies a site without working",
                   losing: "the product no longer binds, so it is unlikely to interfere" },
        oligomerisation: { keeping: "the product still joins the complex, which is the clearest " \
                                    "route to a dominant-negative effect",
                           losing: "the product cannot join the complex, so a wild-type " \
                                   "subunit is not dragged down with it" },
        targeting: { keeping: "the product still reaches its compartment",
                     losing: "the product is made but does not reach where it acts, which can " \
                             "look like a clean loss of function" },
        transactivation: { keeping: "the product can still recruit the machinery",
                           losing: "the product binds without activating, the classic " \
                                   "dominant-negative transcription factor" }
      }.freeze

      # The combination that puts a dominant-negative in play.
      DOMINANT_NEGATIVE = %i[oligomerisation binding].freeze

      # Said on every answer.
      INTERFERENCE_IS_MEASURED =
        "Whether a truncated product interferes with the wild-type allele is measured, not " \
        "predicted. This answer names the features that put a dominant-negative in play — a " \
        "surviving oligomerisation or binding domain with the catalytic domain gone — so that " \
        "the experiment is designed to look for it. A knockout assay that reads total protein " \
        "will not see it."

      # One domain, and what became of it.
      Fate = Struct.new(:name, :role, :from, :to, :fate, :meaning, keyword_init: true) do
        # True when the domain is wholly inside the surviving product.
        def kept? = fate == :kept

        # Hash form for reports and the windows.
        def to_h
          { name: name, role: role, from: from, to: to, fate: fate, meaning: meaning }
        end
      end

      # What a truncation came to.
      Report = Struct.new(:residues, :kept, :lost, :partial, :dominant_negative, :claims,
                          :warnings, :advice, keyword_init: true) do
        # True when the surviving product carries the features that put
        # interference in play.
        def dominant_negative? = dominant_negative

        # Every domain, in order along the protein.
        def domains = (kept + partial + lost).sort_by(&:from)

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { residues: residues, domains: domains.map(&:to_h),
            dominant_negative: dominant_negative, claims: claims.map(&:to_h),
            warnings: warnings, advice: advice }
        end
      end

      module_function

      # :call-seq:
      #   Truncation.assess(residues, domains:) -> Report
      #
      # What a protein of +residues+ residues keeps of its annotated +domains+.
      # Each domain is a Hash with +:name+, +:role+ (one of ROLES), +:from+ and
      # +:to+ in residue numbers, as a UniProt feature table gives them.
      def assess(residues, domains:)
        raise ValidationError, "a truncation needs a length" unless residues.to_i.positive?

        fates = Array(domains).map { |domain| fate_of(domain, residues.to_i) }
        kept = fates.select { |fate| fate.fate == :kept }
        partial = fates.select { |fate| fate.fate == :partial }
        lost = fates.select { |fate| fate.fate == :lost }
        build(residues.to_i, kept, partial, lost)
      end

      # The roles this module reasons about.
      def roles = ROLES.keys

      # One domain's fate.
      def fate_of(domain, residues)
        role = domain[:role].to_s.to_sym
        unless ROLES.key?(role)
          raise UnknownComponentError,
                "unknown domain role #{role.inspect}; known: #{roles.join(", ")}"
        end

        fate = if domain[:to].to_i <= residues then :kept
               elsif domain[:from].to_i <= residues then :partial
               else :lost
               end
        Fate.new(name: domain[:name].to_s, role: role, from: domain[:from].to_i,
                 to: domain[:to].to_i, fate: fate, meaning: meaning_for(role, fate))
      end

      # What this fate means for this role.
      def meaning_for(role, fate)
        case fate
        when :kept then ROLES.dig(role, :keeping)
        when :lost then ROLES.dig(role, :losing)
        else "the domain is cut through, so it is present but incomplete: treat it as lost " \
             "for activity and as possibly intact for binding until it is tested"
        end
      end

      # The report itself.
      def build(residues, kept, partial, lost)
        roles_kept = kept.map(&:role)
        interferes = DOMINANT_NEGATIVE.any? { |role| roles_kept.include?(role) } &&
                     (lost + partial).map(&:role).include?(:catalytic)
        Report.new(residues: residues, kept: kept, lost: lost, partial: partial,
                   dominant_negative: interferes,
                   claims: [Evidence.claim("#{kept.length} domain(s) survive a product of " \
                                           "#{residues} residues", :measured_here,
                                           source: "the domain table given")],
                   warnings: warnings_for(interferes, kept, partial),
                   advice: advice_for(interferes, kept))
      end

      # Everything the designer has to be told.
      def warnings_for(interferes, kept, partial)
        warnings = [INTERFERENCE_IS_MEASURED]
        if interferes
          surviving = kept.select { |fate| DOMINANT_NEGATIVE.include?(fate.role) }.map(&:name)
          warnings << "The product keeps #{surviving.join(" and ")} while the catalytic domain " \
                      "is gone. That is the arrangement a dominant-negative needs, so a good " \
                      "knockout score may be the wrong answer here: consider an edit that " \
                      "removes the whole product instead of shortening it."
        end
        unless partial.empty?
          warnings << "#{partial.length} domain(s) are cut through rather than kept or lost: " \
                      "#{partial.map(&:name).join(", ")}. A part-domain's behaviour is not " \
                      "something a boundary table can answer."
        end
        warnings
      end

      # What to do next.
      def advice_for(interferes, kept)
        advice = ["Check the product's size on a blot: a truncated band is the first evidence " \
                  "that the transcript escaped decay."]
        if interferes
          advice << "Test the wild-type allele's function in the edited cells, not only the " \
                    "edited allele's: interference shows up as a loss the heterozygote should " \
                    "not have."
          advice << "An edit earlier in the coding sequence, or one that removes the exon " \
                    "carrying #{kept.map(&:name).first}, avoids the surviving product " \
                    "altogether."
        end
        advice
      end

      private_class_method :build, :warnings_for, :advice_for, :meaning_for
    end
  end
end
