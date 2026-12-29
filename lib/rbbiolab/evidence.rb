# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "errors"

module RbBioLab
  # How well founded a claim is, said out loud.
  #
  # The modules added from v2.1.0 read a kind of evidence the earlier ones did
  # not have to handle. A guide's sequence score is a calculation the user can
  # repeat; a chromatin state, a methylation level or a regulatory link is a
  # measurement someone else made, in some cell type, once or many times, and
  # occasionally a claim that other groups have failed to reproduce. Those are
  # not the same thing, and an interface that prints them in the same typeface
  # is the interface consumer "epigenetic biohacking" relies on: a methylation
  # diet and a WGBS track both look like information.
  #
  # So every claim this application makes about the epigenome carries a level,
  # the level travels with the claim into every report and every window, and
  # nothing is shown without one.
  #
  #   level = RbBioLab::Evidence.level(:published_once)
  #   level.label          # => "published once"
  #   level > RbBioLab::Evidence.level(:inferred)  # => true
  #
  module Evidence
    # A level of evidence: what is known, and how it came to be known.
    #
    # Levels are ordered, so a report can say which of two claims rests on
    # less. The order is deliberately coarse — five steps, not a score — since
    # a finer scale would invite arithmetic that the underlying evidence does
    # not support.
    class Level
      include Comparable

      # [Symbol] the level's name.
      attr_reader :name
      # [Integer] position in the order, 0 the weakest.
      attr_reader :rank
      # [String] the words shown to the reader.
      attr_reader :label
      # [String] what this level means, in one sentence.
      attr_reader :meaning

      # :call-seq:
      #   Level.new(name:, rank:, label:, meaning:) -> level
      #
      # Builds one immutable level. Prefer Evidence.level to look one up.
      def initialize(name:, rank:, label:, meaning:)
        @name = name.to_sym
        @rank = Integer(rank)
        @label = label.freeze
        @meaning = meaning.freeze
        freeze
      end

      # Orders two levels by rank, so +<+, +>+ and +sort+ work.
      def <=>(other) = rank <=> other.rank

      # The level as it appears in a report: the label alone.
      def to_s = @label

      # True for a level that no published work supports on its own.
      def weak? = @rank <= 1
    end

    # The levels, weakest first. +:contested+ is below +:inferred+ on purpose:
    # a claim others have failed to reproduce is worse founded than one nobody
    # has tested, because someone has now looked.
    LEVELS = [
      Level.new(name: :contested, rank: 0, label: "contested",
                meaning: "published, and other groups report they could not reproduce it."),
      Level.new(name: :inferred, rank: 1, label: "inferred",
                meaning: "computed from other data by a model, not measured."),
      Level.new(name: :published_once, rank: 2, label: "published once",
                meaning: "measured and published, in one study, not yet replicated."),
      Level.new(name: :replicated, rank: 3, label: "published and replicated",
                meaning: "measured and published by independent groups that agree."),
      Level.new(name: :measured_here, rank: 4, label: "measured here",
                meaning: "measured in this project, from the user's own data.")
    ].freeze

    # The levels keyed by name.
    BY_NAME = LEVELS.to_h { |level| [level.name, level] }.freeze

    # A claim and the evidence behind it.
    #
    # +statement+ is what is claimed, +level+ how well founded it is, +source+
    # the dataset or publication it came from, and +biosample+ the cell type it
    # was measured in, which for anything read off a track is part of the claim
    # rather than context.
    Claim = Struct.new(:statement, :level, :source, :biosample, :note, keyword_init: true) do
      # The claim as one line, with its evidence level and where it came from.
      def to_s
        parts = [statement, "[#{level}]"]
        parts << "in #{biosample}" if biosample
        parts << "— #{source}" if source
        parts << "(#{note})" if note
        parts.join(" ")
      end

      # True when the claim rests on no published measurement of its own.
      def weak? = level.weak?

      # The claim as data, for +--json+ and for a window's table.
      def to_h
        { statement: statement, evidence: level.name, source: source,
          biosample: biosample, note: note }.compact
      end
    end

    module_function

    # :call-seq:
    #   Evidence.level(name) -> level
    #
    # The level +name+ names, raising UnknownComponentError for anything else.
    # A typo must not silently become the strongest level.
    def level(name)
      return name if name.is_a?(Level)

      BY_NAME.fetch(name.to_sym) do
        raise UnknownComponentError,
              "unknown evidence level #{name.inspect}; known: #{names.join(", ")}"
      end
    end

    # Every level, weakest first.
    def levels = LEVELS

    # The names of every level, weakest first.
    def names = BY_NAME.keys

    # :call-seq:
    #   Evidence.claim(statement, level, source: nil, biosample: nil, note: nil) -> claim
    #
    # Builds a Claim, looking the level up by name.
    def claim(statement, level_name, source: nil, biosample: nil, note: nil)
      Claim.new(statement: statement, level: level(level_name), source: source,
                biosample: biosample, note: note)
    end

    # :call-seq:
    #   Evidence.weakest(claims) -> level
    #
    # The weakest level among +claims+, which is the level of anything built
    # from all of them: a chain of reasoning is no better founded than its
    # worst link.
    def weakest(claims)
      levels = Array(claims).map { |claim| claim.is_a?(Claim) ? claim.level : level(claim) }
      raise Error, "no claims to weigh" if levels.empty?

      levels.min
    end
  end
end
