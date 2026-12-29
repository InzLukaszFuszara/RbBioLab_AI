# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rbbiolab/gui/validation_windows"
require "rbbiolab/gui/document"

AMPLICON = ("ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGG" * 2)[0, 80].freeze

def validation_window(id, values)
  RbBioLab::Gui::ValidationWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def in_directory
  @directory ||= Dir.mktmpdir
  yield @directory
end

When("I analyse an amplicon run of {int} unedited and {int} edited reads") do |clean, edited|
  in_directory do |dir|
    path = File.join(dir, "reads.fastq")
    cut = AMPLICON[0, 38] + AMPLICON[41..]
    reads = ([AMPLICON] * clean) + ([cut] * edited)
    File.write(path, reads.flat_map.with_index do |bases, index|
      ["@read#{index}", bases, "+", "I" * bases.length]
    end.join("\n"))
    @result = validation_window(:amplicon, fastq: path, amplicon: AMPLICON, position: 40)
  end
end

Then("the rate is shown with the number of reads analysed and discarded") do
  expect(@result.title).to match(/% edited of \d+ read\(s\)/)
  expect(@result.notes.join(" ")).to match(/\d+ read\(s\) analysed, \d+ discarded/)
end

When("I decompose a Sanger trace against its control") do
  in_directory do |dir|
    control = File.join(dir, "control.csv")
    sample = File.join(dir, "sample.csv")
    File.write(control, trace_table_text(SANGER_SEQUENCE))
    File.write(sample, trace_table_text(SANGER_SEQUENCE))
    @result = validation_window(:tide, control: control, trace: sample, position: 40)
  end
end

# A scan table, which is what some sequencers export in place of an ABIF
# file. The window takes either.
def trace_table_text(sequence)
  rows = sequence.each_char.map do |base|
    ([0] + RbBioLab::Assay::Sanger::CHANNELS.map { |c| c.to_s == base ? 900 : 20 }).join(",")
  end
  (["scan,G,A,T,C"] + rows).join("\n")
end

Then("the fit quality and the upstream aberrance are shown with it") do
  expect(@result.notes.join(" ")).to match(/Fit: R² .*upstream aberrance/)
end

When("I quantify a lane of {int}, {int} and {int}") do |parent, one, two|
  @result = validation_window(:cleavage, bands: [parent.to_f, one.to_f, two.to_f])
end

Then("the indel estimate is shown with the cleaved share of the lane") do
  expect(@result.title).to match(/% indel/)
  expect(@result.lines.join(" ")).to include("of the lane was cleaved")
end

When("I read a table of {int} alignments, one of them split") do |count|
  in_directory do |dir|
    path = File.join(dir, "alignments.csv")
    rows = Array.new(count - 1) { "11,5226000,5226100,," } + ["11,5226000,5226100,11,5240000"]
    File.write(path, (["chromosome,start,stop,mate,mate_start"] + rows).join("\n"))
    @result = validation_window(:structural, table: path, position: 5_226_050)
  end
end

Then("the share is given against those {int} alignments") do |count|
  expect(@result.title).to include("of #{count} alignment(s)")
end

When("I read a table with no alignments in it") do
  in_directory do |dir|
    path = File.join(dir, "empty.csv")
    File.write(path, "# nothing here\n")
    begin
      validation_window(:structural, table: path, position: 10)
    rescue RbBioLab::Error => e
      @error = e
    end
  end
end

Then("it says the table holds no alignments") do
  expect(@error&.message).to include("no alignments")
end

Then("the amplicon window runs off the main loop and the others in the window") do
  document = RbBioLab::Gui::Document.new
  expect(RbBioLab::Gui::ValidationWindows.long?(:amplicon, document)).to be(true)
  (RbBioLab::Gui::ValidationWindows::ASKS.keys - [:amplicon]).each do |id|
    expect(RbBioLab::Gui::ValidationWindows.long?(id, document)).to be(false)
  end
end

# A scenario that made itself a directory cleans it up here. Another step
# file may have removed it already, so existence is checked rather than
# assumed.
After do
  FileUtils.remove_entry(@directory) if @directory && File.exist?(@directory)
  @directory = nil
end
