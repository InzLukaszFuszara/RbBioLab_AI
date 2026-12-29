# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"

module RbBioLab
  module Epigenome
    # The effector domains that a nuclease-dead Cas protein carries when the
    # point is to change how much of a gene is made rather than to change the
    # gene.
    #
    # Every entry says **what it was shown to do and in what system**, because
    # that is the part a catalogue normally loses: a repressor that silenced a
    # reporter in HEK293 and one that silenced an endogenous gene in primary T
    # cells are not interchangeable, and the difference is invisible once both
    # are listed as "repressor".
    #
    #   RbBioLab::Epigenome::Effectors[:"ZIM3-KRAB"].shown
    #   # => "silenced endogenous genes more deeply and more uniformly than the
    #   #     KRAB of KOX1, in a direct comparison of KRAB domains"
    #
    # What this catalogue will not do: it will not promise a fold-change. A
    # fold-change is a property of a locus in a cell type with a delivery dose,
    # not of a protein domain, and a number here would be read as a prediction.
    module Effectors
      # Said on every answer that involves one of these effectors. The absence
      # of a double-strand break removes one class of harm, not the category.
      NO_BREAK_IS_NOT_NO_RISK =
        "No double-strand break is made, so indels, translocations and that class of " \
        "genotoxicity are not the risk here. That is a different risk profile, not the " \
        "absence of risk: off-target binding still happens, the effector acts wherever " \
        "dCas9 lands, silencing can spread to a neighbouring gene, and a durable mark can " \
        "outlast the effector."

      # Said wherever an effect size would otherwise be expected.
      NO_FOLD_CHANGE =
        "No fold-change is predicted. How far expression moves depends on the locus, the " \
        "cell type, the chromatin it is in and how much effector reaches the nucleus, and " \
        "none of those are in this catalogue."

      # One effector domain.
      #
      # +window+ and +optimum+ are distances from the transcription start site
      # along the gene's own direction of transcription: negative upstream,
      # positive downstream.
      Effector = Struct.new(:name, :mode, :fusion, :window, :optimum, :shown, :system,
                            :evidence, :cargo, :reversible, :distal, :citation, :note,
                            keyword_init: true) do
        # True when the effect fades once the effector is gone.
        def reversible? = !!reversible

        # True when the domain has been shown to work from a distal enhancer,
        # not only from a promoter.
        def distal? = !!distal

        # The catalogue entry as a claim carrying its evidence level.
        def claim
          Evidence.claim("#{name}: #{shown}", evidence, source: citation, biosample: system)
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, mode: mode, fusion: fusion, window: [window.first, window.last],
            optimum: [optimum.first, optimum.last], shown: shown, system: system,
            evidence: evidence, cargo: cargo, reversible: reversible?, distal: distal?,
            citation: citation, note: note }
        end
      end

      # The repressors this version designs for.
      REPRESSORS = {
        "dCas9-KRAB": Effector.new(
          name: :"dCas9-KRAB", mode: :repression, fusion: "dCas9–KRAB (KOX1)",
          window: -50..300, optimum: 0..150,
          shown: "repressed a reporter and endogenous genes when targeted over the " \
                 "transcription start site, with the effect falling off sharply away from it",
          system: "HEK293 and K562, transfection and lentiviral dCas9",
          evidence: :replicated, cargo: 75, reversible: true, distal: false,
          citation: "Gilbert et al. 2013, Cell 154:442",
          note: "The default CRISPRi effector, and the one most other domains are compared to."
        ),
        "KRAB-MeCP2": Effector.new(
          name: :"KRAB-MeCP2", mode: :repression, fusion: "dCas9–KRAB–MeCP2",
          window: -50..300, optimum: 0..150,
          shown: "repressed more deeply than KRAB alone across a panel of genes, and " \
                 "worked with a single guide where KRAB needed several",
          system: "HEK293T and N2a, plasmid and lentivirus",
          evidence: :published_once, cargo: 561, reversible: true, distal: false,
          citation: "Yeo et al. 2018, Nat Methods 15:611",
          note: "The deeper repression costs cargo: MeCP2 adds roughly 1.5 kb, which " \
                "matters for an AAV."
        ),
        "ZIM3-KRAB": Effector.new(
          name: :"ZIM3-KRAB", mode: :repression, fusion: "dCas9–KRAB (ZNF472/ZIM3)",
          window: -50..300, optimum: 0..150,
          shown: "silenced endogenous genes more deeply and more uniformly than the KRAB " \
                 "of KOX1, in a direct comparison of KRAB domains and then in a " \
                 "genome-scale screen",
          system: "HEK293T reporter screen, then K562 and RPE1 CRISPRi screens",
          evidence: :replicated, cargo: 75, reversible: true, distal: false,
          citation: "Alerasool et al. 2020, Nat Methods 17:1093; Replogle et al. 2022, Cell 185:2559",
          note: "The current default for a screen: same cargo as KOX1-KRAB, better knockdown."
        ),
        SID: Effector.new(
          name: :SID, mode: :repression, fusion: "dCas9–SID4X (mSin3 interaction domain)",
          window: -50..300, optimum: 0..150,
          shown: "repressed transcription as a TALE and then a dCas9 fusion, less deeply " \
                 "than KRAB at most loci tested",
          system: "HEK293 reporter and endogenous promoters",
          evidence: :published_once, cargo: 144, reversible: true, distal: false,
          citation: "Konermann et al. 2013, Nature 500:472",
          note: "Worth trying where KRAB spreads further than wanted; it recruits a " \
                "different corepressor complex."
        )
      }.freeze

      # The activators this version designs for.
      ACTIVATORS = {
        VP64: Effector.new(
          name: :VP64, mode: :activation, fusion: "dCas9–VP64",
          window: -400..-1, optimum: -200..-50,
          shown: "raised expression of endogenous genes from a promoter-proximal guide, " \
                 "weakly from one guide and more with several tiled",
          system: "HEK293T and several human lines, plasmid dCas9",
          evidence: :replicated, cargo: 200, reversible: true, distal: false,
          citation: "Maeder et al. 2013, Nat Methods 10:977; Perez-Pinera et al. 2013, Nat Methods 10:973",
          note: "The weakest of the activators here, and the smallest; a tiling panel is " \
                "not optional with VP64."
        ),
        VPR: Effector.new(
          name: :VPR, mode: :activation, fusion: "dCas9–VP64–p65–Rta",
          window: -400..-1, optimum: -200..-50,
          shown: "activated endogenous genes more strongly than VP64 at every gene in the " \
                 "comparison, including from a single guide",
          system: "HEK293T, and in neurons and iPSCs in the same report",
          evidence: :replicated, cargo: 1721, reversible: true, distal: false,
          citation: "Chavez et al. 2015, Nat Methods 12:326",
          note: "The usual first choice for activation; the cargo rules out a single AAV."
        ),
        SAM: Effector.new(
          name: :SAM, mode: :activation, fusion: "dCas9–VP64 with MS2–p65–HSF1 on the sgRNA",
          window: -400..-1, optimum: -200..-50,
          shown: "activated genes strongly from one guide, and was used for a genome-scale " \
                 "gain-of-function screen",
          system: "HEK293T, then a melanoma line for the screen",
          evidence: :replicated, cargo: 1200, reversible: true, distal: false,
          citation: "Konermann et al. 2015, Nature 517:583",
          note: "Needs the MS2 aptamer scaffold as well as the fusion: an ordinary sgRNA " \
                "will not work with SAM."
        ),
        SunTag: Effector.new(
          name: :SunTag, mode: :activation, fusion: "dCas9–GCN4 array with scFv–VP64",
          window: -400..-1, optimum: -200..-50,
          shown: "recruited many copies of VP64 to one site and activated endogenous genes " \
                 "strongly, as a two-component system",
          system: "K562 and HEK293, lentiviral",
          evidence: :replicated, cargo: 1500, reversible: true, distal: false,
          citation: "Tanenbaum et al. 2014, Cell 159:635",
          note: "Two constructs to deliver and a copy-number to tune, in exchange for " \
                "amplification at the site."
        ),
        p300: Effector.new(
          name: :p300, mode: :activation, fusion: "dCas9–p300 core (HAT domain)",
          window: -2_000..500, optimum: -1_000..-100,
          shown: "acetylated H3K27 at the targeted site and activated the gene from " \
                 "distal enhancers as well as promoters, which VP64 did poorly",
          system: "HEK293T, endogenous IL1RN, MYOD and OCT4 loci and their enhancers",
          evidence: :replicated, cargo: 1_057, reversible: true, distal: true,
          citation: "Hilton et al. 2015, Nat Biotechnol 33:510",
          note: "The one activator to reach for when the promoter is not the lever: it " \
                "writes a mark rather than recruiting the machinery directly."
        )
      }.freeze

      # Every effector, by name.
      REGISTRY = REPRESSORS.merge(ACTIVATORS).freeze

      module_function

      # Names of every registered effector.
      def names = REGISTRY.keys

      # :call-seq:
      #   Effectors[name] -> Effector
      #
      # Looks up an effector by name. Raises UnknownComponentError otherwise.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown effector #{name.inspect}; known: #{names.join(", ")}"
        end
      end

      # The effectors of one mode: +:repression+ or +:activation+.
      def for_mode(mode)
        REGISTRY.each_value.select { |effector| effector.mode == mode.to_sym }
      end

      # The effectors shown to work from a distal enhancer.
      def distal = REGISTRY.each_value.select(&:distal?)

      # :call-seq:
      #   Effectors.fits?(name, element) -> true or false
      #
      # Whether an effector can be aimed at an element of this kind. Only the
      # domains shown to work at a distance are offered for an enhancer.
      def fits?(name, element)
        effector = self[name]
        return true unless %i[enhancer distal silencer].include?(element.to_sym)

        effector.mode == :repression || effector.distal?
      end
    end
  end
end
