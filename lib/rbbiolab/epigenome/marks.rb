# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "cell_type"
require_relative "track"

module RbBioLab
  module Epigenome
    # Histone modifications and the chromatin states built from them.
    #
    # Six marks carry most of what a genome-editing question needs: which
    # promoters are on, which enhancers are primed, what is silenced by
    # Polycomb and what sits in constitutive heterochromatin. They are declared
    # here as data, with what each one marks and how wide its domains are,
    # because a 150 bp peak and a 100 kb domain are read differently even when
    # the file format is the same.
    #
    # Nothing here is a prediction. A mark is reported as measured, in the
    # biosample it was measured in, and the interpretation of a combination is
    # named for what it is: a published convention, not a measurement.
    module Marks
      # The marks this version reads.
      MARKS = {
        h3k4me3: {
          label: "H3K4me3", role: :active, marks: "active and poised promoters",
          shape: "sharp peaks of 1–2 kb around the transcription start site",
          editing: "a promoter in H3K4me3 is reachable: dCas9 binds and a nuclease cuts well.",
          evidence: :replicated
        },
        h3k4me1: {
          label: "H3K4me1", role: :primed, marks: "enhancers, primed and active alike",
          shape: "broad, flanking regions of several kb",
          editing: "marks the element but does not say whether it is active; " \
                   "H3K27ac is what separates an active enhancer from a primed one.",
          evidence: :replicated
        },
        h3k27ac: {
          label: "H3K27ac", role: :active, marks: "active promoters and active enhancers",
          shape: "peaks of 1–5 kb, and stretches called super-enhancers",
          editing: "the mark a CRISPRi screen expects to lose when it silences an element.",
          evidence: :replicated
        },
        h3k36me3: {
          label: "H3K36me3", role: :transcribed, marks: "bodies of transcribed genes",
          shape: "broad domains over exons, strongest towards the 3' end",
          editing: "says the gene is transcribed in this cell type, which is the " \
                   "question a knock-down is really asking.",
          evidence: :replicated
        },
        h3k27me3: {
          label: "H3K27me3", role: :repressive, marks: "Polycomb-repressed, developmentally poised loci",
          shape: "domains of tens of kb, often over CpG-island promoters",
          editing: "facultative repression: reachable, and the usual reason a good " \
                   "sequence score gives poor editing.",
          evidence: :replicated
        },
        h3k9me3: {
          label: "H3K9me3", role: :repressive, marks: "constitutive heterochromatin, repeats, ZNF genes",
          shape: "very broad domains, hundreds of kb",
          editing: "the hardest chromatin to edit and the easiest to mistake for a " \
                   "bad guide: expect low efficiency despite a good sequence score.",
          evidence: :replicated
        }
      }.freeze

      # The ChromHMM states of the Roadmap 15-state model, which is the
      # segmentation most public epigenomes ship with. The names are the
      # model's own; the +meaning+ and +editing+ lines are this project's
      # summary of what the state implies for an edit.
      CHROMHMM = {
        "TssA" => { meaning: "active transcription start site", access: :open },
        "TssAFlnk" => { meaning: "flanking an active start site", access: :open },
        "TxFlnk" => { meaning: "transcribed region at a gene's 5' end", access: :open },
        "Tx" => { meaning: "strongly transcribed gene body", access: :open },
        "TxWk" => { meaning: "weakly transcribed gene body", access: :intermediate },
        "EnhG" => { meaning: "enhancer inside a gene body", access: :open },
        "Enh" => { meaning: "enhancer", access: :open },
        "ZNF/Rpts" => { meaning: "zinc-finger genes and repeats", access: :closed },
        "Het" => { meaning: "constitutive heterochromatin", access: :closed },
        "TssBiv" => { meaning: "bivalent start site, poised", access: :intermediate },
        "BivFlnk" => { meaning: "flanking a bivalent start site", access: :intermediate },
        "EnhBiv" => { meaning: "bivalent enhancer", access: :intermediate },
        "ReprPC" => { meaning: "Polycomb-repressed", access: :closed },
        "ReprPCWk" => { meaning: "weakly Polycomb-repressed", access: :intermediate },
        "Quies" => { meaning: "quiescent, no mark detected", access: :unknown }
      }.freeze

      # The conventional chromatin classes, tried in order: the marks a class
      # needs, the marks that rule it out, and the name the literature gives
      # it. A locus matching none of them is reported as its marks rather than
      # forced into a class.
      CLASSES = [
        [%i[h3k4me3 h3k27me3], [], "bivalent: H3K4me3 and H3K27me3 together, a poised promoter"],
        [%i[h3k9me3], [], "constitutive heterochromatin: H3K9me3, the hardest chromatin to edit"],
        [%i[h3k27me3], [], "Polycomb-repressed: H3K27me3 without an active mark"],
        [%i[h3k27ac], [], "active: an accessible enhancer or promoter"],
        [%i[h3k4me3], [], "active: an accessible promoter"],
        [%i[h3k4me1], %i[h3k27ac], "primed enhancer: H3K4me1 without H3K27ac"],
        [%i[h3k36me3], [], "transcribed gene body: H3K36me3"]
      ].freeze

      # What the application says about a locus once the marks over it are
      # known: the class, why, and what it means for an edit.
      Reading = Struct.new(:cell_type, :locus, :state, :marks, :claims, keyword_init: true) do
        # The sentences a report or a window prints, in order.
        def lines
          ["locus:     #{locus}", "cell type: #{cell_type.label}", "state:     #{state}"] +
            claims.map { |claim| "  - #{claim}" }
        end

        # The reading as data, for +--json+.
        def to_h
          { cell_type: cell_type.name, locus: locus, state: state, marks: marks,
            claims: claims.map(&:to_h) }
        end
      end

      module_function

      # :call-seq:
      #   Marks.find(name) -> hash
      #
      # The declaration of one mark, by name, case-insensitively.
      def find(name)
        key = name.to_s.downcase.to_sym
        MARKS[key] || raise(UnknownComponentError,
                            "unknown histone mark #{name.inspect}; known: #{names.join(", ")}")
      end

      # The names of every mark this version reads.
      def names = MARKS.keys

      # The marks whose presence argues the locus is repressed.
      def repressive = MARKS.select { |_, mark| mark[:role] == :repressive }.keys

      # :call-seq:
      #   Marks.state(name) -> hash
      #
      # One ChromHMM state of the 15-state model.
      def state(name)
        CHROMHMM[name.to_s] ||
          raise(UnknownComponentError, "unknown ChromHMM state #{name.inspect}")
      end

      # :call-seq:
      #   Marks.read(tracks, chromosome:, start:, stop:, cell_type:) -> reading
      #
      # What the marks over a region say, in one biosample.
      #
      # +tracks+ are Track objects, each measured for one mark. Every track is
      # checked against +cell_type+ and the query is refused when they
      # disagree, because averaging two cell types produces a chromatin state
      # that exists in neither. The class returned is named from the
      # combination the way the literature names it — active, bivalent,
      # Polycomb-repressed, constitutive heterochromatin or unmarked — and the
      # reason is printed beside it.
      def read(tracks, chromosome:, start:, stop:, cell_type:)
        cell = CellType.require!(cell_type)
        present = {}
        claims = []
        Array(tracks).each do |track|
          CellType.agree!(track.cell_type, cell)
          hits = track.overlapping(chromosome, start, stop)
          next if hits.empty?

          present[track.assay] = hits.length
          claims << track.claim("#{label_for(track.assay)} covers the region (#{hits.length} interval(s))")
        end
        if present.empty?
          claims << Evidence.claim("no mark of the six was detected over the region", :measured_here,
                                   biosample: cell.label)
        end
        Reading.new(cell_type: cell, locus: "#{chromosome}:#{start + 1}-#{stop}",
                    state: classify(present.keys), marks: present, claims: claims)
      end

      # :call-seq:
      #   Marks.classify(marks) -> string
      #
      # The chromatin class a set of marks is named by, with the consequence
      # for an edit. The combinations are the conventional ones; a set that
      # matches none of them is reported as the marks themselves rather than
      # forced into a class.
      def classify(marks)
        found = Array(marks).map { |mark| mark.to_s.downcase.to_sym }
        CLASSES.each do |marks_needed, without, class_name|
          next unless marks_needed.all? { |mark| found.include?(mark) }
          next if without.any? { |mark| found.include?(mark) }

          return class_name
        end
        "unmarked in this biosample: no mark of the six covers the region"
      end

      # The label of a mark, or the assay's own name when it is not one of the
      # six, since a track may carry an assay this table does not declare.
      def label_for(assay)
        MARKS.dig(assay.to_s.downcase.to_sym, :label) || assay.to_s
      end
    end
  end
end
