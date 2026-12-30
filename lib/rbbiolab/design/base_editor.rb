# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "nuclease"
require_relative "guide_finder"
require_relative "scoring"

module RbBioLab
  module Design
    # Base editors: making a single base change without cutting both strands.
    #
    # A base editor is a nickase fused to a deaminase. The deaminase works on
    # the strand the protospacer matches, inside a narrow **editing window**
    # counted from the PAM-distal end of the protospacer, so the design problem
    # is not "find a good guide" but "find a guide whose window puts the target
    # base in reach and as few other editable bases as possible beside it".
    # Those other bases are **bystanders**, and they are the reason a base-edit
    # design is accepted or rejected.
    #
    #   plans = RbBioLab::Design::BaseEditor.plan(sequence, position: 69, from: "A", to: "G")
    #   plans.first.editor.name       # => :"ABE8e"
    #   plans.first.window_position   # => 5
    #   plans.first.bystanders.length # => 1
    #
    # Windows and conversions follow the published characterisations cited in
    # each entry. They are **planning figures**: the window of a given editor
    # shifts with the sequence context and the cell type, so a design is a
    # hypothesis to test, never a promise about efficiency or purity.
    module BaseEditor
      # One base editor: what it converts, where, and with which nuclease.
      Editor = Struct.new(:name, :kind, :from, :to, :window, :nuclease, :purity,
                          :reference, :note, keyword_init: true) do
        # True when the editor converts +from+ into +to+ on the protospacer strand.
        def converts?(from_base, to_base) = from == from_base.to_s.upcase && to == to_base.to_s.upcase

        # The conversion as it is usually written, e.g. "A•T to G•C".
        def conversion = "#{from}→#{to}"

        # Hash form for reports, the CLI and the GUI.
        def to_h
          {
            name: name, kind: kind, conversion: conversion, window: [window.first, window.last],
            nuclease: nuclease, purity: purity, reference: reference, note: note
          }
        end
      end

      # The editors this version designs for. +window+ is in protospacer
      # positions counted from the PAM-distal end, 1-based, as the literature
      # numbers them; +purity+ is the product purity to expect at a clean site.
      REGISTRY = {
        "ABE7.10": Editor.new(
          name: :"ABE7.10", kind: :adenine, from: "A", to: "G", window: 4..7,
          nuclease: :SpCas9, purity: 0.95, reference: "Gaudelli et al. 2017",
          note: "The original adenine base editor; narrow window, slower than ABE8e."
        ),
        ABE8e: Editor.new(
          name: :ABE8e, kind: :adenine, from: "A", to: "G", window: 4..8,
          nuclease: :SpCas9, purity: 0.95, reference: "Richter et al. 2020",
          note: "Fast adenine editor; higher activity and a wider window, so more bystanders."
        ),
        BE4max: Editor.new(
          name: :BE4max, kind: :cytosine, from: "C", to: "T", window: 4..8,
          nuclease: :SpCas9, purity: 0.9, reference: "Koblan et al. 2018",
          note: "Cytosine editor with two uracil glycosylase inhibitors; watch C-to-G and indel by-products."
        ),
        "evoAPOBEC1-BE4max": Editor.new(
          name: :"evoAPOBEC1-BE4max", kind: :cytosine, from: "C", to: "T", window: 4..8,
          nuclease: :SpCas9, purity: 0.88, reference: "Thuronyi et al. 2019",
          note: "Edits GC contexts the wild-type APOBEC leaves alone."
        ),
        "YE1-BE4": Editor.new(
          name: :"YE1-BE4", kind: :cytosine, from: "C", to: "T", window: 5..7,
          nuclease: :SpCas9, purity: 0.92, reference: "Doman et al. 2020",
          note: "Narrowed window and much lower guide-independent deamination; first choice in vivo."
        ),
        CGBE1: Editor.new(
          name: :CGBE1, kind: :glycosylase, from: "C", to: "G", window: 5..7,
          nuclease: :SpCas9, purity: 0.7, reference: "Kurt et al. 2021",
          note: "C-to-G transversion; purity depends strongly on sequence context."
        ),
        "ABE8e-NG": Editor.new(
          name: :"ABE8e-NG", kind: :adenine, from: "A", to: "G", window: 4..8,
          nuclease: :SpRY, purity: 0.9, reference: "Richter et al. 2020; Walton et al. 2020",
          note: "Relaxed PAM for when the window, not the PAM, fixes the guide; more off-targets."
        ),
        "ABE8e-NRCH": Editor.new(
          name: :"ABE8e-NRCH", kind: :adenine, from: "A", to: "G", window: 4..8,
          nuclease: :"SpCas9-NRCH", purity: 0.9,
          reference: "Miller et al. 2020; Newby et al. 2021",
          note: "The adenine editor taken to an NRCH PAM, which is what puts the sickle " \
                "codon of HBB in the window; bystanders have been reported past position 8."
        ),
        SaBE4: Editor.new(
          name: :SaBE4, kind: :cytosine, from: "C", to: "T", window: 3..12,
          nuclease: :SaCas9, purity: 0.85, reference: "Kim et al. 2017",
          note: "AAV-sized cytosine editor; the wide window makes bystanders the main risk."
        )
      }.freeze

      # How far either side of the window a substrate is still named.
      FRINGE = 4

      # Bases a deaminase acts on, by editor kind.
      SUBSTRATES = { adenine: "A", cytosine: "C", glycosylase: "C" }.freeze

      # One base-edit design: a guide, an editor, and what the pair would do.
      Plan = Struct.new(:editor, :guide, :window_position, :bystanders, :fringe, :on_target,
                        :score, :notes, keyword_init: true) do
        # True when nothing else in the window is a substrate of this editor.
        def clean? = bystanders.empty?

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            editor: editor.name, conversion: editor.conversion, guide: guide.label,
            strand: guide.strand, window_position: window_position,
            bystanders: bystanders.map(&:to_h), fringe: Array(fringe).map(&:to_h),
            on_target: on_target.round(4),
            score: score.round(4), notes: notes, model_version: Scoring::MODEL_VERSION
          }
        end
      end

      # A base inside the window that the editor would also change.
      Bystander = Struct.new(:position, :window_position, :base, :becomes, keyword_init: true) do
        # Hash form for reports.
        def to_h
          { position: position, window_position: window_position, base: base, becomes: becomes }
        end
      end

      module_function

      # Names of the registered editors.
      def names = REGISTRY.keys

      # :call-seq:
      #   BaseEditor[name] -> Editor
      #
      # Looks up a registered editor. Raises UnknownComponentError otherwise.
      def [](name)
        REGISTRY.fetch(name.to_sym) do
          raise UnknownComponentError, "unknown base editor #{name.inspect}; known: #{names.join(", ")}"
        end
      end

      # Editors that make the change +from+ → +to+ on the edited strand.
      def for_change(from, to)
        REGISTRY.each_value.select { |editor| editor.converts?(from, to) }
      end

      # :call-seq:
      #   BaseEditor.plan(sequence, position:, from:, to:, editors: nil, top: nil) -> array of Plan
      #
      # Every way of making the change at +position+ with a base editor, ranked.
      # +position+ is a 0-based index into +sequence+ (the plus strand) and
      # +from+ / +to+ are the plus-strand bases before and after the edit; the
      # planner works out for itself whether that means an adenine editor on one
      # strand or a cytosine editor on the other.
      #
      # Returns an empty array when no editor can make the change, which is a
      # real answer: not every substitution is within reach of base editing, and
      # prime editing is the next thing to try.
      def plan(sequence, position:, from:, to:, editors: nil, top: nil)
        text = sequence.to_s.upcase
        actual = text[position] or raise SequenceError, "position #{position} is outside the sequence"
        actual == from.to_s.upcase or
          raise SequenceError, "sequence has #{actual} at #{position}, not #{from}"

        plans = candidate_editors(editors).flat_map do |editor|
          plans_for(editor, sequence, position: position, from: from.to_s.upcase,
                                      to: to.to_s.upcase)
        end
        ranked = plans.sort_by { |plan| [-plan.score, plan.guide.start] }
        top ? ranked.first(top) : ranked
      end

      # The editors a plan may use: all of them, or the ones named.
      def candidate_editors(editors)
        return REGISTRY.each_value.to_a if editors.nil?

        Array(editors).map { |editor| editor.is_a?(Editor) ? editor : self[editor] }
      end

      # Plans for one editor: the guides whose window reaches the position.
      def plans_for(editor, sequence, position:, from:, to:)
        strand = strand_for(editor, from, to) or return []

        text = sequence.to_s.upcase
        GuideFinder.new.candidates(sequence, nuclease: editor.nuclease, strands: [strand])
                   .filter_map { |guide| plan_for(editor, guide, text, position) }
      end

      # Which strand the guide must sit on for this editor to make the change.
      # An A→G on the plus strand is an adenine editor with a plus-strand guide;
      # a T→C on the plus strand is the same editor working on the minus strand.
      def strand_for(editor, from, to)
        return :plus if editor.converts?(from, to)
        return :minus if editor.converts?(complement(from), complement(to))

        nil
      end

      # One plan, or +nil+ when the window does not reach the position.
      def plan_for(editor, guide, text, position)
        window = window_positions(guide, editor)
        index = window.index(position) or return nil

        bystanders = bystanders_in(editor, guide, window, position, text)
        fringe = fringe_of(editor, guide, position, text)
        on_target = Scoring.on_target(guide)
        Plan.new(editor: editor, guide: guide, window_position: index + editor.window.first,
                 bystanders: bystanders, fringe: fringe, on_target: on_target,
                 notes: notes_for(editor, bystanders, fringe),
                 score: score_for(editor, index, bystanders, on_target))
      end

      # :call-seq:
      #   BaseEditor.window_positions(guide, editor) -> array of integer
      #
      # The plus-strand positions the editor's window covers for this guide, in
      # window order. The window is counted from the PAM-distal end of the
      # protospacer, which is the 5' end for a Cas9-style editor.
      def window_positions(guide, editor)
        editor.window.map do |offset|
          guide.strand == :plus ? guide.start + offset - 1 : guide.stop - offset
        end
      end

      # The bases in the window, other than the target, that this editor edits.
      def bystanders_in(editor, guide, window, position, text)
        substrate = SUBSTRATES.fetch(editor.kind)
        window.each_with_index.filter_map do |genomic, index|
          next if genomic == position || genomic.negative? || genomic >= text.length

          base = guide.strand == :plus ? text[genomic] : complement(text[genomic])
          next unless base == substrate

          Bystander.new(position: genomic, window_position: index + editor.window.first,
                        base: base, becomes: editor.to)
        end
      end

      # The substrates just outside the catalogued window, on either side. The
      # window is where most of the editing happens, not a wall: edits past it
      # have been reported for several editors, and a plan that listed only
      # what falls inside would read as a promise that nothing else changes.
      def fringe_of(editor, guide, position, text)
        offsets = ((editor.window.first - FRINGE)...editor.window.first).to_a +
                  ((editor.window.last + 1)..(editor.window.last + FRINGE)).to_a
        substrate = SUBSTRATES.fetch(editor.kind)
        offsets.select { |offset| offset.positive? && offset <= guide.spacer.length }
               .filter_map do |offset|
          genomic = guide.strand == :plus ? guide.start + offset - 1 : guide.stop - offset
          next if genomic == position || genomic.negative? || genomic >= text.length

          base = guide.strand == :plus ? text[genomic] : complement(text[genomic])
          next unless base == substrate

          Bystander.new(position: genomic, window_position: offset, base: base,
                        becomes: editor.to)
        end
      end

      # The score: how central the target sits in the window, how many
      # bystanders ride along, and how good the guide is on its own.
      def score_for(editor, index, bystanders, on_target)
        centre = (editor.window.to_a.length - 1) / 2.0
        centrality = 1.0 - ((index - centre).abs / (centre + 1))
        bystander_penalty = 0.8**bystanders.length
        ((centrality * 0.3) + (on_target * 0.3) + (editor.purity * 0.4)) * bystander_penalty
      end

      # What the designer has to know about this pairing.
      def notes_for(editor, bystanders, fringe = [])
        notes = []
        notes << if bystanders.empty?
                   "No other #{SUBSTRATES.fetch(editor.kind)} in the window: a clean single edit."
                 else
                   "#{bystanders.length} bystander #{SUBSTRATES.fetch(editor.kind)}(s) in the window " \
                     "at protospacer position(s) #{bystanders.map(&:window_position).join(", ")}; " \
                     "check whether each one changes the protein."
                 end
        notes << if fringe.empty?
                   "Nor is there one in the four positions on either side of the window."
                 else
                   "Outside the window, at protospacer position(s) " \
                     "#{fringe.map(&:window_position).join(", ")}, there " \
                     "#{fringe.length == 1 ? "is one more" : "are #{fringe.length} more"} " \
                     "#{SUBSTRATES.fetch(editor.kind)}. The window is where most of the editing " \
                     "happens, not a boundary, and edits past it are reported; sequence them too."
                 end
        if editor.kind == :cytosine
          notes << "Cytosine editors also make C→G and small indels at a low rate; sequence the " \
                   "whole amplicon, not only the target base."
        end
        notes << "Guide-independent deamination is editor-specific: #{editor.note}"
        notes
      end

      # Complement of a single base, used to read a change on the other strand.
      def complement(base)
        { "A" => "T", "T" => "A", "C" => "G", "G" => "C" }.fetch(base.to_s.upcase) do
          raise SequenceError, "cannot complement #{base.inspect}"
        end
      end

      private_class_method :candidate_editors, :plans_for, :strand_for, :plan_for,
                           :bystanders_in, :score_for, :notes_for
    end
  end
end
