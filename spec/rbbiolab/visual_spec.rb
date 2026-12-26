# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"

RSpec.describe RbBioLab::Visual do
  # The rules under test are written in VISUAL.md.
  let(:png) { RbBioLab::Render::Png.solid(4, 4, [10, 20, 30, 255]) }

  around do |example|
    Dir.mktmpdir { |dir| @root = dir and example.run }
  end

  def reporter(scenario = "demo-scenario", **options)
    RbBioLab::Visual::Reporter.new(scenario, root: @root, **options)
  end

  describe RbBioLab::Visual::Reporter do
    it "numbers captures from one and slugs the operation into the file name" do
      step = reporter.capture(:mouse, 'click column header "Off-target score"',
                              expected: "rows sorted ascending", png: png)
      expect(step[:index]).to eq(1)
      expect(step[:file]).to eq("0001_click-column-header-off-target-score.png")
    end

    it "writes the PNG into the scenario directory" do
      run = reporter
      step = run.capture(:keyboard, "press Return", expected: "filter applied", png: png)
      expect(File.binread(File.join(run.directory, step[:file]))).to eq(png)
    end

    it "rejects an unknown operation kind" do
      expect { reporter.capture(:telepathy, "think", expected: "x", png: png) }
        .to raise_error(RbBioLab::Error, /unknown operation kind/)
    end

    it "captures only every nth significant render frame" do
      run = reporter("render", significant_frame_interval: 3)
      results = (1..7).map do |frame|
        run.render_frame("camera pan", expected: "tracks visible", png: png, frame_index: frame)
      end
      expect(results.compact.length).to eq(2)
      expect(run.steps.first[:operation]).to match(/frame 3/)
    end

    it "rejects an unknown severity" do
      run = reporter
      run.capture(:mouse, "click", expected: "x", png: png)
      expect { run.finding(:FATAL, "boom") }.to raise_error(RbBioLab::Error, /unknown severity/)
    end

    it "refuses a finding when nothing has been captured" do
      expect { reporter.finding(:INFO, "nothing yet") }
        .to raise_error(RbBioLab::Error, /no step to attach/)
    end

    it "passes a run with only INFO and WARNING findings" do
      run = reporter
      run.capture(:mouse, "click", expected: "x", png: png)
      run.finding(:INFO, "state as expected")
      run.finding(:WARNING, "header truncated at 1280 px")
      expect(run.finish).to eq(:passed)
      expect(run).not_to be_failed
    end

    it "fails a run with an ERROR finding" do
      run = reporter
      run.capture(:render, "draw tracks", expected: "128 lanes", png: png)
      run.finding(:ERROR, "frame is blank")
      expect(run.finish).to eq(:failed)
    end

    it "describes a step for the AI reviewer in the VISUAL.md format" do
      run = reporter("guide-table-sorting")
      run.capture(:mouse, 'click column header "Off-target score"',
                  expected: "rows sorted ascending by off-target score; row count unchanged (128)",
                  png: png, widget: "rbbiolab-guide-table")
      run.finding(:INFO, "sort indicator rendered, ascending")
      run.finding(:WARNING, 'header label truncated to "Off-target sc..."')

      text = run.describe_for_ai(1)
      expect(text).to include("STEP 0001  kind=mouse  scenario=guide-table-sorting")
      expect(text).to include("expected:  rows sorted ascending")
      expect(text).to include("widget:    rbbiolab-guide-table")
      expect(text).to include("  INFO    sort indicator rendered, ascending")
      expect(text).to include("  WARNING header label truncated")
    end

    it "writes sequence.json and report.md on finish" do
      run = reporter
      run.capture(:mouse, "click", expected: "x", png: png)
      run.finding(:INFO, "ok")
      run.finish

      summary = JSON.parse(File.read(File.join(run.directory, "sequence.json")))
      expect(summary["status"]).to eq("passed")
      expect(summary["counts"]).to eq("info" => 1, "warning" => 0, "error" => 0)
      expect(summary["steps"].first["sha256"]).to eq(Digest::SHA256.hexdigest(png))
      expect(File.read(File.join(run.directory, "report.md"))).to include("Status: **PASSED**")
    end
  end

  describe RbBioLab::Visual::Diff do
    let(:baseline) { [20, 20, 20, 255].pack("C4") * 100 }

    it "reports an identical frame as INFO" do
      result = described_class.compare(baseline, baseline.dup, width: 10, height: 10)
      expect(result[:severity]).to eq(:INFO)
      expect(result[:changed_pixels]).to eq(0)
    end

    it "tolerates a difference inside the channel tolerance" do
      actual = [24, 20, 20, 255].pack("C4") * 100
      expect(described_class.compare(baseline, actual, width: 10, height: 10)[:severity]).to eq(:INFO)
    end

    it "warns above two per cent of the image" do
      actual = baseline.dup
      3.times { |i| actual[i * 4, 4] = [255, 0, 0, 255].pack("C4") }
      expect(described_class.compare(baseline, actual, width: 10, height: 10)[:severity]).to eq(:WARNING)
    end

    it "errors above ten per cent of the image" do
      actual = baseline.dup
      20.times { |i| actual[i * 4, 4] = [255, 0, 0, 255].pack("C4") }
      expect(described_class.compare(baseline, actual, width: 10, height: 10)[:severity]).to eq(:ERROR)
    end

    it "errors on any change inside a critical region" do
      actual = baseline.dup
      actual[0, 4] = [255, 0, 0, 255].pack("C4")
      result = described_class.compare(baseline, actual, width: 10, height: 10,
                                                         critical_regions: [[0, 0, 2, 2]])
      expect(result[:severity]).to eq(:ERROR)
      expect(result[:regions]).to eq([[0, 0, 2, 2]])
    end

    it "errors when the frame size changed" do
      result = described_class.compare(baseline, baseline + baseline, width: 10, height: 10)
      expect(result[:severity]).to eq(:ERROR)
      expect(result[:note]).to match(/buffer size changed/)
    end
  end
end
