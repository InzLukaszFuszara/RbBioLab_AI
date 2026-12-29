# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/parameters"
require "rbbiolab/cli"

RSpec.describe RbBioLab::Parameters do
  it "declares each key once" do
    keys = described_class.all.map { |parameter| parameter[:key] }
    expect(keys.tally.select { |_, times| times > 1 }).to be_empty
  end

  # Until v1.1.1 --sample named both a Sanger trace and a VCF sample, --cells
  # both a reaction size and a cell population, and --evidence both a list and
  # a file. Whichever was declared last won, which is how a flag documented in
  # the help text did something else entirely.
  it "declares each flag once" do
    flags = described_class.all.map { |parameter| parameter[:flag] }
    expect(flags.tally.select { |_, times| times > 1 }).to be_empty
  end

  it "gives every parameter a kind the window can build a field from" do
    kinds = described_class.all.map { |parameter| parameter[:kind] }.uniq
    expect(kinds - described_class::KINDS).to be_empty
  end

  it "gives every parameter help text and an argument name where it takes one" do
    described_class.all.each do |parameter|
      expect(parameter[:help]).to be_a(String), "#{parameter[:key]} has no help"
      next if parameter[:kind] == :flag

      expect(parameter[:arg]).to be_a(String), "#{parameter[:key]} names no argument"
    end
  end

  it "starts a command from the defaults the parser used to set, and no others" do
    expect(described_class.defaults).to eq(nuclease: "SpCas9", max_mismatches: 3, json: false)
  end

  describe "the value a field or a flag produces" do
    it "reads a whole number" do
      expect(described_class.convert(:max_mismatches, "4")).to eq(4)
    end

    it "refuses a word where a number belongs, naming the flag" do
      expect { described_class.convert(:max_mismatches, "three") }
        .to raise_error(RbBioLab::ValidationError, /--max-mismatches takes a whole number/)
    end

    it "reads a list, without the spaces someone typed after the commas" do
      expect(described_class.convert(:evidence, "functional, rescue")).to eq(%w[functional rescue])
    end

    it "reads NAME=VALUE pairs, leaving an = in the value alone" do
      expect(described_class.convert(:containers, "cutadapt=image@sha256:abc"))
        .to eq("cutadapt" => "image@sha256:abc")
    end

    it "reads measured tissue values as numbers" do
      expect(described_class.convert(:expression, "HBB=2.5,HBG1=0.5"))
        .to eq("HBB" => 2.5, "HBG1" => 0.5)
    end
  end

  it "refuses a key it does not declare" do
    expect { described_class.fetch(:nonesuch) }
      .to raise_error(RbBioLab::UnknownComponentError, /nonesuch/)
  end

  # The command line is the reason the table exists: both front ends read it.
  describe "the command line built from it" do
    let(:cli) { RbBioLab::CLI.new(out: StringIO.new, err: StringIO.new) }

    it "parses a flag of every kind into the value the command reads" do
      options = cli.send(:parse, ["--fasta", "t.fa", "--top", "5", "--offline",
                                  "--evidence", "functional", "--weight", "3.2"])
      expect(options).to include(fasta: "t.fa", top: 5, offline: true,
                                 evidence: ["functional"], weight: 3.2)
    end

    it "keeps --not-cell-autonomous meaning that something is not so" do
      expect(cli.send(:parse, ["--not-cell-autonomous"])).to include(cell_autonomous: false)
    end

    it "lists every flag in the help text" do
      text = cli.send(:help_options)
      described_class.all.each do |parameter|
        expect(text).to include(parameter[:flag]), "#{parameter[:flag]} is not in the help text"
      end
    end
  end
end
