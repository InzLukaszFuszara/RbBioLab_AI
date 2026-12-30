# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "rbbiolab/gui/multiomic_windows"
require "rbbiolab/gui/windows"
require "rbbiolab/gui/document"

# The window added in v3.3.0: the modified bases a basecaller wrote into the
# reads, read back from an alignment the user points at.
RSpec.describe RbBioLab::Gui::MultiomicWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:example) { File.join(EXAMPLES, "HBB_methylation.sam") }

  def run(values)
    described_class.run(:modified, document, values)
  end

  it "is a window of its own, covering the modified command" do
    expect(described_class::ASKS).to include(:modified)
    expect(RbBioLab::Gui::Windows::COVERS[:modified]).to eq(%w[modified])
  end

  it "asks for the alignment and will not run without it" do
    expect(described_class::ASKS[:modified][:required]).to eq(%i[alignment])
  end

  it "counts the three answers in the title, no call among them" do
    expect(run({ alignment: example }).title)
      .to match(/\d+ modified, \d+ unmodified, \d+ no call, from 4 read\(s\)/)
  end

  it "lists each call with the strand and the probability behind it" do
    result = run({ alignment: example })
    expect(result.columns).to eq(%w[READ POSITION STRAND PROBABILITY CALL MODIFICATION])
    expect(result.rows.first).to include("5-methylcytosine")
  end

  it "draws the reads as the methylation map would, dots and all" do
    notes = run({ alignment: example }).notes
    expect(notes).to include(a_string_matching(/\APositions  \d/))
    expect(notes.grep(/\ARead       [.01]+\z/).length).to eq(4)
  end

  it "takes a stricter threshold from the field, turning calls into no calls" do
    strict = run({ alignment: example, call_threshold: 0.99 })
    expect(strict.title).to match(/0 unmodified/)
  end

  it "says the call belongs to the basecaller rather than to this window" do
    expect(run({ alignment: example }).notes)
      .to include(a_string_matching(/basecaller's, read back/))
  end

  it "shows the field's declared threshold before anything is typed" do
    expect(described_class.form(:modified, document).value(:call_threshold)).to eq(0.8)
  end
end
