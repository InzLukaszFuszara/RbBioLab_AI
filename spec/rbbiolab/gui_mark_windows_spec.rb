# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/mark_windows"
require "rbbiolab/gui/document"

# The windows that change the chromatin itself. These examples check in the
# window that durability is never shown as permanence, that the genes inside
# the intervention appear without being asked for, and that no specificity
# score from the nuclease designer shows up on a binding answer.
RSpec.describe RbBioLab::Gui::MarkWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }
  let(:sequence) do
    srand(29)
    RbBioLab::Sequence.new(Array.new(2_000) { %w[A C G T].sample }.join, id: "promoter")
  end
  let(:genes) do
    write("genes.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+\n" \
                       "chr11\t17741400\t17741401\tNEIGH\t0\t-\n")
  end
  let(:domains) { write("dom.bed", "chr11\t17700000\t17800000\tTAD1\t0\t.\n") }

  around do |example|
    Dir.mktmpdir("mark-windows") do |dir|
      @scratch = dir
      example.run
    end
  end

  def write(name, content)
    path = File.join(scratch, name)
    File.write(path, content)
    path
  end

  def run(id, values)
    document.sequence = sequence
    described_class.run(id, document, values)
  end

  def mark(**values)
    run(:mark, { writer: "CRISPRoff", cell_type: "k562", gene: "MYOD1", chromosome: "chr11",
                 sequence_start: 17_740_401, position: 17_741_001, genes: genes,
                 top: 3 }.merge(values))
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
    end
  end

  it "has no optional dropdown that would answer for the user" do
    described_class::ASKS.each do |id, asks|
      (asks[:keys] - asks[:required]).each do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        expect(parameter[:default]).not_to be_nil, "#{id}'s #{key} is a dropdown with no default"
      end
    end
  end

  it "lists the writers with how long each effect was measured over" do
    result = run(:writers, {})
    expect(result.columns).to include("LASTS", "MEASURED-OVER", "SPREAD")
    expect(result.notes.join(" ")).to include("not as permanence")
    expect(result.notes.join(" ")).to include("does not mean inherited by anyone's children")
  end

  it "shows no window text calling a silencing permanent" do
    text = (run(:writers, {}).notes + mark.notes).join(" ")
    expect(text).not_to match(/permanent|forever|irreversible/i)
  end

  it "shows the CpGs in reach in the title of a mark plan" do
    expect(mark.title).to include("CpG(s) in reach")
  end

  it "lists the genes inside the mark's spread without being asked about them" do
    notes = mark.notes.join(" ")
    expect(notes).to include("also inside: MYOD1")
    expect(notes).to include("also inside: NEIGH")
  end

  it "requires the writer, because these differ in durability" do
    expect(described_class::ASKS.fetch(:mark)[:required]).to include(:writer)
    expect { mark(writer: "") }.to raise_error(RbBioLab::Error, /give the writer/)
  end

  it "shows a germline refusal as an answer rather than raising" do
    result = mark(cell_type: "zygote")
    expect(result).to be_refusal
    expect(result.lines.join(" ")).to match(/germline/i)
  end

  it "lists every gene in the domain for a boundary, with the sentence that says why" do
    result = run(:boundary, { domains: domains, genes: genes, chromosome: "chr11",
                              position: 17_700_001, cell_type: "k562" })
    expect(result.rows.map(&:first)).to include("MYOD1", "NEIGH")
    expect(result.notes.join(" ")).to include("not a single-gene intervention")
  end

  describe "the binding window" do
    let(:reference) do
      srand(5)
      path = write("ref.fa", ">ref\n#{Array.new(6_000) { %w[A C G T].sample }.join}\n")
      path
    end

    def binding(**values)
      run(:binding, { spacer: "GTTGGCCAATCTACTCCCAG", reference: reference,
                      cell_type: "k562", genes: genes }.merge(values))
    end

    it "shows the seed column, which is what binding turns on" do
      expect(binding.columns).to include("SEED", "AT-PROMOTER")
    end

    it "says on the answer that this is not the nuclease model" do
      expect(binding.notes.join(" "))
        .to include("A specificity score from the nuclease designer is the wrong model here")
    end

    it "shows no specificity score of its own" do
      expect(binding.columns).not_to include("SPEC")
      expect(binding.notes.join(" ")).not_to match(/specificity[^.]*0\.\d+/)
    end

    it "refuses a spacer that forms no candidate for the nuclease" do
      expect { binding(spacer: "ACGT") }.to raise_error(RbBioLab::Error)
    end
  end
end
