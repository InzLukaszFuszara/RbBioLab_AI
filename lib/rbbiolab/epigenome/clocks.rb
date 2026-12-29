# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"

module RbBioLab
  module Epigenome
    # Methylation clocks, reported as what they are.
    #
    # A clock is a regression on the methylation of a few hundred CpGs, fitted
    # to a training population. It produces a number. That number is not an
    # age, not a measure of health, and not a prognosis, and the gap between
    # what the models support and what is sold on top of them is the widest in
    # this whole field: a clock output is the headline number of the
    # direct-to-consumer "biological age" industry.
    #
    # So this module does two things. It reports a clock's output with the
    # clock's own training population, tissue and evidence level attached. And
    # it refuses to call the output an age, whatever the caller asks for.
    #
    #   RbBioLab::Epigenome::Clocks.find(:horvath)[:cpgs]  # => 353
    #
    module Clocks
      # The clocks this version describes. +cpgs+ is the number of sites the
      # published model uses.
      CLOCKS = {
        horvath: {
          label: "Horvath multi-tissue clock", cpgs: 353, year: 2013,
          citation: "Horvath 2013, Genome Biol 14:R115",
          trained_on: "around 8,000 samples from 51 tissues and cell types, mostly of " \
                      "European ancestry",
          output: "a number in years, fitted to chronological age",
          evidence: :replicated,
          limits: "correlates with chronological age across tissues; the residual is " \
                  "what people call acceleration, and its meaning in an individual is " \
                  "not established."
        },
        hannum: {
          label: "Hannum blood clock", cpgs: 71, year: 2013,
          citation: "Hannum et al. 2013, Mol Cell 49:359",
          trained_on: "656 whole-blood samples from adults",
          output: "a number in years, fitted to chronological age in blood",
          evidence: :replicated,
          limits: "blood only; applying it to another tissue is applying it outside its " \
                  "training set."
        },
        phenoage: {
          label: "PhenoAge", cpgs: 513, year: 2018,
          citation: "Levine et al. 2018, Aging 10:573",
          trained_on: "NHANES participants, fitted to a composite of nine clinical measures",
          output: "a number in years, fitted to a clinical composite rather than to age",
          evidence: :replicated,
          limits: "predicts mortality at population level better than the first-generation " \
                  "clocks. A population-level association is not an individual prediction."
        },
        grimage: {
          label: "GrimAge", cpgs: 1_030, year: 2019,
          citation: "Lu et al. 2019, Aging 11:303",
          trained_on: "Framingham Heart Study offspring cohort",
          output: "a number in years, built from DNA-methylation surrogates of plasma " \
                  "proteins and smoking pack-years",
          evidence: :replicated,
          limits: "the strongest published association with mortality, and the one most " \
                  "often quoted in marketing. Its licence is held by UCLA: the " \
                  "coefficients are not ours to redistribute."
        },
        dunedin_pace: {
          label: "DunedinPACE", cpgs: 173, year: 2022,
          citation: "Belsky et al. 2022, eLife 11:e73420",
          trained_on: "the Dunedin 1972-73 birth cohort, one year of ageing per year " \
                      "of chronological time as the reference",
          output: "a rate: 1.0 is one year of ageing per calendar year",
          evidence: :published_once,
          limits: "a rate rather than an age, which is a different quantity from the " \
                  "other four; derived from one birth cohort of one country."
        }
      }.freeze

      # What is printed with every clock output, without exception. The
      # application reports what the model returned, and names what the number
      # is not.
      NOT_AN_AGE =
        "This is a clock's output, not a biological age. The model is a regression on " \
        "the methylation of a few hundred CpGs, fitted to its training population. " \
        "RbBioLab AI does not interpret it as a biological age, a state of health, a " \
        "prognosis or a measure of how an intervention is working, and no part of this " \
        "application turns it into advice for a person."

      # What is said when someone asks for the number as an age.
      REFUSAL =
        "RbBioLab AI does not report a methylation clock as a biological age. The number " \
        "is the model's output and is reported as such, with the clock's training " \
        "population and evidence level beside it."

      # A clock's output, with everything that has to travel with it.
      Reading = Struct.new(:clock, :value, :claims, keyword_init: true) do
        # The clock's declaration.
        def declaration = CLOCKS.fetch(clock)

        # The lines a report prints.
        def lines
          ["clock:     #{declaration[:label]} (#{declaration[:cpgs]} CpGs, #{declaration[:year]})",
           "output:    #{format("%.2f", value)} — #{declaration[:output]}",
           "trained on: #{declaration[:trained_on]}",
           "citation:  #{declaration[:citation]}"] + claims.map { |claim| "  - #{claim}" }
        end

        # The reading as data, for +--json+.
        def to_h
          { clock: clock, value: value, output: declaration[:output],
            trained_on: declaration[:trained_on], citation: declaration[:citation],
            claims: claims.map(&:to_h) }
        end
      end

      module_function

      # :call-seq:
      #   Clocks.find(name) -> hash
      #
      # The declaration of one clock.
      def find(name)
        CLOCKS[name.to_s.downcase.to_sym] ||
          raise(UnknownComponentError,
                "unknown methylation clock #{name.inspect}; known: #{names.join(", ")}")
      end

      # The names of every clock this version describes.
      def names = CLOCKS.keys

      # Every clock, as declared.
      def all = CLOCKS

      # :call-seq:
      #   Clocks.report(name, value) -> reading
      #
      # A clock's output, as this application reports it: the number the user's
      # own pipeline produced, the clock's training population and citation,
      # its evidence level, its limits, and NOT_AN_AGE. The value is the
      # caller's measurement — nothing here computes a clock, because that
      # needs the model's coefficients, and GrimAge's in particular are not
      # ours to ship.
      def report(name, value)
        clock = find(name)
        key = name.to_s.downcase.to_sym
        claims = [
          Evidence.claim(clock[:limits], clock[:evidence], source: clock[:citation]),
          Evidence.claim(NOT_AN_AGE, :replicated, source: clock[:citation])
        ]
        Reading.new(clock: key, value: Float(value), claims: claims)
      end

      # :call-seq:
      #   Clocks.refuse_age! -> no return
      #
      # Raises. Anything that would present a clock's output as a biological
      # age goes through here, so the refusal is one sentence in one place.
      def refuse_age!
        raise SafetyRefusal, REFUSAL
      end
    end
  end
end
