# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../sequence"

module RbBioLab
  module Crop
    # Named sequence elements in a promoter, and which of them a guide hits.
    #
    # Some crop-disease work does not knock a gene out at all. The published
    # broad-spectrum blight resistance in rice was made by breaking the
    # TAL-effector binding elements in three _SWEET_ promoters: the pathogen's
    # effector can no longer dock, the plant's own gene is left intact, and the
    # promoter has to go on working for everything else it does.
    #
    # That makes the question "does my cut land in the element?" the whole
    # design, and it is a question about coordinates, so the application can
    # answer it:
    #
    #   elements = [RbBioLab::Crop::Elements::Element.new(
    #     name: "AvrXa7 EBE", sequence: "ATAAACCCCCTCCAACCAGGTGCTAA")]
    #   report = RbBioLab::Crop::Elements.locate(elements, promoter)
    #   report.found.first.start     # => 1470
    #
    # The element sequences are the user's to supply, from the paper that
    # reported them. None ships with the application: a binding element written
    # from memory would look right and be wrong, and a promoter edit aimed at
    # the wrong 20 bases is a promoter edit that does nothing.
    class Elements
      # One named element the user is working with.
      class Element
        # [String] what the element is called in the paper.
        attr_reader :name
        # [String] its sequence, as published.
        attr_reader :sequence
        # [String, nil] where it was published.
        attr_reader :source

        # :call-seq:
        #   Element.new(name:, sequence:, source: nil) -> element
        #
        # Builds one named element from the sequence the user supplied, with
        # the paper it came from where they said.
        def initialize(name:, sequence:, source: nil)
          @name = name.to_s.freeze
          @sequence = sequence.to_s.upcase.freeze
          @source = source&.freeze
          raise ArgumentError, "element #{@name.inspect} has no sequence" if @sequence.empty?

          freeze
        end

        # Length of the element in bases.
        def length = @sequence.length
      end

      # One place an element was found.
      class Hit
        # [Element] the element.
        attr_reader :element
        # [Integer] where it starts on the forward strand, 0-based.
        attr_reader :start
        # [Symbol] +:plus+ or +:minus+.
        attr_reader :strand
        # [Integer, nil] its position relative to a transcription start site.
        attr_reader :offset

        # :call-seq:
        #   Hit.new(element:, start:, strand:, offset: nil) -> hit
        #
        # Builds one place an element was found. Elements.locate makes these.
        def initialize(element:, start:, strand:, offset: nil)
          @element = element
          @start = start
          @strand = strand
          @offset = offset
          freeze
        end

        # The last base of the element, exclusive.
        def stop = @start + @element.length

        # The range the element occupies.
        def range = @start...stop

        # True when +position+ lies inside the element.
        def covers?(position) = range.cover?(position)

        # The line a window shows for this hit.
        def sentence
          place = @offset.nil? ? "at #{@start}" : "at #{@start} (#{@offset} from the start site)"
          "#{@element.name}: #{place} on the #{@strand} strand, #{@element.length} bp"
        end

        # The hit as a Hash.
        def to_h
          { element: @element.name, start: @start, stop: stop, strand: @strand,
            offset: @offset, length: @element.length, source: @element.source }
        end
      end

      # What was found, and what was not.
      class Report
        # [Array<Hit>] every element found, in sequence order.
        attr_reader :found
        # [Array<Element>] the elements that are not in this sequence.
        attr_reader :absent
        # [Array<String>] what the answer does not settle.
        attr_reader :notes

        # :call-seq:
        #   Report.new(found:, absent:, notes:) -> report
        #
        # Builds the answer for one search: what was found and what was not.
        def initialize(found:, absent:, notes:)
          @found = found.freeze
          @absent = absent.freeze
          @notes = notes.map(&:freeze).freeze
          freeze
        end

        # True when every element asked about was found.
        def complete? = @absent.empty?

        # The headline.
        def summary = "#{@found.length} of #{@found.length + @absent.length} elements found"

        # The report as a Hash.
        def to_h
          { found: @found.map(&:to_h), absent: @absent.map(&:name), notes: @notes }
        end
      end

      # What a guide does to the elements it lands in.
      class Overlap
        # [Design::Guide] the guide.
        attr_reader :guide
        # [Array<Hit>] the elements whose bases the protospacer covers.
        attr_reader :elements
        # [Array<Hit>] the elements the cut site itself falls inside.
        attr_reader :cut_inside

        # :call-seq:
        #   Overlap.new(guide:, elements:, cut_inside:) -> overlap
        #
        # Builds what one guide does to the elements it lands in.
        def initialize(guide:, elements:, cut_inside:)
          @guide = guide
          @elements = elements.freeze
          @cut_inside = cut_inside.freeze
          freeze
        end

        # True when the cut lands inside at least one element.
        def breaks_element? = !@cut_inside.empty?

        # The verdict a window prints in the row.
        def verdict
          return "cuts inside #{@cut_inside.map { |hit| hit.element.name }.join(", ")}" if breaks_element?
          return "overlaps #{@elements.map { |hit| hit.element.name }.join(", ")}" unless @elements.empty?

          "outside every element"
        end
      end

      # The sentences that travel with every answer here.
      STANDING_NOTES = [
        "An element broken is not a gene knocked out: the gene is intact and its " \
        "promoter must still work for everything else it drives.",
        "No expression is predicted here. Whether the promoter still fires, and whether " \
        "the effector still docks, are measurements in the plant.",
        "The element sequences are the ones you supplied. None is shipped with the " \
        "application, and a sequence typed from memory will find the wrong place.",
        "Breaking one binding element leaves the others: a pathogen population carries " \
        "effectors for more than one, which is why the published work edited three " \
        "promoters and not one."
      ].freeze

      class << self
        # :call-seq:
        #   Elements.locate(elements, sequence, start_site: nil) -> Report
        #
        # Finds each element in +sequence+, on both strands. +start_site+, when
        # given, is the position of the transcription start site, and every hit
        # is then also reported as an offset from it, the way a promoter is
        # described in a paper.
        def locate(elements, sequence, start_site: nil)
          text = sequence.to_s.upcase
          reverse = Sequence.new(text).reverse_complement.to_s
          found = []
          absent = []
          Array(elements).each do |element|
            hits = occurrences(element, text, :plus, text.length, start_site) +
                   occurrences(element, reverse, :minus, text.length, start_site)
            hits.empty? ? absent << element : found.concat(hits)
          end
          Report.new(found: found.sort_by(&:start), absent: absent, notes: STANDING_NOTES)
        end

        # :call-seq:
        #   Elements.overlaps(guides, report) -> array of Overlap
        #
        # For each guide, which of the located elements its protospacer covers
        # and which its cut site falls inside. The two differ and the difference
        # matters: a protospacer that merely overlaps an element may leave the
        # element working, while a cut inside it almost never does.
        def overlaps(guides, report)
          Array(guides).map do |guide|
            touching = report.found.select do |hit|
              hit.range.to_a.intersect?(guide.protospacer_range.to_a)
            end
            Overlap.new(guide: guide, elements: touching,
                        cut_inside: touching.select { |hit| hit.covers?(guide.cut_site) })
          end
        end

        private

        # Every occurrence of one element in one strand's text.
        def occurrences(element, text, strand, forward_length, start_site)
          positions = []
          index = text.index(element.sequence)
          while index
            positions << index
            index = text.index(element.sequence, index + 1)
          end
          positions.map do |position|
            start = strand == :plus ? position : forward_length - position - element.length
            Elements::Hit.new(element: element, start: start, strand: strand,
                              offset: start_site && (start - start_site))
          end
        end
      end
    end
  end
end
