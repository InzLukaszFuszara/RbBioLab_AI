# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"
require_relative "track"

module RbBioLab
  module Epigenome
    # Repeats and transposable elements: half the genome, and the half where a
    # guide looks unique in the sequence and is not.
    #
    # Repeats matter to this application twice over. A protospacer inside a
    # repeat family has hundreds or thousands of near-identical matches, so a
    # scan bounded by a mismatch budget returns a list that is long rather than
    # informative. And an integrated transgene that lands in or beside
    # heterochromatic repeat families is silenced over weeks — the effect the
    # silencing risk of v2.7.0 reads this annotation for.
    module Repeats
      # The families this version describes, keyed by the class RepeatMasker
      # writes. +copies+ are the orders of magnitude usually quoted for the
      # human genome, not a count this application made.
      FAMILIES = {
        "SINE/Alu" => {
          label: "Alu element", copies: "about 1.1 million", span: "about 300 bp",
          editing: "a protospacer inside an Alu matches at a scale no off-target budget " \
                   "can report usefully; move the target window instead of raising the budget.",
          chromatin: "usually accessible at the edges and methylated in the body."
        },
        "LINE/L1" => {
          label: "LINE-1", copies: "about 500,000, a hundred or so still mobile",
          span: "up to 6 kb when full-length",
          editing: "the full-length elements are the ones with intact promoters; a cut " \
                   "there is a cut in a potentially mobile element.",
          chromatin: "H3K9me3 and heavily methylated, which is how they are kept quiet."
        },
        "LTR/ERV" => {
          label: "endogenous retrovirus long terminal repeat", copies: "about 400,000",
          span: "300 bp to 1 kb for a solo LTR",
          editing: "LTRs carry promoter and enhancer activity: an insertion beside one " \
                   "can be driven by it, and a deletion can remove a regulatory element " \
                   "nobody annotated.",
          chromatin: "H3K9me3 in most somatic cells, maintained by KRAB zinc fingers " \
                     "with TRIM28 — the same machinery dCas9-KRAB borrows in v2.3.0."
        },
        "DNA/hAT" => {
          label: "DNA transposon", copies: "about 300,000, none active in humans",
          span: "a few hundred bases to 3 kb",
          editing: "fossil elements: a match here is a mapping problem, not a mobility one.",
          chromatin: "mostly quiescent."
        },
        "Satellite" => {
          label: "satellite repeat", copies: "megabases, at centromeres and in the " \
                                             "short arms of acrocentric chromosomes",
          span: "arrays of megabases",
          editing: "short reads do not map here reliably: an edit in satellite DNA is " \
                   "not measurable by the validation pipelines this application writes.",
          chromatin: "constitutive heterochromatin."
        },
        "Simple_repeat" => {
          label: "simple repeat or microsatellite", copies: "hundreds of thousands",
          span: "tens to hundreds of bases",
          editing: "repeat expansions are the targets of several therapeutic programmes; " \
                   "the length of the array is the measurement, and short-read " \
                   "sequencing is the wrong tool for it.",
          chromatin: "varies; expanded arrays can gain methylation, as at FMR1."
        },
        "Low_complexity" => {
          label: "low-complexity sequence", copies: "common",
          span: "tens of bases",
          editing: "alignment artefacts concentrate here; treat a variant call in a " \
                   "low-complexity stretch with suspicion.",
          chromatin: "varies."
        }
      }.freeze

      # What is said when a design sits inside a repeat.
      MULTIMAPPING_WARNING =
        "The region falls in a repeat family. Two consequences follow, both outside what " \
        "a sequence score shows: a protospacer here has many near-identical matches, so " \
        "an off-target scan bounded by mismatches returns a long list rather than a " \
        "useful one; and short-read validation of an edit here maps ambiguously, so the " \
        "editing rate the pipelines report is less reliable than it looks."

      module_function

      # :call-seq:
      #   Repeats.family(name) -> hash
      #
      # The declaration of one repeat family, by the class RepeatMasker writes.
      def family(name)
        FAMILIES[name.to_s] ||
          raise(UnknownComponentError,
                "unknown repeat family #{name.inspect}; known: #{FAMILIES.keys.join(", ")}")
      end

      # Every family this version describes.
      def families = FAMILIES

      # :call-seq:
      #   Repeats.read(path, cell_type:) -> track
      #
      # Reads a RepeatMasker annotation in BED form, where the name column
      # holds the family.
      def read(path, cell_type:)
        Track.read_bed(path, cell_type: cell_type, assay: :repeats,
                             source: File.basename(path), evidence: :replicated)
      end

      # :call-seq:
      #   Repeats.overlapping(track, chromosome:, start:, stop:, cell_type:) -> array
      #
      # The repeats over a region, each as a claim naming the family and what
      # it means for an edit. The cell type is checked even though a repeat
      # annotation does not depend on it, so that one rule holds everywhere in
      # this module rather than holding with exceptions.
      def overlapping(track, chromosome:, start:, stop:, cell_type:)
        cell = CellType.agree!(track.cell_type, cell_type)
        track.overlapping(chromosome, start, stop).map do |repeat|
          declaration = FAMILIES[repeat.name.to_s]
          statement = if declaration
                        "#{repeat.locus} is a #{declaration[:label]}: #{declaration[:editing]}"
                      else
                        "#{repeat.locus} is annotated as #{repeat.name}. #{MULTIMAPPING_WARNING}"
                      end
          Evidence::Claim.new(statement: statement, level: track.evidence,
                              source: track.source, biosample: cell.label)
        end
      end
    end
  end
end
