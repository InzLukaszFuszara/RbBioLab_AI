# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Runs the visual scenarios of VISUAL.md §7 and writes their artefacts under
# artifacts/visual/. Exits 1 when any scenario records an ERROR finding.
#
#   rake visual
#   rake visual SCENARIO=ribbon-tabs
#   xvfb-run -a --server-args="-screen 0 1280x800x24" rake visual
#
# The GUI scenarios open a real GTK4 window and photograph the display, so they
# need the +gtk4+ gem and a display server. Without either they are reported as
# **skipped**, never as passed: a run must not claim to have checked a window it
# never opened. The render scenarios capture headlessly and always run.

$LOAD_PATH.unshift(File.expand_path("../../lib", __dir__))

require "set"
require "rbbiolab"
require_relative "scenarios"

gui_ready = RbBioLab.gui_available?
require_relative "gui_harness" if gui_ready
gui_possible = gui_ready && Visual::GuiHarness.display?

requested = ARGV.reject { |argument| argument.start_with?("-") }
scenarios = requested.empty? ? Visual::Scenarios::ALL : requested
unknown = scenarios - Visual::Scenarios::ALL
abort("unknown scenario(s): #{unknown.join(", ")}") unless unknown.empty?

failures = []
skipped = []
ran = 0

scenarios.each do |scenario|
  if Visual::Scenarios::GUI.include?(scenario) && !gui_possible
    skipped << scenario
    next
  end

  status = Visual::Scenarios.send(scenario.tr("-", "_"))
  ran += 1
  failures << scenario if status == :failed
  puts("#{scenario}: #{status}")
end

reason = gui_ready ? "no display; run under xvfb-run" : "gtk4 bindings not installed"
skipped.each { |scenario| puts("#{scenario}: skipped (#{reason})") }

puts("#{ran} scenario(s) run, #{failures.length} failed, #{skipped.length} skipped")
exit(failures.empty? ? 0 : 1)
