# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab/gui/validation_windows"
require "rbbiolab/gui/document"

# What each window of the Validation tab asks for, and what it answers.
#
# The traces here are built as tables rather than as ABIF files: the ABIF
# reader has its own specs, and what is checked here is the window's own job —
# that a rate is never shown without the reads or the fit behind it.
RSpec.describe RbBioLab::Gui::ValidationWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:amplicon) { ("ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGG" * 2)[0, 80] }
  let(:cut) { 40 }

  def trace_text(sequence)
    rows = sequence.each_char.map do |base|
      ([0] + RbBioLab::Assay::Sanger::CHANNELS.map { |c| c.to_s == base ? 900 : 20 }).join(",")
    end
    (["scan,G,A,T,C"] + rows).join("\n")
  end

  def fastq_file(directory, reads)
    path = File.join(directory, "reads.fastq")
    File.write(path, reads.flat_map.with_index do |bases, index|
      ["@read#{index}", bases, "+", "I" * bases.length]
    end.join("\n"))
    path
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  # A FASTQ can hold a great many reads; a trace or a table cannot.
  it "runs the amplicon window off the main loop and the rest in the window" do
    expect(described_class.long?(:amplicon, document)).to be(true)
    (described_class::ASKS.keys - [:amplicon]).each do |id|
      expect(described_class.long?(id, document)).to be(false)
    end
  end

  describe "the Sanger import" do
    it "shows the fit quality beside the decomposition" do
      Dir.mktmpdir do |dir|
        paths = %w[control sample].map do |name|
          File.join(dir, "#{name}.csv").tap { |path| File.write(path, trace_text(amplicon)) }
        end
        result = described_class.run(:tide, document, control: paths.first, trace: paths.last,
                                                      position: cut)
        expect(result.title).to match(/edited/)
        expect(result.notes.join(" ")).to match(/Fit: R² .*upstream aberrance/)
      end
    end

    # Some sequencers export a scan table instead of an ABIF file; the window
    # takes either, decided by the file rather than by a setting.
    it "reads a scan table as well as an ABIF file" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "trace.csv")
        File.write(path, trace_text(amplicon))
        expect(described_class.read_trace(path).to_s).to include(amplicon[0, 20])
      end
    end
  end

  describe "the cleavage assay" do
    it "gives the indel estimate with the share of the lane it rests on" do
      result = described_class.run(:cleavage, document, bands: [1000.0, 300.0, 200.0])
      expect(result.title).to match(/% indel/)
      expect(result.lines.join(" ")).to include("of the lane was cleaved")
    end

    it "asks for the cleaved bands rather than guessing at them" do
      expect { described_class.run(:cleavage, document, bands: [1000.0]) }
        .to raise_error(RbBioLab::Error, /cleaved band/)
    end
  end

  # An editing rate without its denominator is a number a reader will quote.
  describe "amplicon NGS" do
    it "shows the rate with the reads it was counted from" do
      Dir.mktmpdir do |dir|
        edited = amplicon[0, 38] + amplicon[41..]
        path = fastq_file(dir, ([amplicon] * 60) + ([edited] * 40))
        result = described_class.run(:amplicon, document, fastq: path, amplicon: amplicon,
                                                          position: cut)
        expect(result.title).to match(/% edited of \d+ read\(s\)/)
        expect(result.notes.join(" ")).to match(/read\(s\) analysed, \d+ discarded/)
      end
    end

    it "says where to find the amplicon rather than inventing one" do
      Dir.mktmpdir do |dir|
        path = fastq_file(dir, [amplicon])
        expect { described_class.run(:amplicon, document, fastq: path, position: cut) }
          .to raise_error(RbBioLab::Error, /amplicon's bases/)
      end
    end
  end

  describe "structural variants" do
    it "reports how many alignments it saw, so a share has a denominator" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "alignments.csv")
        File.write(path, <<~CSV)
          chromosome,start,stop,mate,mate_start
          11,5226000,5226100,,
          11,5226000,5226100,,
          11,5226000,5226100,11,5240000
        CSV
        result = described_class.run(:structural, document, table: path, position: 5_226_050)
        expect(result.title).to match(/of 3 alignment\(s\)/)
      end
    end

    it "says the table is empty rather than reporting nothing found" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "empty.csv")
        File.write(path, "# nothing here\n")
        expect { described_class.run(:structural, document, table: path, position: 10) }
          .to raise_error(RbBioLab::Error, /no alignments/)
      end
    end
  end

  describe "the p53 response" do
    it "says whether the surviving pool looks selected, either way" do
      result = described_class.run(:p53, document, expression: { "CDKN1A" => 4.0, "MDM2" => 3.0 })
      expect(result.title).to match(/p53/)
      expect(result.notes.join(" ")).to match(/selected/)
    end
  end

  describe "the functional readout" do
    it "gives the statistic and the effect size, not a verdict alone" do
      result = described_class.run(:readout, document, edited: [1.0, 1.1, 0.9],
                                                       control_values: [2.0, 2.1, 1.9])
      expect(result.lines.join(" ")).to include("Welch t", "Hedges g")
    end
  end
end
