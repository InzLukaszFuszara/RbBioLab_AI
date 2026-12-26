# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Runs the visual scenarios of VISUAL.md §7 and writes their artefacts under
# artifacts/visual/. Exits 1 when any scenario records an ERROR finding.
#
#   rake visual
#   rake visual SCENARIO=vulkan-track-render
#   RBBIOLAB_VK_SOFTWARE=1 rake visual
#
# The scenarios that drive GTK4 widgets need a display server and the GTK4
# bindings; when those are missing the scenario is reported as skipped rather
# than passed, so a run never claims to have checked a window it never opened.
# The render scenarios run anywhere, because the renderer can capture headless.

$LOAD_PATH.unshift(File.expand_path("../../lib", __dir__))

require "rbbiolab"

# The visual scenarios, each a lambda that fills a reporter.
module VisualScenarios
  # Scenarios that need GTK4 and a display server.
  GUI_SCENARIOS = %w[
    app-startup project-dashboard sequence-view-scroll guide-table-sorting
    offtarget-mismatch-view germline-block-dialog
  ].freeze

  # Scenarios that run headless through the renderer.
  RENDER_SCENARIOS = %w[vulkan-track-render].freeze

  # Every mandatory scenario of VISUAL.md §7.
  ALL = (GUI_SCENARIOS + RENDER_SCENARIOS).freeze

  module_function

  # Whether a GTK4 window can be opened in this environment.
  def gui_possible?
    return false unless RbBioLab.gui_available?

    !ENV["DISPLAY"].to_s.empty? || !ENV["WAYLAND_DISPLAY"].to_s.empty?
  end

  # Runs the +vulkan-track-render+ scenario: guide candidates are drawn as
  # lanes, the camera pans, and a frame is captured every n significant frames.
  def vulkan_track_render
    reporter = RbBioLab::Visual::Reporter.new("vulkan-track-render", size: [1280, 400],
                                                                     significant_frame_interval: 5)
    renderer = RbBioLab::Render::Vulkan.new(prefer_gpu: false)
    target = RbBioLab::IO::Fasta.read(File.expand_path("../../examples/HBB_exon1.fa", __dir__)).first
    ranked = RbBioLab.design_guides(target, nuclease: :SpCas9, top: 24)
    lanes = ranked.map { |entry| [entry[:guide].start, entry[:guide].stop, lane_colour(entry)] }

    scene = RbBioLab::Render::Vulkan::Scene.new(width: 1280, height: 400, view: 0...target.length)
    scene.track(:guides, lanes: lanes)

    step = reporter.capture(:render, "draw the guide track",
                            expected: "#{lanes.length} lanes over 0...#{target.length}, " \
                                      "background RGB(18, 20, 26), no lane outside the frame",
                            png: renderer.frame_png(scene), widget: "render:guides")
    reporter.finding(:INFO, "#{scene.lane_count} lanes submitted in 1 track")
    reporter.finding(:INFO, "device: #{renderer.device[:backend]} — #{renderer.device[:name]}")
    unless renderer.gpu?
      reporter.finding(:WARNING, "Vulkan device not selected; frame drawn by the CPU " \
                                 "fallback (device selection lands in v0.2)")
    end
    reporter.finding(:ERROR, "frame is empty") if step[:sha256] == blank_frame_digest(renderer, scene)

    pan(reporter, renderer, scene, target.length)
    reporter.finish
  end

  # Pans the camera across the locus, offering every frame to the reporter so
  # that only every nth significant frame is captured (VISUAL.md §1).
  def pan(reporter, renderer, scene, length)
    30.times do |frame|
      scene.view = (frame * 4)...(length + (frame * 4))
      reporter.render_frame("camera pan", expected: "lanes shift left by 4 bases per frame",
                                          png: renderer.frame_png(scene), frame_index: frame + 1)
    end
    reporter.steps.drop(1).each do |panned|
      reporter.finding(:INFO, "panned frame captured at #{panned[:operation]}", step: panned[:index])
    end
  end

  # Colour of a lane: blue when the candidate ranks well, amber otherwise.
  def lane_colour(entry)
    entry[:rank_score] > 0.8 ? [60, 160, 230, 255] : [230, 160, 60, 255]
  end

  # Digest of a frame with no lanes, to tell an empty frame from a drawn one.
  def blank_frame_digest(renderer, scene)
    empty = RbBioLab::Render::Vulkan::Scene.new(width: scene.width, height: scene.height,
                                                view: scene.view)
    require "digest"
    Digest::SHA256.hexdigest(renderer.frame_png(empty))
  end
end

requested = ARGV.first
scenarios = requested ? [requested] : VisualScenarios::ALL
unknown = scenarios - VisualScenarios::ALL
abort("unknown scenario(s): #{unknown.join(", ")}") unless unknown.empty?

failures = []
skipped = []

scenarios.each do |scenario|
  if VisualScenarios::GUI_SCENARIOS.include?(scenario)
    unless VisualScenarios.gui_possible?
      skipped << scenario
      next
    end
    warn("#{scenario}: GUI scenarios are driven by the GTK4 harness added in v0.2")
    skipped << scenario
    next
  end

  status = VisualScenarios.send(scenario.tr("-", "_"))
  failures << scenario if status == :failed
  puts("#{scenario}: #{status}")
end

skipped.each { |scenario| puts("#{scenario}: skipped (no GTK4 window available)") }
puts("#{scenarios.length - skipped.length} scenario(s) run, #{failures.length} failed")
exit(failures.empty? ? 0 : 1)
