# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/file_dialog"

# The chooser behind Open and Save.
#
# Most of this file is about one bug: up to v2.0.0 the window asked a chooser
# that nothing ever installed, so every Open and Save answered "…was
# cancelled." and no dialog appeared. The parts that need GTK are driven for
# real by the `file-dialog` visual scenario; what can be checked without a
# display is checked here, including that the application still installs the
# chooser, because that one missing line is the whole of what went wrong.
RSpec.describe RbBioLab::Gui::FileDialog do
  let(:application_source) do
    File.read(File.expand_path("../../lib/rbbiolab/gui/application.rb", __dir__),
              encoding: "UTF-8")
  end

  it "installs a chooser on the window it builds" do
    expect(application_source).to include("@main_window.file_chooser = FileDialog.chooser(window)")
  end

  it "names every kind of file the window can open" do
    expect(RbBioLab::Gui::FileHost::FILTERS.keys - described_class::LABELS.keys).to be_empty
  end

  it "says in the title what is being opened or saved" do
    expect(described_class.title(:fasta, :open)).to eq("Open a FASTA file")
    expect(described_class.title(:project, :save)).to eq("Save a project file")
  end

  it "falls back to the kind's own name for a kind with no label" do
    expect(described_class.title(:invented, :open)).to eq("Open a invented file")
  end
end
