# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"

module RbBioLab
  module Epigenome
    # The effectors that write or erase a mark rather than recruit the
    # transcription machinery: methyltransferases, demethylases, histone
    # modifiers, and the hit-and-run systems whose point is that the effect
    # outlasts the exposure.
    #
    # These are a different kind of design from a repressor or an activator,
    # and the difference is durability. A KRAB fusion holds a gene down while
    # it is present; CRISPRoff writes methylation that survives the effector
    # and many cell divisions. That is the property people want and the one
    # that carries the most risk, so it is a declared field here and a declared
    # choice in a plan.
    #
    #   RbBioLab::Epigenome::Writers[:CRISPRoff].durability   # => :heritable
    #   RbBioLab::Epigenome::Writers[:CRISPRoff].spread       # => 600
    #
    # What this module will not do. It will not call a silencing permanent: the
    # published durability is weeks to months of culture, which is a measured
    # interval and not a promise about a cell in a body. And it will not report
    # a heritable epigenetic effect in anyone's offspring as a prediction —
    # transgenerational claims in humans are carried at the +contested+ level,
    # the germline separation stands whole, and nothing here designs around it.
    module Writers
      # Said wherever durability is reported.
      NOT_PERMANENT =
        "Durability is reported as the interval it was measured over, not as permanence. A " \
        "silencing that held for the length of a culture experiment has been shown to hold " \
        "for that long in those cells; nothing here says it holds for the life of a cell in " \
        "a body, and reactivation is reported where it was looked for."

      # Said wherever heritability through cell division comes up, so that it is
      # never read as heritability between people.
      MITOTIC_NOT_MEIOTIC =
        "Heritable here means through cell division in the cells treated — mitotic. It does " \
        "not mean inherited by anyone's children. Transgenerational epigenetic inheritance in " \
        "humans is contested, this application makes no prediction about it, and the germline " \
        "refusal is not reduced by any of it."

      # One writer or eraser.
      #
      # +spread+ is the distance from the binding site over which the mark was
      # reported to be laid down, in bases. +durability+ is one of
      # +:reversible+ (fades with the effector), +:durable+ (outlasts it for the
      # measured interval) or +:heritable+ (survived cell division in the
      # report).
      Writer = Struct.new(:name, :action, :mark, :fusion, :spread, :durability, :measured_for,
                          :shown, :system, :evidence, :reactivation, :citation, :note,
                          keyword_init: true) do
        # True when the effect was reported to survive cell division.
        def heritable? = durability == :heritable

        # True when the effect fades once the effector is gone.
        def reversible? = durability == :reversible

        # The entry as a claim carrying its evidence level.
        def claim
          Evidence.claim("#{name}: #{shown}", evidence, source: citation, biosample: system)
        end

        # What has to be said about this writer's durability, in words.
        def durability_note
          measured = measured_for ? " Measured over #{measured_for}." : ""
          heritable = heritable? ? " #{MITOTIC_NOT_MEIOTIC}" : ""
          "#{name} is #{durability}.#{measured}#{heritable} #{NOT_PERMANENT}"
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, action: action, mark: mark, fusion: fusion, spread: spread,
            durability: durability, measured_for: measured_for, shown: shown,
            system: system, evidence: evidence, reactivation: reactivation,
            citation: citation, note: note }.compact
        end
      end

      # The writers and erasers this version designs for.
      REGISTRY = {
        "DNMT3A-3L": Writer.new(
          name: :"DNMT3A-3L", action: :methylate, mark: "5mC at CpG",
          fusion: "dCas9–DNMT3A catalytic domain with the DNMT3L interaction domain",
          spread: 400, durability: :durable, measured_for: "days to weeks in culture",
          shown: "methylated CpGs around the targeted site and reduced expression, more " \
                 "completely than the DNMT3A domain alone",
          system: "HEK293 and HeLa, plasmid dCas9", evidence: :replicated,
          reactivation: "partial remethylation decay reported over passages",
          citation: "Stepper et al. 2017, Nucleic Acids Res 45:1703",
          note: "The 3L domain is what makes this worth using over DNMT3A alone; check the " \
                "CpG density of the target before designing it."
        ),
        CRISPRoff: Writer.new(
          name: :CRISPRoff, action: :methylate, mark: "5mC at CpG with H3K9me3",
          fusion: "dCas9–ZNF10 KRAB–DNMT3A–DNMT3L, delivered transiently",
          spread: 600, durability: :heritable,
          measured_for: "up to roughly 450 cell divisions in the original report",
          shown: "silenced genes after one transient exposure, and the silencing was " \
                 "inherited through cell division and reversible with a TET1 fusion",
          system: "HEK293T and iPSC-derived neurons", evidence: :published_once,
          reactivation: "reversed on purpose by CRISPRon in the same report",
          citation: "Nuñez et al. 2021, Cell 184:2503",
          note: "The point of this system is that the effector is gone and the effect is " \
                "not. Design the reversal before running the silencing."
        ),
        CRISPRon: Writer.new(
          name: :CRISPRon, action: :demethylate, mark: "CpG demethylation",
          fusion: "dCas9–TET1 catalytic domain, delivered transiently",
          spread: 600, durability: :durable, measured_for: "weeks in culture",
          shown: "reactivated genes silenced by CRISPRoff, and demethylated the CpGs that " \
                 "had been written",
          system: "HEK293T", evidence: :published_once, reactivation: nil,
          citation: "Nuñez et al. 2021, Cell 184:2503",
          note: "The counterpart to CRISPRoff, and the reason a CRISPRoff design should " \
                "name its reversal."
        ),
        "TET1-CD": Writer.new(
          name: :"TET1-CD", action: :demethylate, mark: "CpG demethylation",
          fusion: "dCas9–TET1 catalytic domain",
          spread: 400, durability: :durable, measured_for: "days to weeks in culture",
          shown: "demethylated targeted CpGs and reactivated silenced loci, including an " \
                 "expanded repeat",
          system: "HEK293 and patient-derived iPSCs", evidence: :replicated,
          reactivation: "remethylation reported after the effector is withdrawn",
          citation: "Liu et al. 2016, Cell 167:233",
          note: "For a locus silenced by methylation rather than by chromatin."
        ),
        LSD1: Writer.new(
          name: :LSD1, action: :histone, mark: "H3K4me2 removal, H3K27ac loss",
          fusion: "dCas9–LSD1 (KDM1A)",
          spread: 1_000, durability: :reversible, measured_for: "while the effector is present",
          shown: "silenced enhancers and reduced the expression of the genes they control, " \
                 "where a KRAB fusion at the same enhancers did less",
          system: "mouse embryonic stem cells", evidence: :published_once, reactivation: nil,
          citation: "Kearns et al. 2015, Nat Methods 12:401",
          note: "The enhancer tool of this set: it removes an active mark rather than " \
                "adding a repressive one."
        ),
        HDAC3: Writer.new(
          name: :HDAC3, action: :histone, mark: "H3K27 deacetylation",
          fusion: "dCas9–HDAC3",
          spread: 1_000, durability: :reversible, measured_for: "while the effector is present",
          shown: "reduced acetylation and expression at targeted enhancers, with an effect " \
                 "size smaller than LSD1's in the same kind of experiment",
          system: "HEK293T and mouse cells", evidence: :published_once, reactivation: nil,
          citation: "Kwon et al. 2017, ACS Synth Biol 6:1193",
          note: "Reported effects are modest; worth a comparison arm rather than a first choice."
        ),
        EZH2: Writer.new(
          name: :EZH2, action: :histone, mark: "H3K27me3 (PRC2)",
          fusion: "dCas9–EZH2 catalytic domain, or dCas9 recruiting PRC2",
          spread: 2_000, durability: :durable, measured_for: "days in culture",
          shown: "deposited H3K27me3 over the targeted region and repressed the gene, with " \
                 "the mark spreading further than the binding site",
          system: "HEK293 and mouse cells", evidence: :published_once,
          reactivation: "mark decays once the effector is withdrawn",
          citation: "O'Geen et al. 2017, Nucleic Acids Res 45:9901",
          note: "The widest spread in this set: assume neighbouring promoters are affected " \
                "and measure them."
        )
      }.freeze

      module_function

      # Names of every registered writer.
      def names = REGISTRY.keys

      # :call-seq:
      #   Writers[name] -> Writer
      #
      # Looks one up by name. Raises UnknownComponentError otherwise.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown writer #{name.inspect}; known: #{names.join(", ")}"
        end
      end

      # The writers of one action: +:methylate+, +:demethylate+ or +:histone+.
      def for_action(action)
        REGISTRY.each_value.select { |writer| writer.action == action.to_sym }
      end

      # The writers whose effect was reported to survive cell division.
      def heritable = REGISTRY.each_value.select(&:heritable?)

      # :call-seq:
      #   Writers.spread_around(writer, position) -> Range
      #
      # The positions the mark was reported to reach from a binding site. This
      # is the number that decides whether a neighbouring promoter is inside
      # the intervention, so it is reported rather than assumed to be zero.
      def spread_around(writer, position)
        found = writer.is_a?(Writer) ? writer : self[writer]
        (position - found.spread)..(position + found.spread)
      end

      # :call-seq:
      #   Writers.durability_choice(writer) -> array of String
      #
      # Durability against reversibility, stated as the design choice it is,
      # with what has to be recorded beside it.
      def durability_choice(writer)
        found = writer.is_a?(Writer) ? writer : self[writer]
        lines = [found.durability_note]
        lines << if found.heritable?
                   "This is the durable choice. Record the dose and the exposure, plan the " \
                     "reversal before running it, and measure reactivation over passages " \
                     "rather than assuming either that it holds or that it fades."
                 elsif found.reversible?
                   "This is the reversible choice. The gene returns when the effector goes, " \
                     "so the experiment has to keep the effector present and say for how long."
                 else
                   "Between the two: the effect outlasts the effector for the measured " \
                     "interval and then decays. Measure the decay rather than taking either " \
                     "end of it."
                 end
        lines << "Reactivation reported: #{found.reactivation}." if found.reactivation
        lines
      end
    end
  end
end
