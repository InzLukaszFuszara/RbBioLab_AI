# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../sequence"
require_relative "../cloning"

module RbBioLab
  module Cloning
    # The sequence features that make a fragment hard to synthesise: hairpins,
    # direct and inverted repeats, GC extremes and long runs.
    #
    #   report = RbBioLab::Cloning::Structure.assess(sequence)
    #   report.hairpins.first.stem   # the self-complementary stem
    #   report.difficulty            # :easy, :moderate or :hard
    #
    # This is a sequence-level check, not a folding calculation. It finds the
    # self-complementary stems and the repeats that vendors reject and that
    # make a PCR misprime, and it scores them by stem length, loop size and GC
    # content. It does not compute a free energy: that needs a nearest-neighbour
    # folding model over the whole molecule, and RbBioLab AI would rather report
    # what it has actually measured than put a number on something it has not.
    module Structure
      # A hairpin: a stem that pairs with itself across a loop.
      Hairpin = Struct.new(:start, :stem, :loop_length, :gc, keyword_init: true) do
        # Length of the stem in base pairs.
        def length = stem.length

        # Span of the whole hairpin in the sequence.
        def span = (stem.length * 2) + loop_length
      end

      # A direct repeat: a stretch of sequence that appears twice.
      Repeat = Struct.new(:kind, :at, :second, :text, keyword_init: true) do
        # Length of the repeated stretch.
        def length = text.length

        # Where the first copy starts.
        def first = at

        # How far apart the two copies are.
        def distance = second - at
      end

      # What a sequence will cost to make.
      Report = Struct.new(:hairpins, :repeats, :gc_content, :longest_run, :extreme_windows,
                          :difficulty, :warnings, keyword_init: true) do
        # True when nothing was found that a vendor would object to.
        def clean? = difficulty == :easy
      end

      # The shortest stem worth reporting.
      MIN_STEM = 6

      # The loop sizes a hairpin forms over.
      LOOP_RANGE = (3..30)

      # The shortest repeat worth reporting.
      MIN_REPEAT = 12

      # How far apart two copies may be and still matter to synthesis.
      REPEAT_WINDOW = 1_000

      # Window used for the GC check, matching the vendor rule the codon
      # optimiser uses.
      GC_WINDOW_SIZE = 50

      # GC content a window must stay inside.
      GC_BOUNDS = (0.25..0.75)

      # Runs longer than this are rejected by most synthesis routes.
      MAX_RUN = 8

      # A stem of this many base pairs can make a sequence hard on its own.
      HARD_STEM = 12

      # How many of those pairs must be G or C for it to do so.
      HARD_STEM_GC = 6

      # A report with this many findings is hard whatever its hairpins are.
      HARD_FINDINGS = 4

      module_function

      # :call-seq:
      #   assess(sequence) -> report
      #
      # Everything found in +sequence+, with a difficulty and the sentences a
      # person needs before ordering it.
      def assess(sequence)
        text = sequence.to_s.upcase
        hairpins = hairpins(text)
        repeats = repeats(text)
        windows = extreme_windows(text)
        run = Sequence.new(text).longest_homopolymer
        report_for(text, hairpins, repeats, windows, run)
      end

      # :call-seq:
      #   hairpins(text, min_stem: MIN_STEM) -> array
      #
      # Every hairpin whose stem is at least +min_stem+ base pairs long,
      # closing over a loop of LOOP_RANGE bases. The search anchors the loop
      # and grows the stem outwards from it, so each hairpin is found once at
      # its longest; hairpins that start at the same base are reported as the
      # longest stem found there.
      def hairpins(text, min_stem: MIN_STEM)
        found = {}
        LOOP_RANGE.each do |loop_length|
          (1...(text.length - loop_length)).each do |loop_start|
            width = stem_width(text, loop_start, loop_length)
            next if width < min_stem

            record(found, text, loop_start - width, width, loop_length)
          end
        end
        collapse(found)
      end

      # How many base pairs the stem makes on each side of a loop that starts
      # at +loop_start+.
      def stem_width(text, loop_start, loop_length)
        width = 0
        width += 1 while complement?(text[loop_start - width - 1],
                                     text[loop_start + loop_length + width]) &&
                         loop_start - width - 1 >= 0
        width
      end

      # Keeps the longest stem found at each start.
      def record(found, text, start, width, loop_length)
        current = found[start]
        return if current && current[:stem].length >= width

        found[start] = { stem: text[start, width], loop_length: loop_length }
      end

      # True when two bases pair.
      def complement?(left, right)
        return false if left.nil? || right.nil?

        Sequence::DNA_COMPLEMENT[left] == right
      end

      # Hairpins that share a start collapsed to one entry each, and a hairpin
      # that lies inside a longer one dropped: the longer stem is the one that
      # forms, and reporting its parts again would inflate the count.
      def collapse(found)
        hairpins = found.map do |start, entry|
          stem = entry[:stem]
          Hairpin.new(start: start, stem: stem, loop_length: entry[:loop_length],
                      gc: Sequence.new(stem).gc_content)
        end
        keep = []
        hairpins.sort_by { |hairpin| -hairpin.length }.each do |hairpin|
          next if keep.any? { |kept| covers?(kept, hairpin) }

          keep << hairpin
        end
        keep.sort_by(&:start)
      end

      # Whether one hairpin's span contains another's.
      def covers?(outer, inner)
        inner.start >= outer.start && (inner.start + inner.span) <= (outer.start + outer.span)
      end

      # :call-seq:
      #   repeats(text, min_length: MIN_REPEAT) -> array
      #
      # Maximal direct repeats of at least +min_length+ bases whose copies lie
      # within REPEAT_WINDOW of each other: the ones that make a synthesis
      # assembly slip and a PCR misprime. Each repeat is reported once, at its
      # full length, rather than once per overlapping window.
      #
      # Inverted repeats are not listed here. An inverted repeat is a hairpin,
      # and #hairpins already reports it with the loop it closes over, which is
      # what decides whether it forms.
      def repeats(text, min_length: MIN_REPEAT)
        reported = Hash.new(-1)
        (0..(text.length - min_length)).flat_map do |position|
          copies(text, position, min_length).filter_map do |other|
            distance = other - position
            next if position <= reported[distance]

            length = extend_match(text, position, other, min_length)
            reported[distance] = position + length - 1
            Repeat.new(kind: :direct, at: position, second: other,
                       text: text[position, length])
          end
        end
      end

      # Where else the word at +position+ appears, within REPEAT_WINDOW. Every
      # copy is considered, not only the nearest: a tandem repeat's nearest
      # copy is often a short one inside a much longer repeat.
      def copies(text, position, min_length)
        word = text[position, min_length]
        found = []
        from = position + 1
        while (other = text.index(word, from)) && (other - position) <= REPEAT_WINDOW
          found << other
          from = other + 1
        end
        found
      end

      # How far two copies agree, starting from a match of +length+ bases.
      def extend_match(text, position, other, length)
        length += 1 while text[position + length] && text[position + length] == text[other + length]
        length
      end

      # Windows of GC_WINDOW_SIZE bases whose GC content is outside GC_BOUNDS.
      def extreme_windows(text)
        (0..([text.length - GC_WINDOW_SIZE, 0].max)).step(GC_WINDOW_SIZE).reject do |start|
          window = text[start, GC_WINDOW_SIZE].to_s
          window.empty? || GC_BOUNDS.cover?(Sequence.new(window).gc_content)
        end
      end

      # Assembles the report and scores the difficulty.
      def report_for(text, hairpins, repeats, windows, run)
        sequence = Sequence.new(text)
        warnings = warnings_for(hairpins, repeats, windows, run, sequence.gc_content)
        Report.new(hairpins: hairpins, repeats: repeats, gc_content: sequence.gc_content,
                   longest_run: run, extreme_windows: windows,
                   difficulty: difficulty(hairpins, warnings), warnings: warnings)
      end

      # How hard the sequence will be to make.
      def difficulty(hairpins, warnings)
        return :hard if hairpins.any? { |hairpin| hard_hairpin?(hairpin) }
        return :hard if warnings.length >= HARD_FINDINGS
        return :easy if warnings.empty?

        :moderate
      end

      # Whether one hairpin is enough on its own to make the sequence hard.
      # The count of G and C pairs decides it, not the fraction: a long stem
      # whose ends run into an AT-rich flank is still held by its GC core.
      def hard_hairpin?(hairpin)
        hairpin.length >= HARD_STEM && hairpin.stem.count("GC") >= HARD_STEM_GC
      end

      # What a person has to decide before ordering the sequence.
      def warnings_for(hairpins, repeats, windows, run, gc)
        list = []
        strong = hairpins.select { |hairpin| hairpin.stem.count("GC") >= HARD_STEM_GC }
        unless strong.empty?
          longest = strong.max_by(&:length)
          list << "a #{longest.length} bp GC-rich hairpin at base #{longest.start + 1} over a " \
                  "#{longest.loop_length} base loop; #{strong.length} such hairpin(s) in all"
        end
        list.concat(repeat_warnings(repeats))
        unless windows.empty?
          list << "#{windows.length} window(s) of #{GC_WINDOW_SIZE} bases outside " \
                  "#{(GC_BOUNDS.first * 100).round}–#{(GC_BOUNDS.last * 100).round} % GC, the " \
                  "first at base #{windows.first + 1}"
        end
        list << "a run of #{run} identical bases" if run > MAX_RUN
        list << "the sequence is #{(gc * 100).round} % GC overall" if gc < 0.3 || gc > 0.7
        list
      end

      # The repeats worth a sentence of their own.
      def repeat_warnings(repeats)
        long = repeats.select { |entry| entry.length >= MIN_REPEAT * 2 }
        return [] if long.empty?

        longest = long.max_by(&:length)
        ["a #{longest.length} bp #{longest.kind} repeat at bases #{longest.first + 1} and " \
         "#{longest.second + 1}; #{long.length} long repeat(s) in all"]
      end
    end
  end
end
