# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/engineering_windows"
require "rbbiolab/gui/document"

# The windows that build the editor itself. These examples check in the window
# that no protein sequence is shown because none ships, that domain order and
# the cargo budget are stated rather than implied, that a split inside a domain
# is a warning, and that no window reports an editor as absent on the strength
# of a ligand having been withdrawn.
RSpec.describe RbBioLab::Gui::EngineeringWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("engineering-windows") do |dir|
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
    described_class.run(id, document, values)
  end

  it "runs every command it claims and no others" do
    expect(described_class::ASKS.keys)
      .to eq(%i[domains fusion split switches solubility coding])
    expect(described_class.runs?(:domains)).to be true
    expect(described_class.runs?(:guides)).to be false
  end

  it "declares a default for every optional choice, so no dropdown answers for the user" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].reject { |key| asks[:required].include?(key) }.each do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        expect(parameter[:default] || described_class::DEFAULTS.dig(id, key))
          .not_to be_nil, "#{id}/#{key} is an optional dropdown with no default"
      end
    end
  end

  it "shows a licence and a length for each domain, and no sequence" do
    result = run(:domains, { domain: "SpCas9" })
    expect(result.columns).to include("LICENCE", "RESIDUES")
    expect(result.rows.flatten.join(" ")).to include("Addgene")
    expect(result.notes.join(" ")).to include("No protein sequence ships")
    expect(result.rows.flatten).to include("not loaded")
  end

  it "says on a fusion layout that domain order changes activity" do
    result = run(:fusion, { nuclease: "dCas9", effector: "KRAB" })
    expect(result.notes.join(" ")).to include("Domain order changes activity")
    expect(result.title).to include("residues")
  end

  it "says that a construct too large for an AAV does not fit it" do
    result = run(:fusion, { nuclease: "SpCas9", effector: "VPR", delivery: "aav" })
    expect(result.notes.join(" ")).to include("does not fit")
    expect(result.notes.join(" ")).to include("split editors exist")
  end

  it "marks a split inside a domain in the title and in the notes" do
    result = run(:split, { nuclease: "SpCas9", position: 820 })
    expect(result.title).to include("fall inside a domain")
    expect(result.notes.join(" ")).to include("HNH")
  end

  it "says on every split answer that reconstitution is measured" do
    expect(run(:split, { nuclease: "SpCas9" }).notes.join(" "))
      .to include("measured, not predicted")
  end

  it "never reports the editor as gone because a ligand was withdrawn" do
    result = run(:switches, { control_method: "dTAG", duration: 48 })
    expect(result.notes.join(" ")).to include("A ligand withdrawn is not a protein degraded")
    expect(result.lines.join(" ")).to include("disappearance")
  end

  it "lists the ways of controlling an editor with what each acts on" do
    result = run(:switches, {})
    expect(result.columns).to include("ACTS_ON")
    expect(result.rows.flatten).to include("expression", "protein")
  end

  it "reports a pI and a charge, and says no folding energy is calculated" do
    path = write("fusion.fa", ">fusion\nMKKRKVEEEDDDAAAGGSGGSIIILLLVVVFFFKKRRHH\n")
    result = run(:solubility, { residues: path })
    expect(result.title).to include("isoelectric point")
    expect(result.notes.join(" ")).to include("no ΔΔG is calculated")
  end

  it "stops an order when the rewrite changed the protein" do
    allow(RbBioLab::Effector::Coding).to receive(:review).and_return(
      { bases: 30, changes: 2, protein_unchanged: false, warnings: [], splice_sites: [],
        kozak: { context: "ATGG", matches: false, g_at_plus_four: true, note: "" }, notes: [] }
    )
    expect(run(:coding, { coding: write("cds.fa", "ATGAAGTAA") }).title)
      .to include("do not use this sequence")
  end

  it "shows each splice-motif match with the consensus it matched" do
    result = run(:coding, { coding: write("cds.fa", "ATGAAGCGTACCGCAGGTAAGTAGCAGATGGGTTAA") })
    expect(result.columns).to include("MOTIF", "CONSENSUS")
    expect(result.notes.join(" ")).to include("place to look, not a splice site")
  end

  it "says what the start context came to" do
    result = run(:coding, { coding: write("cds.fa", "ATGAAGCGTTAA"), upstream: "GCCACC" })
    expect(result.notes.join(" ")).to include("Kozak consensus")
  end

  it "prefills a form from what is open" do
    document.set(:nuclease, "SaCas9")
    form = described_class.form(:fusion, document)
    expect(form.value(:nuclease)).to eq("SaCas9")
    expect(form.value(:linker)).to eq(:XTEN)
  end

  it "offers no field in any window that could switch off a refusal" do
    fields = described_class::ASKS.values.flat_map { |asks| asks[:keys] }.map(&:to_s)
    expect(fields.grep(/germline|override|force|unsafe|skip/)).to be_empty
  end
end
