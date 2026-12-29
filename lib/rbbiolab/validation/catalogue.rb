# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../validation"

module RbBioLab
  module Validation
    # The assays, with what each one settles and what it does not.
    #
    # The "cannot" column is the reason this catalogue exists. An assay list
    # that says only what each method measures invites the commonest mistake in
    # a validation plan: running the assay that was easiest to get working and
    # reading its silence as an answer to the question it never addressed.
    module Catalogue
      # One assay.
      Assay = Struct.new(:name, :family, :label, :measures, :material, :settles, :cannot,
                         :citation, :note, keyword_init: true) do
        # What can be said about this assay, with its level.
        def claim
          Evidence.claim("#{label} measures #{measures}", :replicated, source: citation)
        end

        # Hash form for reports, the command line and the windows.
        def to_h
          { name: name, family: family, label: label, measures: measures, material: material,
            settles: settles, cannot: cannot, citation: citation, note: note }.compact
        end
      end

      # The assays this version catalogues.
      REGISTRY = {
        atac: Assay.new(
          name: :atac, family: :epigenetic, label: "ATAC-seq",
          measures: "chromatin accessibility, genome-wide",
          material: "50,000 cells for the standard protocol; Omni-ATAC works with fewer",
          settles: "whether a region is open in these cells, and whether an edit changed that",
          cannot: "which factor is bound: an open region is open to everything, and a " \
                  "footprint is an inference, not an identification",
          citation: "Buenrostro et al. 2013, Nat Methods 10:1213"
        ),
        scatac: Assay.new(
          name: :scatac, family: :single_cell, label: "single-cell ATAC-seq",
          measures: "accessibility per cell",
          material: "thousands of cells, each read very sparsely",
          settles: "whether a population is one state or several, which a bulk mean hides",
          cannot: "the accessibility of one cell at one locus: the data are too sparse per " \
                  "cell for that, and are read as clusters rather than as cells",
          citation: "Buenrostro et al. 2015, Nature 523:486"
        ),
        cut_and_run: Assay.new(
          name: :cut_and_run, family: :epigenetic, label: "CUT&RUN",
          measures: "where a protein or a histone mark sits",
          material: "as few as 100 to 1,000 cells, which is what makes primary cells possible",
          settles: "where the antibody's target was, with far less background than ChIP-seq",
          cannot: "anything the antibody does not see: the result is a statement about the " \
                  "antibody as much as about the protein",
          citation: "Skene and Henikoff 2017, eLife 6:e21856"
        ),
        cut_and_tag: Assay.new(
          name: :cut_and_tag, family: :epigenetic, label: "CUT&Tag",
          measures: "where a protein or a mark sits, with tagmentation in place of digestion",
          material: "a few thousand cells, and it runs on single cells",
          settles: "the same question as CUT&RUN with a simpler library preparation",
          cannot: "give the quantitative comparison between conditions that a spike-in " \
                  "normalisation would: without a spike-in the signal is relative",
          citation: "Kaya-Okur et al. 2019, Nat Commun 10:1930"
        ),
        dcas9_chip: Assay.new(
          name: :dcas9_chip, family: :epigenetic, label: "ChIP-seq against dCas9",
          measures: "where the effector actually bound, off-target sites included",
          material: "ten million cells or more, since ChIP is the material-hungry one",
          settles: "the direct map of binding, which no prediction replaces — this is the " \
                   "measurement the v2.4.0 binding module says it is not making",
          cannot: "say that binding caused the change in expression: a bound site with no " \
                  "effect and an effect with no bound site are both common",
          citation: "Kuscu et al. 2014, Nat Biotechnol 32:677; O'Geen et al. 2015, " \
                    "Nucleic Acids Res 43:3389"
        ),
        wgbs: Assay.new(
          name: :wgbs, family: :methylation, label: "whole-genome bisulfite sequencing",
          measures: "methylation at nearly every CpG",
          material: "100 ng to 1 µg of DNA, and a lot of sequencing",
          settles: "the methylation of the whole genome, including places nobody thought to " \
                   "look",
          cannot: "distinguish 5mC from 5hmC — bisulfite reads both as methylated — and " \
                  "cannot phase distant CpGs onto one allele",
          citation: "Lister et al. 2009, Nature 462:315"
        ),
        em_seq: Assay.new(
          name: :em_seq, family: :methylation, label: "enzymatic methyl-seq",
          measures: "methylation, without bisulfite's damage to the DNA",
          material: "as little as 10 ng, with better coverage uniformity than WGBS",
          settles: "the same question as WGBS from less material and with less GC bias",
          cannot: "separate 5mC from 5hmC in its standard form either",
          citation: "Vaisvila et al. 2021, Genome Res 31:1280"
        ),
        bisulfite_amplicon: Assay.new(
          name: :bisulfite_amplicon, family: :methylation,
          label: "targeted bisulfite amplicon sequencing",
          measures: "methylation of one locus, deeply",
          material: "nanograms; the cheapest way to watch one region over time",
          settles: "per-read methylation patterns at the locus, which is how a mosaic at that " \
                   "locus becomes visible",
          cannot: "say anything about the rest of the genome, which is where an off-target " \
                  "effect of a methylation writer would be",
          citation: "see the amplicon design of v0.7"
        ),
        hic: Assay.new(
          name: :hic, family: :architecture, label: "Hi-C",
          measures: "contact frequency between all pairs of loci",
          material: "millions of cells and deep sequencing for kilobase resolution",
          settles: "whether a domain boundary moved after an edit",
          cannot: "resolve a single cell's conformation: a contact map is a population " \
                  "average over cells that each have one structure at a time",
          citation: "Lieberman-Aiden et al. 2009, Science 326:289"
        ),
        hichip: Assay.new(
          name: :hichip, family: :architecture, label: "HiChIP",
          measures: "contacts anchored at a protein of interest",
          material: "far less than Hi-C for the same resolution at those anchors",
          settles: "whether the enhancer-promoter contact you care about is there",
          cannot: "see contacts not involving the protein pulled down, which makes a negative " \
                  "result about the antibody again",
          citation: "Mumbach et al. 2016, Nat Methods 13:919"
        ),
        multiome: Assay.new(
          name: :multiome, family: :single_cell, label: "single-cell Multiome (ATAC and RNA)",
          measures: "accessibility and expression from the same cell",
          material: "thousands of nuclei",
          settles: "whether the cells with the edited state are the cells with the changed " \
                   "expression, which two separate assays cannot establish",
          cannot: "give either modality at the depth its own single-assay version would",
          citation: "see the platform's own documentation for the current chemistry"
        ),
        scnmt: Assay.new(
          name: :scnmt, family: :single_cell, label: "scNMT-seq",
          measures: "methylation, accessibility and expression from one cell",
          material: "hundreds of cells, with substantial dropout",
          settles: "the relationship between the three in the same cell rather than across " \
                   "populations",
          cannot: "cover the genome: each cell gives a sparse sample of its own CpGs",
          citation: "Clark et al. 2018, Nat Commun 9:781"
        )
      }.freeze

      # Said on every answer.
      SILENCE_IS_NOT_AN_ANSWER =
        "An assay's silence is not an answer to a question it does not address. Each entry " \
        "here carries what it cannot settle for that reason: a validation plan built from the " \
        "assays that were easiest to get working will answer the questions those assays " \
        "happen to ask, and leave the one that mattered untouched."

      module_function

      # Every assay this version catalogues.
      def all = REGISTRY.values

      # The families it groups them in.
      def families = REGISTRY.each_value.map(&:family).uniq

      # The assays of one family.
      def family(name) = REGISTRY.each_value.select { |assay| assay.family == name.to_sym }

      # One assay by name.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError,
                "unknown assay #{name.inspect}; known: #{REGISTRY.keys.join(", ")}"
        end
      end

      # :call-seq:
      #   Catalogue.plan(question, assays:) -> Hash
      #
      # A set of assays with what they jointly settle and what is left over.
      def plan(question, assays:)
        chosen = Array(assays).map { |name| self[name] }
        raise ValidationError, "a plan needs at least one assay" if chosen.empty?

        { question: question.to_s, assays: chosen.map(&:to_h),
          settles: chosen.map(&:settles),
          left_over: chosen.map(&:cannot),
          claims: chosen.map { |assay| assay.claim.to_h },
          notes: notes_for(chosen) }
      end

      # What the designer has to be told about this plan.
      def notes_for(chosen)
        notes = [SILENCE_IS_NOT_AN_ANSWER]
        if chosen.none? { |assay| assay.family == :single_cell }
          notes << "Every assay here reads a population. A population mean hides a mosaic, " \
                   "and an edited culture is a mosaic until it is shown not to be: half the " \
                   "cells edited twice over looks like all of them edited once."
        end
        if chosen.any? { |assay| assay.family == :methylation } &&
           chosen.none? { |assay| assay.name == :bisulfite_amplicon }
          notes << "No per-read methylation assay is in this plan, so the methylation you get " \
                   "is an average over molecules rather than a pattern on each."
        end
        notes << "Material is usually what decides the plan: CUT&RUN and CUT&Tag exist " \
                 "because ChIP-seq cannot be done on the cell numbers a primary sample gives."
        notes
      end

      private_class_method :notes_for
    end
  end
end
