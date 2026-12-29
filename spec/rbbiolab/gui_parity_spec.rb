# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/cli"
require "rbbiolab/gui/windows"
require "rbbiolab/gui/commands"
require "rbbiolab/gui/shortcuts"

# v2.0.0 is the version where the window reaches everything the command line
# reaches. "Everything" is a claim that rots the moment someone adds a command,
# so it is a test: Windows::COVERS says which CLI command each window carries
# out, and these examples hold it against the CLI, against the ribbon and
# against the roadmap's own inventory.
RSpec.describe "parity between the window and the command line" do
  let(:covers) { RbBioLab::Gui::Windows::COVERS }
  let(:front_end_only) { RbBioLab::Gui::Windows::FRONT_END_ONLY }

  it "has a window for every command the CLI understands" do
    missing = RbBioLab::CLI::COMMANDS - covers.values.flatten - front_end_only
    expect(missing).to be_empty, "no window carries out: #{missing.join(", ")}"
  end

  it "names no command the CLI does not understand" do
    expect(covers.values.flatten - RbBioLab::CLI::COMMANDS).to be_empty
  end

  it "gives each command one window" do
    expect(covers.values.flatten.tally.select { |_, times| times > 1 }).to be_empty
  end

  it "points every entry at a ribbon command that really has a window" do
    covers.each_key do |id|
      expect(RbBioLab::Gui::Ribbon.commands.map { |c| c[:id] }).to include(id)
      expect(RbBioLab::Gui::Windows.for(id)).to respond_to(:run)
    end
  end

  it "leaves no ribbon command answering nothing" do
    expect(RbBioLab::Gui::Commands.runnable.length)
      .to eq(RbBioLab::Gui::Ribbon.commands.length)
  end

  # gui starts the window and help is the command line's own summary. Neither
  # is work a window could do, and the roadmap says so in prose as well.
  it "excludes only the two front-end commands" do
    expect(front_end_only).to contain_exactly("gui", "help")
  end

  # The roadmap's inventory and the table in the code are two statements of
  # the same thing, written a week apart. They have to agree, or one of them
  # is telling the reader something that is not true.
  it "agrees with the window inventory in the roadmap" do
    roadmap = File.read(File.expand_path("../../ROADMAP.md", __dir__), encoding: "UTF-8")
    section = roadmap.split("### Window inventory").last.to_s.split("### Still not").first.to_s
    planned = section.lines.flat_map do |line|
      cells = line.split("|").map(&:strip)
      cells.length >= 5 && cells[2].start_with?("v") ? cells[3].scan(/`([a-z0-9]+)`/).flatten : []
    end
    expect(planned.sort).to eq(covers.values.flatten.sort)
  end

  describe "keyboard access" do
    it "reaches every command, by an accelerator or through the search" do
      RbBioLab::Gui::Ribbon.commands.each do |command|
        expect(RbBioLab::Gui::Shortcuts).to be_reachable(command[:id])
        expect(RbBioLab::Gui::Shortcuts.matches(command[:label])).to include(command)
      end
    end

    it "binds no accelerator twice" do
      keys = RbBioLab::Gui::Shortcuts::ACCELERATORS.values
      expect(keys.tally.select { |_, times| times > 1 }).to be_empty
      expect(keys).not_to include(RbBioLab::Gui::Shortcuts::SEARCH)
    end

    it "offers every command when nothing has been typed" do
      expect(RbBioLab::Gui::Shortcuts.matches("").length)
        .to eq(RbBioLab::Gui::Ribbon.commands.length)
    end

    it "finds a window by the name the command line uses for it" do
      expect(RbBioLab::Gui::Shortcuts.matches("offtargets").map { |c| c[:id] })
        .to include(:scan_offtargets)
    end
  end
end
