# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../consequence"

module RbBioLab
  module Consequence
    # Where a cassette lands, and whether it will still be expressed in a year.
    #
    # A knock-in that works in the dish and goes quiet in the animal is the
    # commonest disappointment in this field, and the reasons are known: the
    # integration site, the promoter, and the CpG content of the transgene
    # itself. CAG and CMV are strong and are silenced in vivo; EF1α and the
    # endogenous promoter hold better. A codon-optimised transgene can carry
    # far more CpGs than the gene it replaces, and that is a methylation
    # substrate the original did not have.
    #
    # The answer here is a list of risks with what is known about each, not a
    # probability of silencing. Nobody can give that number for a particular
    # construct in particular cells.
    module Position
      # The integration sites this module reasons about.
      SITES = {
        aavs1: { label: "AAVS1 (PPP1R12C intron 1)", kind: :safe_harbour, risk: :low,
                 note: "an open locus with no known tumour-suppressor nearby; the most used " \
                       "harbour, and expression holds in most cell types",
                 citation: "Smith et al. 2008, Stem Cells 26:496" },
        rosa26: { label: "ROSA26", kind: :safe_harbour, risk: :low,
                  note: "the mouse harbour, with a human orthologous locus; moderate " \
                        "expression that rarely silences",
                  citation: "Zambrowicz et al. 1997, PNAS 94:3789" },
        clybl: { label: "CLYBL intron 2", kind: :safe_harbour, risk: :low,
                 note: "a harbour whose disruption is tolerated; less characterised than AAVS1",
                 citation: "Cerbini et al. 2015, PLoS One 10:e0116032" },
        endogenous: { label: "the gene's own locus", kind: :endogenous, risk: :lowest,
                      note: "expression follows the gene's own regulation, which is the whole " \
                            "point of a knock-in and the reason it is harder",
                      citation: "see the locus's own characterisation" },
        heterochromatin: { label: "a closed region", kind: :closed, risk: :high,
                           note: "a cassette landing in a closed region is silenced, often " \
                                 "within weeks and often without the cells telling you",
                           citation: "see the accessibility track for the region" },
        random: { label: "wherever the vector landed", kind: :unknown, risk: :unknown,
                  note: "a lentiviral or transposon integration is a population of sites, not " \
                        "a site: the expression of a pool says nothing about any one cell",
                  citation: "see the integration-site mapping for your pool" }
      }.freeze

      # The promoters, and what each was observed to do over time.
      PROMOTERS = {
        CAG: { label: "CAG (CMV enhancer, chicken β-actin)", strength: :very_high,
               holds: false,
               note: "very strong in the dish and reliably silenced in vivo over weeks to " \
                     "months, particularly in liver and muscle",
               citation: "Niwa et al. 1991, Gene 108:193; silencing reported widely since" },
        CMV: { label: "CMV immediate-early", strength: :very_high, holds: false,
               note: "the fastest to silence of the common promoters, by methylation of its " \
                     "own CpG-rich sequence",
               citation: "Brooks et al. 2004, J Gene Med 6:395" },
        EF1a: { label: "EF1α (full-length, with its first intron)", strength: :high,
                holds: true,
                note: "holds expression where CAG and CMV do not; the short EF1α core is " \
                      "weaker and less reliable than the full-length version",
                citation: "Qin et al. 2010, PLoS One 5:e10611" },
        PGK: { label: "PGK1", strength: :moderate, holds: true,
               note: "moderate and steady; a sensible choice where strength is not the point",
               citation: "Qin et al. 2010, PLoS One 5:e10611" },
        endogenous: { label: "the locus's own promoter", strength: :native, holds: true,
                      note: "native regulation, native level, and no promoter to silence",
                      citation: "see the locus's own characterisation" }
      }.freeze

      # The elements that protect a cassette, and what each is.
      PROTECTIONS = {
        cHS4: { label: "chicken β-globin HS4 insulator",
                note: "blocks enhancer reach and gives partial protection from position " \
                      "effects; two copies are the usual arrangement and cost 2.4 kb",
                citation: "Chung et al. 1993, Cell 74:505" },
        UCOE: { label: "ubiquitous chromatin opening element",
                note: "a methylation-free CpG island region that keeps a promoter accessible; " \
                      "the A2UCOE fragment is about 1.5 kb",
                citation: "Antoniou et al. 2003, Genomics 82:269" },
        SMAR: { label: "scaffold/matrix attachment region",
                note: "reported to reduce silencing and to raise the share of expressing " \
                      "clones; the effect varies more between constructs than the others",
                citation: "Klehr et al. 1991, Biochemistry 30:1264" }
      }.freeze

      # The CpG count per kilobase above which a transgene is worth reporting as
      # a methylation substrate of its own.
      CPG_DENSE = 60

      # Said on every answer.
      NO_SILENCING_PROBABILITY =
        "No probability of silencing is given here, because nobody can give one for a " \
        "particular construct in particular cells. This is the list of what is known to matter, " \
        "with what was observed for each. The measurement that settles it is expression in your " \
        "own cells over the time the therapy has to work, read per cell rather than as a pool " \
        "average: a pool holding its mean while half the cells go silent looks stable."

      # What a cassette's placement came to.
      Report = Struct.new(:site, :promoter, :cpg_per_kb, :protections, :risks, :claims,
                          :advice, keyword_init: true) do
        # Hash form for reports, +--json+ and the windows.
        def to_h
          { site: site, promoter: promoter, cpg_per_kb: cpg_per_kb, protections: protections,
            risks: risks, claims: claims.map(&:to_h), advice: advice }
        end
      end

      module_function

      # The integration sites this module reasons about.
      def sites = SITES.keys

      # The promoters it reasons about.
      def promoters = PROMOTERS.keys

      # The protective elements it knows.
      def protections = PROTECTIONS.keys

      # :call-seq:
      #   Position.assess(site:, promoter:, cassette: nil, protections: []) -> Report
      #
      # What a cassette at +site+ under +promoter+ is risking. +cassette+ is the
      # transgene's own sequence, where it is known, so that its CpG density is
      # counted rather than assumed.
      def assess(site:, promoter:, cassette: nil, protections: [])
        chosen = SITES.fetch(site.to_sym) do
          raise UnknownComponentError, "unknown site #{site.inspect}; known: #{sites.join(", ")}"
        end
        driver = PROMOTERS.fetch(promoter.to_sym) do
          raise UnknownComponentError,
                "unknown promoter #{promoter.inspect}; known: #{promoters.join(", ")}"
        end
        build(site: site.to_sym, chosen: chosen, driver: driver, cassette: cassette,
              kept: Array(protections))
      end

      # CpG dinucleotides per kilobase of a sequence.
      def cpg_density(sequence)
        bases = sequence.to_s.upcase
        return nil if bases.empty?

        (bases.scan("CG").length * 1_000.0 / bases.length).round(1)
      end

      # The report itself.
      def build(site:, chosen:, driver:, cassette:, kept:)
        density = cassette && cpg_density(cassette)
        Report.new(site: chosen[:label], promoter: driver[:label], cpg_per_kb: density,
                   protections: kept.map { |name| protection_hash(name) },
                   risks: risks_for(chosen, driver, density, kept),
                   claims: [Evidence.claim(chosen[:note], claim_level(chosen),
                                           source: chosen[:citation]),
                            Evidence.claim(driver[:note], :replicated, source: driver[:citation])],
                   advice: advice_for(site, driver, density, kept))
      end

      # How well characterised a site is.
      def claim_level(chosen) = chosen[:risk] == :unknown ? :contested : :replicated

      # One protective element as the report carries it.
      def protection_hash(name)
        element = PROTECTIONS.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown protective element #{name.inspect}"
        end
        { name: name.to_sym, label: element[:label], note: element[:note],
          citation: element[:citation] }
      end

      # The risks this placement carries.
      def risks_for(chosen, driver, density, kept)
        risks = [NO_SILENCING_PROBABILITY, chosen[:note]]
        unless driver[:holds]
          risks << "#{driver[:label]} is strong in the dish and was reported to silence in " \
                   "vivo. Where the therapy has to work for longer than the experiment that " \
                   "chose the promoter, this is the first thing to change."
        end
        if density && density > CPG_DENSE
          risks << "The cassette carries #{density} CpG per kilobase, above the " \
                   "#{CPG_DENSE} this application reports on: a CpG-dense transgene is a " \
                   "methylation substrate the endogenous gene may not have been, and codon " \
                   "optimisation is a common way to acquire one."
        end
        if chosen[:risk] == :high && kept.empty?
          risks << "A closed site with no insulator or opening element is the arrangement most " \
                   "likely to go quiet."
        end
        risks
      end

      # What to do next.
      def advice_for(site, driver, density, kept)
        advice = ["Read expression per cell over time, not as a pool average."]
        advice << "Consider EF1α full-length or the endogenous promoter instead." unless
          driver[:holds]
        if density && density > CPG_DENSE
          advice << "Compare the optimised cassette's CpG content with the native coding " \
                    "sequence before choosing the optimised one: the gain in codon usage may " \
                    "cost more in silencing than it wins in translation."
        end
        if kept.empty? && site != :endogenous
          advice << "A cHS4 or UCOE element costs cargo and is the usual answer to a position " \
                    "effect."
        end
        advice << "Map the integration sites of the pool before reading its expression." if
          site == :random
        advice
      end

      private_class_method :build, :risks_for, :advice_for, :protection_hash, :claim_level
    end
  end
end
