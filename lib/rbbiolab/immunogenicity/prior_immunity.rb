# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../immunogenicity"

module RbBioLab
  module Immunogenicity
    # What the population has already made antibodies and T cells against,
    # before any dose.
    #
    # The striking thing about these figures is how far apart they are. Two
    # careful studies of pre-existing anti-SpCas9 antibodies in healthy adults
    # report 58 % and 2.5 %. Both are right about what they measured: the
    # assay, the cut-point and the cohort decide the number. So this module
    # never reports "the prevalence" of anything. It reports each study with
    # what it measured and in whom, and leaves the user to see the spread.
    #
    #   RbBioLab::Immunogenicity::PriorImmunity.for(:SpCas9)
    module PriorImmunity
      # Said on every answer.
      PREVALENCE_IS_AN_ASSAY =
        "There is no single prevalence of pre-existing immunity. Studies of the same antigen " \
        "in the same kind of cohort report figures an order of magnitude apart, because the " \
        "assay and the cut-point decide what counts as positive. Every figure here is reported " \
        "with the study that produced it. Where two disagree, that disagreement is the result, " \
        "and screening the patients you intend to treat with the assay you intend to use is the " \
        "only thing that settles it."

      # Said wherever eligibility comes up.
      NOT_AN_ELIGIBILITY_RULE =
        "This is not an eligibility rule and not a clinical judgement. Whether a particular " \
        "titre excludes a particular patient from a particular therapy is a decision for the " \
        "trial's protocol and the treating clinician, and this application does not make it."

      # One published measurement.
      Measurement = Struct.new(:antigen, :measured, :share, :cohort, :assay, :population,
                               :citation, :note, keyword_init: true) do
        # The share as a percentage, as it is written in a report.
        def percent = "#{(share * 100).round(1)} %"

        # What can be said, with its level.
        def claim
          Evidence.claim("#{percent} of #{cohort} #{population} were positive for " \
                         "#{measured} against #{antigen}", :published_once, source: citation)
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { antigen: antigen, measured: measured, share: share, percent: percent,
            cohort: cohort, assay: assay, population: population, citation: citation,
            note: note }
        end
      end

      # The published measurements this version carries. Each one was read from
      # the study's own abstract or results.
      REGISTRY = [
        Measurement.new(
          antigen: :SpCas9, measured: "serum antibodies", share: 0.58, cohort: 125,
          assay: "ELISA against recombinant protein", population: "adult blood donors",
          citation: "Charlesworth et al. 2019, Nat Med 25:249",
          note: "the same study found antigen-reactive T cells in 67 % of 18 donors, counting " \
                "a donor positive only where three of four assays agreed"
        ),
        Measurement.new(
          antigen: :SpCas9, measured: "serum antibodies", share: 0.025, cohort: 200,
          assay: "bridging immunoassay with an immune-inhibition cut point",
          population: "donors in the USA",
          citation: "Simhadri et al. 2018, Mol Ther Methods Clin Dev 10:105",
          note: "1.5 % with the untreated-sample cut point; the twenty-fold disagreement with " \
                "Charlesworth is a property of the assays, not of the populations"
        ),
        Measurement.new(
          antigen: :SaCas9, measured: "serum antibodies", share: 0.78, cohort: 125,
          assay: "ELISA against recombinant protein", population: "adult blood donors",
          citation: "Charlesworth et al. 2019, Nat Med 25:249",
          note: "antigen-reactive T cells in 78 % of 18 donors in the same study"
        ),
        Measurement.new(
          antigen: :SaCas9, measured: "serum antibodies", share: 0.10, cohort: 200,
          assay: "bridging immunoassay with an immune-inhibition cut point",
          population: "donors in the USA",
          citation: "Simhadri et al. 2018, Mol Ther Methods Clin Dev 10:105",
          note: "5 % with the untreated-sample cut point; higher than SpCas9 in both studies, " \
                "which is consistent with the commonness of Staphylococcus aureus exposure"
        ),
        Measurement.new(
          antigen: :AAV1, measured: "neutralising antibodies", share: 0.50, cohort: 226,
          assay: "neutralisation at a 1/20 serum dilution", population: "French blood donors",
          citation: "Boutin et al. 2010, Hum Gene Ther 21:704",
          note: "a lower dilution counts more sera as positive: Mingozzi 2012 at 1/10 reports " \
                "higher figures for the same serotypes"
        ),
        Measurement.new(
          antigen: :AAV2, measured: "neutralising antibodies", share: 0.59, cohort: 226,
          assay: "neutralisation at a 1/20 serum dilution", population: "French blood donors",
          citation: "Boutin et al. 2010, Hum Gene Ther 21:704",
          note: "the most prevalent of the common serotypes, which is why it is rarely the " \
                "choice for a systemic dose"
        ),
        Measurement.new(
          antigen: :AAV5, measured: "neutralising antibodies", share: 0.03, cohort: 226,
          assay: "neutralisation at a 1/20 serum dilution", population: "French blood donors",
          citation: "Boutin et al. 2010, Hum Gene Ther 21:704",
          note: "the lowest in this study, and the serotype whose IgG titres correlate least " \
                "well with neutralisation — an IgG-negative serum can still neutralise"
        ),
        Measurement.new(
          antigen: :AAV5, measured: "neutralising antibodies", share: 0.30, cohort: nil,
          assay: "neutralisation in large international cohorts",
          population: "healthy donors and people with haemophilia B",
          citation: "Klamroth et al. 2019, Mol Ther Methods Clin Dev 14:126",
          note: "ten times the Boutin figure for the same serotype: the cohort and the assay " \
                "are different, and this is the spread a design has to plan around"
        ),
        Measurement.new(
          antigen: :AAV6, measured: "neutralising antibodies", share: 0.37, cohort: 226,
          assay: "neutralisation at a 1/20 serum dilution", population: "French blood donors",
          citation: "Boutin et al. 2010, Hum Gene Ther 21:704", note: nil
        ),
        Measurement.new(
          antigen: :AAV8, measured: "neutralising antibodies", share: 0.19, cohort: 226,
          assay: "neutralisation at a 1/20 serum dilution", population: "French blood donors",
          citation: "Boutin et al. 2010, Hum Gene Ther 21:704",
          note: "Klamroth 2019 reports about 40 % for AAV8 in its cohorts"
        ),
        Measurement.new(
          antigen: :AAV9, measured: "neutralising antibodies", share: 0.33, cohort: 226,
          assay: "neutralisation at a 1/20 serum dilution", population: "French blood donors",
          citation: "Boutin et al. 2010, Hum Gene Ther 21:704", note: nil
        )
      ].freeze

      module_function

      # Every antigen the registry holds.
      def antigens = REGISTRY.map(&:antigen).uniq

      # :call-seq:
      #   PriorImmunity.for(antigen) -> array of Measurement
      #
      # Every published measurement for one antigen. Raises rather than
      # answering an empty list for an antigen nobody measured, because silence
      # reads as "none found".
      def for(antigen)
        found = REGISTRY.select { |entry| entry.antigen == antigen.to_s.to_sym }
        if found.empty?
          raise UnknownComponentError,
                "no published measurement here for #{antigen.inspect}; the register holds " \
                "#{antigens.join(", ")}. A missing antigen means nobody measured it in what " \
                "this version carries, not that nobody is immune to it."
        end

        found
      end

      # Every measurement, or those for one antigen.
      def all(antigen = nil) = antigen.nil? ? REGISTRY : self.for(antigen)

      # :call-seq:
      #   PriorImmunity.spread(antigen) -> Hash
      #
      # The lowest and highest published figure for one antigen, which is the
      # honest summary where the studies disagree.
      def spread(antigen)
        found = self.for(antigen)
        low = found.min_by(&:share)
        high = found.max_by(&:share)
        { antigen: antigen.to_s.to_sym, lowest: low.to_h, highest: high.to_h,
          studies: found.length,
          disagreement: (high.share - low.share).round(3),
          notes: notes_for(low, high) }
      end

      # What the designer has to be told about this spread.
      def notes_for(low, high)
        notes = [PREVALENCE_IS_AN_ASSAY, NOT_AN_ELIGIBILITY_RULE]
        if high.share > (low.share * 3) && low.citation != high.citation
          notes << "The published figures for this antigen differ by more than threefold " \
                   "(#{low.percent} to #{high.percent}). Reporting either one alone would " \
                   "misrepresent what is known."
        end
        notes << "Screening is done with one assay at one cut-point: decide which, and report " \
                 "the figure with it, as these studies do."
        notes
      end

      # What a second dose runs into, which is a different question from the
      # first and has a harder answer.
      def second_dose
        ["A first dose of an AAV raises neutralising antibodies in essentially everyone who " \
         "receives one, so re-dosing with the same serotype is generally not possible and the " \
         "prevalence figures above say nothing about it.",
         "A different serotype is not a clean answer either: cross-neutralisation between " \
         "serotypes is common and is measured per serum, not inferred from the serotype pair.",
         "For a protein delivered as an RNP or as mRNA the question is about the protein's own " \
         "exposure, which is shorter; it is still an exposure, and a second one meets whatever " \
         "the first one raised.",
         NOT_AN_ELIGIBILITY_RULE]
      end

      private_class_method :notes_for
    end
  end
end
