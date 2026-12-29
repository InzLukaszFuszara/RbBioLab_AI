# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../integration"
require_relative "chain"

module RbBioLab
  module Integration
    # Where the levels disagree, and what each disagreement points at.
    #
    # This is what the chain is for. A disagreement between two levels is a
    # finding: it says something definite about decay, translation, protein
    # half-life or the assay itself, and none of it is visible while each level
    # is read on its own. Each rule here writes one sentence a person can act
    # on, and each names what would settle it.
    #
    # What no rule does is decide which measurement is wrong. Two levels that
    # disagree are two measurements, and which one to believe is the user's
    # judgement — the application's job is to say that they disagree and what
    # the disagreement would mean.
    module Disagreement
      # How far apart two levels have to be before it is worth a sentence.
      MATERIAL = 0.3

      # One finding.
      Finding = Struct.new(:name, :levels, :statement, :points_at, :settled_by, :severity,
                           keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h
          { name: name, levels: levels, statement: statement, points_at: points_at,
            settled_by: settled_by, severity: severity }
        end
      end

      # Said on every report.
      A_DISAGREEMENT_IS_A_FINDING =
        "A disagreement between two levels is a finding, not a mistake. It says something " \
        "definite about what happens between them, and that is the reason to measure more " \
        "than one level."

      # Said on every report.
      WHICH_ONE_IS_WRONG_IS_YOURS =
        "Nothing here decides which measurement to believe. Two levels that disagree are two " \
        "measurements; which one is wrong, if either is, is your judgement and usually needs a " \
        "third assay rather than an argument."

      module_function

      # :call-seq:
      #   Disagreement.find(measurements, cell_type:) -> Hash
      #
      # Every disagreement the measurements hold, with what each points at.
      def find(measurements, cell_type:)
        chain = Chain.build(measurements, cell_type: cell_type)
        given = chain[:measured].to_h do |name|
          [name, chain[:levels].find do |level|
            level[:name] == name
          end[:measured]]
        end
        findings = rules.filter_map { |rule| send(rule, given) }
        { cell_type: cell_type.to_s, measured: given,
          findings: findings.map(&:to_h),
          agreeing: findings.empty? && given.length >= 2,
          claims: findings.map { |finding| claim_for(finding, cell_type).to_h },
          notes: notes_for(findings, given) }
      end

      # The rules this version applies.
      def rules
        %i[edited_but_no_protein transcript_but_no_protein repressed_but_no_protein
           protein_but_no_phenotype methylated_but_open chromatin_without_methylation
           protein_without_transcript]
      end

      # Whether a level moved materially, and in which direction.
      def fell?(value) = !value.nil? && value < (1.0 - MATERIAL)

      # Whether a level stayed put.
      def held?(value) = !value.nil? && (value - 1.0).abs <= MATERIAL

      # An edit that happened and a protein that did not move.
      def edited_but_no_protein(given)
        return nil unless given[:intervention] && given[:intervention] > 0.5 &&
                          held?(given[:protein])

        Finding.new(
          name: :edited_but_no_protein, levels: %i[intervention protein], severity: :high,
          statement: "The edit is in most of the molecules and the protein has not moved.",
          points_at: "an allele that escapes decay and still makes a product (v2.7.0), a " \
                     "protein with a long half-life that has not turned over yet, or an assay " \
                     "whose peptides do not cover the edited region (v2.9.0) and would report " \
                     "both forms alike",
          settled_by: "check the peptide coverage first, because it is the cheapest of the " \
                      "three and the one that invalidates the measurement rather than " \
                      "explaining it"
        )
      end

      # A transcript that fell and a protein that did not.
      def transcript_but_no_protein(given)
        return nil unless fell?(given[:transcript]) && held?(given[:protein])

        Finding.new(
          name: :transcript_but_no_protein, levels: %i[transcript protein], severity: :medium,
          statement: "The transcript fell and the protein did not.",
          points_at: "a protein half-life longer than the experiment: the pool present before " \
                     "the edit is still there, and a longer time course would show it going",
          settled_by: "a pulse-SILAC or a later time point; the turnover rate is the question, " \
                      "and it is measured rather than assumed"
        )
      end

      # Chromatin closed, protein unchanged.
      def repressed_but_no_protein(given)
        return nil unless fell?(given[:chromatin]) && held?(given[:protein])

        Finding.new(
          name: :repressed_but_no_protein, levels: %i[chromatin protein], severity: :medium,
          statement: "The locus closed and the protein has not moved.",
          points_at: "the same long half-life, or repression that is real but partial: a " \
                     "closed locus still transcribing at a tenth of its rate can hold a " \
                     "protein level steady",
          settled_by: "measure the transcript, which sits between the two and will say which " \
                      "of them is the surprise"
        )
      end

      # Protein fell, phenotype did not.
      def protein_but_no_phenotype(given)
        return nil unless fell?(given[:protein]) && held?(given[:phenotype])

        Finding.new(
          name: :protein_but_no_phenotype, levels: %i[protein phenotype], severity: :medium,
          statement: "The protein fell and the phenotype did not.",
          points_at: "a threshold: the phenotype may need the protein below a level this " \
                     "experiment did not reach, or the remaining protein may be enough",
          settled_by: "a dose-response across several degrees of knockdown, which is what " \
                      "puts a number on the threshold instead of guessing it"
        )
      end

      # Methylation up, accessibility unchanged.
      def methylated_but_open(given)
        return nil unless given[:methylation] && given[:methylation] > 1.0 + MATERIAL &&
                          held?(given[:chromatin])

        Finding.new(
          name: :methylated_but_open, levels: %i[methylation chromatin], severity: :low,
          statement: "Methylation rose and the locus stayed open.",
          points_at: "methylation outside the region that controls access, or a measurement " \
                     "averaged over molecules where only some are methylated",
          settled_by: "per-read methylation from an amplicon or a long-read run: a mean of " \
                      "half is consistent with every molecule half-methylated and with half " \
                      "the molecules methylated"
        )
      end

      # Chromatin measured without methylation at a CpG-dense target.
      def chromatin_without_methylation(given)
        return nil unless given[:chromatin] && given[:methylation].nil?

        Finding.new(
          name: :chromatin_without_methylation, levels: %i[chromatin methylation],
          severity: :low,
          statement: "Accessibility was measured and methylation was not.",
          points_at: "nothing yet: this is a gap rather than a disagreement, and it is named " \
                     "because the two usually move together and the pair is what makes either " \
                     "interpretable",
          settled_by: "a targeted bisulfite amplicon at the same locus, which is the cheapest " \
                      "measurement in this whole chain"
        )
      end

      # Protein moved with no transcript measurement behind it.
      def protein_without_transcript(given)
        return nil unless given[:protein] && given[:transcript].nil? && given[:intervention]

        Finding.new(
          name: :protein_without_transcript, levels: %i[intervention protein], severity: :low,
          statement: "The chain jumps from the edit to the protein with nothing in between.",
          points_at: "a gap, not a result: whether the change is transcriptional, " \
                     "post-transcriptional or a stability effect cannot be told apart here",
          settled_by: "the transcript level, which is the one measurement that separates the " \
                      "three"
        )
      end

      # What can be said about one finding.
      def claim_for(finding, cell_type)
        Evidence.claim("#{finding.statement} (#{cell_type})", :measured_here,
                       source: "the user's own measurements at " \
                               "#{finding.levels.join(" and ")}")
      end

      # What the reader has to be told.
      def notes_for(findings, given)
        notes = [A_DISAGREEMENT_IS_A_FINDING, WHICH_ONE_IS_WRONG_IS_YOURS]
        if findings.empty? && given.length >= 2
          notes << "The levels measured here agree within #{(MATERIAL * 100).round} %. That is " \
                   "consistent with the chain and is not a demonstration of it: the levels " \
                   "agreeing is what the chain predicts and also what a third thing moving " \
                   "both would produce."
        end
        notes << "Agreement and disagreement are both judged at #{(MATERIAL * 100).round} % " \
                 "here, which is this application's own threshold and not a statistical test. " \
                 "A difference near it is a difference near a line somebody drew."
        notes
      end

      private_class_method :rules, :fell?, :held?, :edited_but_no_protein,
                           :transcript_but_no_protein, :repressed_but_no_protein,
                           :protein_but_no_phenotype, :methylated_but_open,
                           :chromatin_without_methylation, :protein_without_transcript,
                           :claim_for, :notes_for
    end
  end
end
