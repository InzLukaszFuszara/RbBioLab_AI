# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "digest"
require "fileutils"
require "json"
require "time"
require_relative "../errors"

module RbBioLab
  # Visual testing: PNG screenshot sequences described to an AI reviewer as
  # INFO / WARNING / ERROR findings. The rules are in VISUAL.md; this module
  # implements them.
  module Visual
    # Severities a finding can carry, in increasing order.
    SEVERITIES = %i[INFO WARNING ERROR].freeze

    # Kinds of unit operation that produce a step.
    OPERATION_KINDS = %i[mouse keyboard render].freeze

    # Records one scenario: a numbered sequence of PNG captures, each with the
    # state it was supposed to show and the findings made about it.
    #
    #   reporter = RbBioLab::Visual::Reporter.new("guide-table-sorting")
    #   reporter.capture(:mouse, "click column header \"Off-target score\"",
    #                    expected: "rows sorted ascending; 128 rows", png: bytes)
    #   reporter.finding(:INFO, "sort indicator rendered, ascending")
    #   reporter.finish  # => :passed or :failed
    #
    # A step with an ERROR finding fails the scenario. A WARNING is recorded and
    # the run continues.
    class Reporter
      # Default window size used by visual runs, from VISUAL.md §6.
      DEFAULT_SIZE = [1280, 800].freeze

      # [String] scenario slug, used as the artefact directory name.
      attr_reader :scenario
      # [String] directory the sequence is written to.
      attr_reader :directory
      # [Array<Hash>] the steps recorded so far.
      attr_reader :steps
      # [Integer] how many significant render frames pass between render captures.
      attr_accessor :significant_frame_interval

      # :call-seq:
      #   Reporter.new(scenario, root: "artifacts/visual", size: DEFAULT_SIZE) -> reporter
      #
      # Starts a sequence for +scenario+. The directory is created and emptied.
      def initialize(scenario, root: File.join("artifacts", "visual"), size: DEFAULT_SIZE,
                     significant_frame_interval: 10)
        @scenario = scenario.to_s
        @directory = File.join(root, @scenario)
        @size = size
        @significant_frame_interval = significant_frame_interval
        @steps = []
        @frames_since_capture = 0
        FileUtils.rm_rf(@directory)
        FileUtils.mkdir_p(@directory)
      end

      # :call-seq:
      #   capture(kind, operation, expected:, png:, widget: nil) -> hash
      #
      # Records one step: writes the PNG and appends the entry. +kind+ is one of
      # OPERATION_KINDS, +operation+ describes the unit operation, +expected+ is
      # the state the image should show, and +png+ is the image bytes. Raises
      # Error for an unknown kind.
      def capture(kind, operation, expected:, png:, widget: nil)
        raise Error, "unknown operation kind #{kind.inspect}" unless OPERATION_KINDS.include?(kind.to_sym)

        index = @steps.length + 1
        file = format("%04d_%s.png", index, slug(operation))
        File.binwrite(File.join(@directory, file), png)

        step = {
          index: index, kind: kind.to_sym, operation: operation.to_s,
          expected: expected.to_s, widget: widget, file: file,
          size: png_size(png) || @size, sha256: Digest::SHA256.hexdigest(png),
          captured_at: Time.now.utc.iso8601, findings: []
        }
        @steps << step
        step
      end

      # :call-seq:
      #   render_frame(operation, expected:, png:, frame_index:) -> hash or nil
      #
      # Offers a render frame. A frame is captured only every
      # #significant_frame_interval significant frames, as VISUAL.md §1 requires;
      # the other frames are counted and dropped, and +nil+ is returned.
      def render_frame(operation, expected:, png:, frame_index: nil)
        @frames_since_capture += 1
        return nil unless @frames_since_capture >= @significant_frame_interval

        @frames_since_capture = 0
        detail = frame_index ? "#{operation} (frame #{frame_index})" : operation
        capture(:render, detail, expected: expected, png: png)
      end

      # :call-seq:
      #   finding(severity, text, step: nil) -> hash
      #
      # Attaches a finding to the current step, or to the step with index
      # +step+. Raises Error for an unknown severity or when no step exists yet.
      def finding(severity, text, step: nil)
        level = severity.to_s.upcase.to_sym
        raise Error, "unknown severity #{severity.inspect}" unless SEVERITIES.include?(level)

        target = step ? @steps.find { |s| s[:index] == step } : @steps.last
        raise Error, "no step to attach the finding to" if target.nil?

        entry = { severity: level, text: text.to_s }
        target[:findings] << entry
        entry
      end

      # Every finding of the sequence with the index of its step.
      def findings
        @steps.flat_map { |s| s[:findings].map { |f| f.merge(step: s[:index]) } }
      end

      # Findings of one severity.
      def findings_of(severity)
        level = severity.to_s.upcase.to_sym
        findings.select { |f| f[:severity] == level }
      end

      # True when any ERROR finding was recorded.
      def failed? = !findings_of(:ERROR).empty?

      # :call-seq:
      #   describe_for_ai(step) -> string
      #
      # The step rendered as the review block specified in VISUAL.md §4: header,
      # operation, expected state, image, then one line per finding.
      def describe_for_ai(step)
        step = @steps.find { |s| s[:index] == step } if step.is_a?(Integer)
        raise Error, "no such step" if step.nil?

        lines = [
          format("STEP %04d  kind=%s  scenario=%s", step[:index], step[:kind], @scenario),
          "operation: #{step[:operation]}",
          "expected:  #{step[:expected]}",
          "image:     #{step[:file]} (#{step[:size].join("x")})"
        ]
        lines << "widget:    #{step[:widget]}" if step[:widget]
        lines << "findings:"
        lines.concat(step[:findings].map { |f| format("  %-7s %s", f[:severity], f[:text]) })
        lines << "  (none recorded)" if step[:findings].empty?
        "#{lines.join("\n")}\n"
      end

      # The whole sequence as review blocks, in order.
      def describe_all = @steps.map { |s| describe_for_ai(s) }.join("\n")

      # :call-seq:
      #   finish -> :passed or :failed
      #
      # Writes <tt>sequence.json</tt> and <tt>report.md</tt> and returns the run
      # status. Any ERROR finding makes the status <tt>:failed</tt>.
      def finish
        File.write(File.join(@directory, "sequence.json"), "#{JSON.pretty_generate(summary)}\n")
        File.write(File.join(@directory, "report.md"), report)
        failed? ? :failed : :passed
      end

      # Machine-readable summary written to <tt>sequence.json</tt>.
      def summary
        {
          scenario: @scenario, size: @size,
          significant_frame_interval: @significant_frame_interval,
          status: failed? ? "failed" : "passed",
          counts: SEVERITIES.to_h { |s| [s.to_s.downcase, findings_of(s).length] },
          steps: @steps
        }
      end

      # Markdown report written to <tt>report.md</tt>.
      def report
        header = [
          "# Visual report — #{@scenario}",
          "",
          "Status: **#{failed? ? "FAILED" : "PASSED"}** · " \
          "#{findings_of(:ERROR).length} error(s), #{findings_of(:WARNING).length} warning(s), " \
          "#{findings_of(:INFO).length} info",
          "",
          "```"
        ]
        "#{(header + [describe_all.rstrip, "```", ""]).join("\n")}\n"
      end

      private

      # Turns an operation description into a file-name slug.
      # The width and height written in a PNG's header, so a step records the
      # size of the image it captured rather than the scenario's default. A
      # buffer that is not a PNG gives +nil+, and the default stands.
      def png_size(png)
        return nil unless png.to_s.byteslice(1, 3) == "PNG"

        png.to_s.byteslice(16, 8).unpack("N2")
      end

      def slug(text)
        text.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")[0, 48]
      end
    end
  end
end
