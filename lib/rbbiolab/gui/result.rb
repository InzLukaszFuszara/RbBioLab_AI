# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"

module RbBioLab
  module Gui
    # A command's answer, as something a window can show.
    #
    # The domain layer answers in structs with their rationale attached, and
    # that rationale is the product: a ranked guide without the sentences that
    # rank it is a number someone has to trust. A result therefore carries the
    # rows and the notes together, and the window renders both or neither.
    #
    # It is a plain object with no widgets, so what a command answers can be
    # checked without a display — and the same result renders as a table in the
    # window and as JSON for +--json+, from one description.
    #
    #   RbBioLab::Gui::Result.table("Candidates", %w[Spacer Score], rows)
    #
    class Result
      # The ways an answer can be shown.
      KINDS = %i[table report sequence json refusal].freeze

      # [Symbol] which of KINDS this is.
      attr_reader :kind
      # [String] the heading the window puts above it.
      attr_reader :title
      # [Array<String>] the column headings of a table.
      attr_reader :columns
      # [Array<Array>] the rows of a table, or the lines of a report.
      attr_reader :rows
      # [Array<String>] the sentences that go with the answer.
      attr_reader :notes

      # :call-seq:
      #   Result.new(kind:, title:, columns: [], rows: [], notes: []) -> result
      #
      # An answer of one of KINDS. Prefer the builders below, which name what
      # each kind is for.
      def initialize(kind:, title:, columns: [], rows: [], notes: [])
        raise UnknownComponentError, "unknown result kind #{kind.inspect}" unless KINDS.include?(kind)

        @kind = kind
        @title = title
        @columns = columns
        @rows = rows
        @notes = notes
        freeze
      end

      class << self
        # A table of rows under column headings.
        def table(title, columns, rows, notes: [])
          new(kind: :table, title: title, columns: columns, rows: rows, notes: notes)
        end

        # A report: one line after another, as the panels already show.
        def report(title, lines, notes: [])
          new(kind: :report, title: title, rows: Array(lines).map { |line| [line] }, notes: notes)
        end

        # A sequence, shown in the monospace style the panels load.
        def sequence(title, bases, notes: [])
          new(kind: :sequence, title: title, rows: [[bases.to_s]], notes: notes)
        end

        # A refusal. It is a kind of its own so that a window cannot show one as
        # an ordinary answer, and so that a visual scenario can tell them apart.
        def refusal(title, reasons)
          new(kind: :refusal, title: title, rows: Array(reasons).map { |reason| [reason] })
        end
      end

      # The lines of a report or a sequence, without their row wrapper.
      def lines = @rows.map(&:first)

      # Whether the answer refuses rather than answers.
      def refusal? = @kind == :refusal

      # :call-seq:
      #   to_json(*args) -> string
      #
      # The same answer as JSON, so that what the window shows and what
      # <tt>--json</tt> prints come from one description.
      def to_json(*args) = to_h.to_json(*args)

      # The answer as a hash.
      def to_h
        { kind: @kind, title: @title, columns: @columns, rows: @rows, notes: @notes }
      end

      # One line for the status line: the title, and how much there is.
      def summary
        count = @kind == :table ? "#{@rows.length} row(s)" : "#{lines.length} line(s)"
        [@title, count, *@notes.first(1)].join(" — ")
      end
    end
  end
end
