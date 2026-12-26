# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "open3"
require_relative "../../lib/rbbiolab/gui/main_window"

module Visual
  # Drives a real GTK4 window and photographs it after every unit operation,
  # as VISUAL.md requires.
  #
  # The window is opened on whatever display the run has — under +xvfb-run+ in
  # CI and on a developer's own desktop — and each capture is a screenshot of
  # that X display, so the artefact is the application as the user sees it, not
  # a drawing of what it should look like.
  #
  #   harness = Visual::GuiHarness.new("ribbon-tabs", guides: ranked)
  #   harness.click("ribbon tab \"Design\"", expected: "the Design tab is showing") do
  #     harness.window.select_ribbon_tab(:design)
  #   end
  #   harness.finish
  #
  # Every capture carries two automatic findings: an ERROR when the screenshot
  # is blank, and an ERROR when the screenshot could not be taken at all, so a
  # scenario can never pass by photographing nothing.
  class GuiHarness
    # Window size used by every GUI scenario (VISUAL.md §6).
    SIZE = [1280, 800].freeze

    # Standard deviation below which a screenshot counts as blank.
    BLANK_STDDEV = 1.0

    # ImageMagick 7 renamed the tools: +magick+ where it exists, the version 6
    # names otherwise. Resolved once, because every capture shells out.
    IMAGEMAGICK = system("command -v magick > /dev/null 2>&1") ? ["magick"] : [].freeze

    # [RbBioLab::Gui::MainWindow] the window contents under test.
    attr_reader :window
    # [RbBioLab::Visual::Reporter] the reporter collecting the sequence.
    attr_reader :reporter

    # :call-seq:
    #   GuiHarness.new(scenario, project: nil, sequence: nil, guides: []) -> harness
    #
    # Opens the window and lets GTK draw it. Raises when no display is
    # available, because a GUI scenario must never silently pass without one.
    def self.display?
      !ENV["DISPLAY"].to_s.empty? || !ENV["WAYLAND_DISPLAY"].to_s.empty?
    end

    # :call-seq:
    #   GuiHarness.new(scenario, project: nil, sequence: nil, guides: []) -> harness
    def initialize(scenario, project: nil, sequence: nil, guides: [])
      raise "no display: run the visual scenarios under xvfb-run" unless self.class.display?

      @reporter = RbBioLab::Visual::Reporter.new(scenario, size: SIZE)
      @gtk_window = Gtk::Window.new
      @gtk_window.title = "RbBioLab AI #{RbBioLab::VERSION}"
      @gtk_window.set_default_size(*SIZE)
      @window = RbBioLab::Gui::MainWindow.new(project: project, sequence: sequence, guides: guides)
      @gtk_window.child = @window.root
      @gtk_window.present
      pump
    end

    # Lets GTK process its events and X catch up with the drawing.
    def pump(rounds = 25)
      context = GLib::MainContext.default
      rounds.times do
        context.iteration(false) while context.pending?
        sleep(0.01)
      end
    end

    # :call-seq:
    #   click(operation, expected:, widget: nil) { ... } -> hash
    #
    # Performs a mouse unit operation and captures the frame after it.
    def click(operation, expected:, widget: nil, &)
      step(:mouse, operation, expected: expected, widget: widget, &)
    end

    # :call-seq:
    #   key(operation, expected:, widget: nil) { ... } -> hash
    #
    # Performs a keyboard unit operation and captures the frame after it.
    def key(operation, expected:, widget: nil, &)
      step(:keyboard, operation, expected: expected, widget: widget, &)
    end

    # :call-seq:
    #   step(kind, operation, expected:, widget: nil) { ... } -> hash
    #
    # Runs the block as one unit operation, then captures and inspects the
    # frame.
    def step(kind, operation, expected:, widget: nil)
      yield if block_given?
      pump
      png, error = screenshot

      if png.nil?
        entry = @reporter.capture(kind, operation, expected: expected,
                                                   png: String.new, widget: widget)
        @reporter.finding(:ERROR, "screenshot failed: #{error}")
        return entry
      end

      entry = @reporter.capture(kind, operation, expected: expected, png: png, widget: widget)
      @reporter.finding(:ERROR, "frame is blank") if blank?(png)
      entry
    end

    # Attaches a finding to the step just captured.
    def finding(severity, text) = @reporter.finding(severity, text)

    # :call-seq:
    #   expect_text(text, where:) -> hash
    #
    # Records whether a string the step promised is present in the widget tree:
    # INFO when it is, ERROR when it is not. The check reads the widgets rather
    # than the pixels, and the screenshot beside it is what a reviewer uses to
    # confirm that the text is also legible.
    def expect_text(text, where:)
      if labels.any? { |label| label.include?(text) }
        finding(:INFO, "#{where} shows #{text.inspect}")
      else
        finding(:ERROR, "#{where} does not show #{text.inspect}")
      end
    end

    # Every label and button caption the window has displayed, used by
    # #expect_text. It comes from the window's own record rather than from a
    # walk of the GTK tree, which is both faster and safe to call while the
    # toolkit is mid-layout.
    def labels = @window.texts

    # Finishes the sequence and returns +:passed+ or +:failed+.
    def finish
      status = @reporter.finish
      @gtk_window.destroy
      pump(5)
      status
    end

    private

    # A PNG of the current display, or <tt>[nil, reason]</tt>.
    def screenshot
      converter = (IMAGEMAGICK + ["convert"]).join(" ")
      png, status = Open3.capture2("sh", "-c", "xwd -root -silent | #{converter} xwd:- png:-",
                                   binmode: true)
      return [nil, "xwd/convert exited #{status.exitstatus}"] unless status.success?
      return [nil, "empty screenshot"] if png.empty?

      [png, nil]
    end

    # Whether a frame carries no visible content.
    def blank?(png)
      out, status = Open3.capture2(*IMAGEMAGICK, "identify", "-format", "%[standard-deviation]",
                                   "png:-", stdin_data: png, binmode: true)
      return false unless status.success?

      out.to_f < BLANK_STDDEV
    end
  end
end
