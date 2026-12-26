# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../design"
require_relative "../errors"
require_relative "../sequence"
require_relative "nuclease"
require_relative "guide_finder"
require_relative "scoring"

module RbBioLab
  module Design
    # Prime editing: writing a new sequence at a nick with a reverse
    # transcriptase, without a double-strand break and without a donor.
    #
    # A pegRNA is an ordinary spacer plus a 3' extension of two parts. The
    # **primer binding site** (PBS) anneals to the 3' end the nickase leaves, so
    # it is the reverse complement of the bases just before the nick. The
    # **reverse-transcriptase template** (RT template) is read backwards into
    # new DNA, so it is the reverse complement of the sequence the user wants to
    # see after the nick, edit included, plus homology beyond it. Everything
    # else in the design follows from where the nick falls.
    #
    #   plans = RbBioLab::Design::PrimeEditor.design(
    #     sequence, edit: RbBioLab::Design::PrimeEditor.substitution(position: 70, to: "T")
    #   )
    #   peg = plans.first
    #   peg.pbs            # => "CGTTACTGCCCTG"
    #   peg.rt_template    # => "GGCAGACTTCTCCAC"
    #   peg.nick_to_edit   # => 6
    #   peg.extension      # the 3' extension, RT template then PBS, 5' → 3'
    #
    # The lengths this module recommends — PBS tuned by GC content, RT template
    # covering the edit plus homology, PE3 nicks 40–90 nt away — are the
    # starting points from the published protocols. Prime editing is tuned
    # empirically: a design is a small panel to test, not a single answer.
    module PrimeEditor
      # PBS lengths to consider, shortest first.
      PBS_LENGTHS = (8..17).to_a.freeze

      # Homology the RT template carries beyond the edit, in bases.
      DEFAULT_HOMOLOGY = 10

      # Nick-to-edit distances that published efficiencies support.
      WORKABLE_NICK_DISTANCE = 0..30

      # Distance between the pegRNA nick and a PE3 nicking guide's nick.
      PE3_WINDOW = 40..90

      # 3' structured motifs that protect a pegRNA from exonucleases.
      MOTIFS = {
        tevopreQ1: { sequence: "CGCGGTTCTATCTAGTTACGCGTTAAACCAACTAGAA",
                     reference: "Nelson et al. 2022",
                     note: "Evolved prequeuosine riboswitch; the default epegRNA motif." },
        mpknot: { sequence: "GGGTCAGGAGCCCCCCCCCTGAACCCAGGATAACCCTCAAGAGGGACCC",
                  reference: "Nelson et al. 2022",
                  note: "Pseudoknot from MMLV; similar protection, longer." }
      }.freeze

      # The edit a pegRNA is to write, in plus-strand coordinates.
      Edit = Struct.new(:kind, :position, :from, :to, :span, keyword_init: true) do
        # Bases the edit writes into the sequence, empty for a deletion.
        def written = kind == :deletion ? "" : to.to_s.upcase

        # Bases the edit removes, empty for an insertion.
        def removed
          case kind
          when :deletion then "*" * Integer(span)
          when :substitution then from.to_s.upcase
          else ""
          end
        end

        # How the edit is written in a report.
        def label
          case kind
          when :substitution then "#{position + 1}#{from}>#{to}"
          when :insertion then "#{position + 1}ins#{to}"
          else "#{position + 1}del#{span}"
          end
        end

        # Hash form for reports.
        def to_h = { kind: kind, position: position, label: label }
      end

      # One pegRNA design, with the nicking guides that go with it.
      Plan = Struct.new(:guide, :edit, :pbs, :rt_template, :nick, :nick_to_edit, :motif,
                        :nicking_guides, :on_target, :score, :warnings, keyword_init: true) do
        # The 3' extension as it is ordered: RT template then PBS, 5' to 3'.
        def extension = "#{rt_template}#{pbs}"

        # The whole pegRNA extension with its 3' motif, when one was chosen.
        def epeg_extension = motif ? "#{extension}#{MOTIFS.fetch(motif)[:sequence]}" : extension

        # True when the design has nothing counting against it.
        def clean? = warnings.empty?

        # The PE3 nicking guide to try first, or +nil+ when none was found.
        def pe3 = nicking_guides.first

        # Hash form for reports, the CLI, the GUI and the project record.
        def to_h
          {
            spacer: guide.spacer.to_s, strand: guide.strand, edit: edit.to_h, nick: nick,
            nick_to_edit: nick_to_edit, pbs: pbs, pbs_length: pbs.length,
            rt_template: rt_template, rt_length: rt_template.length, extension: extension,
            motif: motif, nicking_guides: nicking_guides.map(&:to_h),
            on_target: on_target.round(4), score: score.round(4), warnings: warnings,
            model_version: Scoring::MODEL_VERSION
          }
        end
      end

      # A PE3 or PE3b nicking guide beside a pegRNA.
      Nick = Struct.new(:guide, :distance, :kind, :note, keyword_init: true) do
        # True when the guide only matches the edited strand (PE3b), which keeps
        # the two nicks from being open at the same time.
        def pe3b? = kind == :pe3b

        # Hash form for reports.
        def to_h
          { spacer: guide.spacer.to_s, strand: guide.strand, distance: distance,
            kind: kind, note: note }
        end
      end

      module_function

      # A substitution of one base at a plus-strand position.
      def substitution(position:, to:, from: nil)
        Edit.new(kind: :substitution, position: position, from: from, to: to.to_s.upcase)
      end

      # An insertion of +sequence+ immediately before a plus-strand position.
      def insertion(position:, sequence:)
        Edit.new(kind: :insertion, position: position, to: sequence.to_s.upcase)
      end

      # A deletion of +length+ bases from a plus-strand position.
      def deletion(position:, length:)
        Edit.new(kind: :deletion, position: position, span: Integer(length))
      end

      # :call-seq:
      #   PrimeEditor.design(sequence, edit:, nuclease: :SpCas9, homology: 10,
      #                      motif: :tevopreQ1, top: nil) -> array of Plan
      #
      # Every pegRNA that can write +edit+ into +sequence+, best first. A guide
      # qualifies when its nick sits upstream of the edit on the strand the
      # pegRNA primes from, close enough for the reverse transcriptase to reach.
      def design(sequence, edit:, nuclease: :SpCas9, homology: DEFAULT_HOMOLOGY,
                 motif: :tevopreQ1, top: nil)
        text = sequence.to_s.upcase
        check_edit!(text, edit)
        guides = GuideFinder.new.candidates(sequence, nuclease: nuclease)
        request = Request.new(text: text, edit: edit, homology: homology, motif: motif,
                              guides: guides)
        plans = guides.filter_map { |guide| plan_for(guide, request) }
        ranked = plans.sort_by { |plan| [-plan.score, plan.nick_to_edit] }
        top ? ranked.first(top) : ranked
      end

      # Checks the edit against the sequence, and fills in the base being
      # replaced when the caller did not name it, so every report can say what
      # the edit changes and not only what it writes.
      def check_edit!(text, edit)
        raise SequenceError, "position #{edit.position} is outside the sequence" if
          edit.position.negative? || edit.position >= text.length
        return unless edit.kind == :substitution

        if edit.from.nil?
          edit.from = text[edit.position]
        elsif text[edit.position] != edit.from.to_s.upcase
          raise SequenceError,
                "sequence has #{text[edit.position]} at #{edit.position}, not #{edit.from}"
        end
      end

      # Everything one design run holds constant, so a plan needs one argument
      # beside the guide it is for.
      Request = Struct.new(:text, :edit, :homology, :motif, :guides, keyword_init: true)

      # One pegRNA for one guide, or +nil+ when the guide cannot reach the edit.
      def plan_for(guide, request)
        frame = Frame.new(guide, request.text, request.edit)
        return nil unless frame.usable?

        pbs = frame.pbs(pbs_length(frame))
        rt_template = frame.rt_template(request.homology)
        warnings = warnings_for(frame, pbs, rt_template)
        on_target = Scoring.on_target(guide)
        Plan.new(guide: guide, edit: request.edit, pbs: pbs, rt_template: rt_template,
                 nick: guide.cut_site, nick_to_edit: frame.nick_to_edit, motif: request.motif,
                 on_target: on_target, warnings: warnings,
                 nicking_guides: nicking_guides(guide, request.guides, request.text, request.edit),
                 score: score_for(frame, on_target, warnings))
      end

      # The PBS length to start from: short where the PBS is GC-rich, long where
      # it is AT-rich, because what matters is that it anneals, not how long it is.
      def pbs_length(frame)
        gc = frame.gc_before_nick(13)
        return 11 if gc > 0.65
        return 13 if gc >= 0.4

        15
      end

      # What counts against a design.
      def warnings_for(frame, pbs, rt_template)
        warnings = []
        unless WORKABLE_NICK_DISTANCE.cover?(frame.nick_to_edit)
          warnings << "the edit is #{frame.nick_to_edit} nt from the nick; published efficiencies " \
                      "fall away past #{WORKABLE_NICK_DISTANCE.last} nt"
        end
        if rt_template.start_with?("C")
          warnings << "the RT template ends in C at its 5' end, which lowers efficiency; " \
                      "extend it by one base"
        end
        warnings << "the PBS is #{pbs.length} nt and GC-poor; try 15–17 nt as well" if
          pbs.length >= 15
        if rt_template.length > 30
          warnings << "the RT template is #{rt_template.length} nt; long templates need the " \
                      "epegRNA motif"
        end
        warnings
      end

      # The score: closeness of the nick to the edit, the guide's own quality,
      # and how short the templates are.
      def score_for(frame, on_target, warnings)
        closeness = 1.0 - (frame.nick_to_edit.to_f / (WORKABLE_NICK_DISTANCE.last + 10))
        ((closeness.clamp(0.0, 1.0) * 0.5) + (on_target * 0.5)) * (0.85**warnings.length)
      end

      # :call-seq:
      #   PrimeEditor.nicking_guides(pegrna_guide, guides, text, edit) -> array of Nick
      #
      # The nicking guides for a pegRNA, PE3b first.
      #
      # A **PE3** guide nicks the other strand 40–90 nt away, far enough that
      # the two nicks are not open opposite each other. A **PE3b** guide's
      # protospacer covers the edit, so it matches only once the edit has been
      # written; the distance window does not apply to it, because the edit
      # itself, not the spacing, is what keeps the second nick from coming
      # first.
      def nicking_guides(pegrna_guide, guides, _text, edit)
        found = guides.filter_map do |guide|
          next if guide.strand == pegrna_guide.strand

          distance = (guide.cut_site - pegrna_guide.cut_site).abs
          pe3b = guide.protospacer_range.cover?(edit.position)
          next unless pe3b || PE3_WINDOW.cover?(distance)

          Nick.new(guide: guide, distance: distance, kind: pe3b ? :pe3b : :pe3,
                   note: pe3b ? "covers the edit, so it nicks only after the edit is written" : nil)
        end
        found.sort_by { |nick| [nick.pe3b? ? 0 : 1, nick.distance] }
      end

      # The design worked out in the frame of the strand the pegRNA primes from.
      #
      # Everything about a pegRNA is written on the nicked strand, so the
      # arithmetic is done once here, on that strand, rather than being
      # re-derived with a sign flip at every step.
      class Frame
        # [Integer] the nick, as an index into the nicked strand's sequence.
        attr_reader :nick
        # [Integer] bases between the nick and the first edited base.
        attr_reader :nick_to_edit

        # :call-seq:
        #   Frame.new(guide, text, edit) -> frame
        #
        # +text+ is the plus strand; the frame holds the nicked strand, the
        # edited version of it, and where the nick and the edit fall on it.
        def initialize(guide, text, edit)
          @guide = guide
          @plus = text
          @reference = guide.strand == :plus ? text : Sequence.new(text).reverse_complement.to_s
          @nick = guide.strand == :plus ? guide.cut_site : text.length - guide.cut_site
          @edit_start = strand_position(edit)
          @edited = apply(edit)
          @edit_stop = @edit_start + (edit.kind == :deletion ? 0 : written_length(edit))
          @nick_to_edit = @edit_start - @nick
        end

        # True when the nick sits before the edit with room for a PBS.
        def usable?
          @nick_to_edit >= 0 && @nick >= PBS_LENGTHS.first &&
            @edit_stop <= @edited.length && @nick < @edited.length
        end

        # The PBS: the reverse complement of the +length+ bases before the nick.
        def pbs(length)
          Sequence.new(@reference[(@nick - length)...@nick]).reverse_complement.to_s
        end

        # The RT template: the reverse complement of the edited sequence from
        # the nick through the edit and +homology+ bases beyond it.
        def rt_template(homology)
          stop = [@edit_stop + homology, @edited.length].min
          Sequence.new(@edited[@nick...stop]).reverse_complement.to_s
        end

        # GC fraction of the +length+ bases before the nick, which is what the
        # PBS will have to anneal to.
        def gc_before_nick(length)
          window = @reference[[@nick - length, 0].max...@nick].to_s
          return 0.0 if window.empty?

          window.count("GC").to_f / window.length
        end

        private

        # Where the edit starts, as an index into the nicked strand.
        def strand_position(edit)
          return edit.position if @guide.strand == :plus

          case edit.kind
          when :deletion then @plus.length - edit.position - Integer(edit.span)
          when :insertion then @plus.length - edit.position
          else @plus.length - edit.position - 1
          end
        end

        # How many bases the edit writes, in the nicked strand's frame.
        def written_length(edit) = edit.written.length

        # The nicked strand with the edit applied.
        def apply(edit)
          written = edit.written
          written = Sequence.new(written).reverse_complement.to_s if
            @guide.strand == :minus && !written.empty?

          case edit.kind
          when :substitution then @reference.dup.tap { |s| s[@edit_start, written.length] = written }
          when :insertion then @reference.dup.insert(@edit_start, written)
          else @reference.dup.tap { |text| text[@edit_start, Integer(edit.span)] = "" }
          end
        end
      end

      private_class_method :check_edit!, :plan_for, :pbs_length, :warnings_for, :score_for
    end
  end
end
