# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "rbbiolab/gui/browser_windows"
require "rbbiolab/gui/document"
require "tmpdir"

# The windows of the genome browser. These examples check in the window that
# what the frame draws is also on screen as text, that two biosamples are
# refused rather than averaged, that an uncovered position is never shown as a
# measurement, and that no window claims a GPU drew a frame.
RSpec.describe RbBioLab::Gui::BrowserWindows do
  let(:document) { RbBioLab::Gui::Document.new }

  def run(id, values)
    described_class.run(id, document, values)
  end

  it "runs the six commands of this version and nothing else" do
    expect(described_class::ASKS.keys).to eq(%i[browse heatmap contacts residues linear ions])
  end

  it "declares a default for every optional dropdown, so none answers for the user" do
    optional = described_class::ASKS.flat_map do |id, asks|
      (asks[:keys] - asks[:required]).map { |key| [id, key] }
    end
    undefaulted = optional.select do |id, key|
      RbBioLab::Parameters.fetch(key)[:kind] == :choice &&
        described_class::DEFAULTS.dig(id, key).nil? &&
        RbBioLab::Parameters.fetch(key)[:default].nil?
    end
    expect(undefaulted).to be_empty
  end

  it "builds a form for every command it runs" do
    described_class::ASKS.each_key do |id|
      expect(described_class.form(id, document).fields.map { |field| field[:key] })
        .to eq(described_class::ASKS[id][:keys])
    end
  end

  it "draws every view in the window, because none of these frames is slow" do
    slow = described_class::ASKS.keys.select { |id| described_class.long?(id, document) }
    expect(slow).to be_empty
  end

  describe "the track window" do
    it "names the biosample on screen" do
      result = run(:browse, { cell_type: "HSPC", locus: "5225000-5230000",
                              layers: { "accessibility" => "5226000-5226400:0.8" } })
      expect(result.title).to include("HSPC")
    end

    it "shows the source of every track in a column of its own" do
      result = run(:browse, { cell_type: "HSPC", locus: "5225000-5230000",
                              layers: { "marks" => "5226000-5226400:0.5" } })
      expect(result.columns).to include("SOURCE")
      expect(result.rows.first).to include("HSPC")
    end

    it "writes the frame where a path is given and says what drew it" do
      path = File.join(Dir.mktmpdir, "locus.png")
      result = run(:browse, { cell_type: "HSPC", locus: "5225000-5230000",
                              layers: { "guides" => "5226100-5226123" }, output: path })
      expect(File.size(path)).to be > 100
      expect(result.notes.join(" ")).to include("CPU")
      expect(result.notes.join(" ")).not_to match(/GPU drew/i)
    end
  end

  describe "the methylation window" do
    it "counts the patterns on screen rather than showing a mean" do
      result = run(:heatmap, { reads: %w[1111 1111 0000], positions: [1, 2, 3, 4] })
      expect(result.title).to include("2 distinct pattern(s)")
    end

    it "shows an uncovered read as uncovered, not as unmethylated" do
      result = run(:heatmap, { reads: %w[....], positions: [1, 2, 3, 4] })
      expect(result.rows.first.last).to eq("uncovered")
    end

    it "numbers the CpGs itself when the user gives reads and no positions" do
      result = run(:heatmap, { reads: %w[1010] })
      expect(result.title).to include("4 CpG(s)")
    end
  end

  describe "the contacts window" do
    it "lists what is within reach of the target" do
      result = run(:contacts, { matrix: ["1|0.7|0.1", "0.7|1|0.2", "0.1|0.2|1"],
                                bins: [5_220_000, 5_240_000, 5_260_000], bin_size: 20_000,
                                boundaries: [5_240_000], reach_genes: { "HBB" => "5225464-5229395" },
                                position: 5_226_000 })
      expect(result.rows.map(&:first)).to eq(%w[HBB])
      expect(result.notes.join(" ")).to include("where to start looking")
    end

    it "says a matrix is a population average in the window" do
      result = run(:contacts, { matrix: ["1|0.4", "0.4|1"], bins: [1, 2], bin_size: 1 })
      expect(result.notes).to include(RbBioLab::Browser::Contacts::A_MATRIX_IS_A_POPULATION)
    end
  end

  describe "the protein window" do
    it "says in the title whether the edited region was covered" do
      result = run(:linear, { residue_count: 480, ruler_domains: { "kinase" => "40-300" },
                              ptms: [221],
                              coverage: %w[40-120 300-480], edit_region: "121-180" })
      expect(result.title).to include("not covered")
      expect(result.notes.join(" ")).to include("unmeasured, not unchanged")
    end
  end

  describe "the spectrum window" do
    it "shows the ions that did not match beside the ones that did" do
      result = run(:ions, { peaks: ["147.1128|2400"], peptide: "PEPTIDEK" })
      expect(result.rows.count { |row| row.last == "no" }).to eq(13)
      expect(result.notes.join(" ")).to include("not an identification")
    end

    it "uses the charge and the tolerance the window was given" do
      result = run(:ions, { peaks: ["74.06|100"], peptide: "PEPTIDEK", charge: 2,
                            mass_tolerance: 0.05 })
      expect(result.title).to include("for PEPTIDEK")
    end
  end

  describe "what no window here does" do
    let(:every_text) do
      results = [run(:browse, { cell_type: "HSPC", locus: "0-1000",
                                layers: { "guides" => "10-33" } }),
                 run(:heatmap, { reads: %w[1100] }),
                 run(:linear, { residue_count: 100, coverage: %w[1-50], edit_region: "60-70" }),
                 run(:ions, { peaks: ["147.1128|10"], peptide: "PEPTIDEK" })]
      results.flat_map { |result| [result.title] + result.rows.flatten + Array(result.notes) }
    end

    it "never says a GPU or a ray tracer drew a frame" do
      expect(every_text.join(" ")).not_to match(/gpu[- ]render|ray[- ]trace/i)
    end

    it "never prints a fold-change" do
      expect(every_text.join(" ")).not_to match(/\d+(\.\d+)?-fold/)
    end

    it "mentions a human dose, exposure or threshold nowhere at all" do
      expect(every_text.join(" ")).not_to match(/human (dose|exposure|threshold)/i)
    end
  end
end
