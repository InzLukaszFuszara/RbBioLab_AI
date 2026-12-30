# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/cli"

# The window can do about a tenth of what the command line can, and the plan for
# closing that gap is written in ROADMAP.md as a window inventory. A plan that
# quietly loses a command is worse than no plan, so the inventory is read back
# here: every command the CLI understands is named by a row of it.
RSpec.describe "the plan for a complete GUI" do
  let(:roadmap) { File.read(File.expand_path("../../ROADMAP.md", __dir__), encoding: "UTF-8") }

  # The rows of the window-inventory table, as window => commands.
  let(:inventory) do
    section = roadmap.split("### Window inventory").last.to_s.split("### Still not").first.to_s
    section.lines.filter_map do |line|
      cells = line.split("|").map(&:strip)
      next unless cells.length >= 5 && cells[2].start_with?("v")

      [cells[1], cells[3].scan(/`([a-z0-9]+)`/).flatten]
    end.to_h
  end

  # +gui+ is how the window starts and +help+ is the command line's own
  # summary, so neither is a window. The plan says so in prose as well.
  let(:front_end_only) { %w[gui help] }

  it "covers every command the CLI understands" do
    covered = inventory.values.flatten
    expect(RbBioLab::CLI::COMMANDS - covered - front_end_only).to be_empty
  end

  it "names no command the CLI does not understand" do
    expect(inventory.values.flatten - RbBioLab::CLI::COMMANDS).to be_empty
  end

  it "gives each command one window, so no window overlaps another" do
    covered = inventory.values.flatten
    expect(covered.tally.select { |_, times| times > 1 }).to be_empty
  end

  it "says that no window calculates a dose for a person" do
    expect(roadmap.gsub(/\s+/, " "))
      .to include("No window of this application calculates a dose for a person")
  end

  it "says that no window sends the project anywhere" do
    expect(roadmap.gsub(/\s+/, " ")).to include("No window sends the project anywhere")
  end
end

# Two commands shared one handler name until v1.1.1: Model#command_structure was
# included after Cloning#command_structure and shadowed it, so the synthesis
# assessment could not be reached from the command line at all.
RSpec.describe RbBioLab::CLI do
  it "names each command once" do
    expect(described_class::COMMANDS.tally.select { |_, times| times > 1 }).to be_empty
  end

  it "holds command names and nothing else" do
    expect(described_class::COMMANDS).to all(match(/\A[a-z][a-z0-9]*\z/))
  end

  it "has a handler for every command" do
    cli = described_class.new(out: StringIO.new, err: StringIO.new)
    missing = described_class::COMMANDS.reject { |name| cli.respond_to?("command_#{name}", true) }
    expect(missing).to be_empty
  end

  # The scope extension of 2026-12-29 (modules 14 to 25) is a plan, and a plan
  # that quietly loses one of its own rules is worse than no plan. These are
  # the three the extension turns on, so they are read back out of the file.
  describe "the extended scope, modules 14 to 25" do
    let(:roadmap) { File.read(File.expand_path("../../ROADMAP.md", __dir__), encoding: "UTF-8") }
    let(:extension) { roadmap.split("# Scope extension: modules 14 to 25").last.to_s }

    it "plans a version for each of the twelve modules" do
      versions = extension.scan(/^## (v\d+\.\d+\.\d+) —/).flatten
      expect(versions.length).to eq(14)
      expect(versions.uniq).to eq(versions)
      expect(versions.last).to eq("v3.1.0")
    end

    it "keeps the cell type out of the settings" do
      text = extension.gsub(/\s+/, " ")
      expect(text).to include("the **cell type is the new axis of the whole application**")
      expect(text).to include("the cell type stops being a setting")
    end

    it "gives every claim an evidence level, so epigenetics is told from biohacking" do
      expect(extension).to include("Evidence::Level")
      expect(extension.gsub(/\s+/, " ")).to include("epigenetic biohacking")
    end

    it "keeps the germline refusal and the no-human-dose rule in the new modality" do
      text = extension.gsub(/\s+/, " ")
      expect(text).to include("the gate refuses a germline context here exactly as it does " \
                              "for a nuclease")
      expect(text).to include("No human dose, and no population pharmacology model of human " \
                              "patients")
    end

    it "says which third-party tools cannot be shipped" do
      text = extension.gsub(/\s+/, " ")
      expect(text).to include("NetMHCpan is a DTU academic licence and is not redistributable")
      expect(text).to include("MSFragger is academic-use-only and DIA-NN has required a paid " \
                              "licence since 1.9.2")
    end

    it "names the variant FASTA as the gap it fills" do
      expect(extension.gsub(/\s+/, " "))
        .to include("the peptides from the edited region are systematically undetectable")
    end
  end
end
