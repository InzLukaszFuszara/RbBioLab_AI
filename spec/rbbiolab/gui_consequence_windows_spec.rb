# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/consequence_windows"
require "rbbiolab/gui/document"

# The windows that say what an edit leaves behind. These examples check in the
# window that a predicted knockout which escapes decay is shown as making a
# protein, that a dominant-negative is named in the title rather than in a
# footnote, that both allele rankings are on screen, and that an imprinted
# locus is a hard warning with the parental allele named.
RSpec.describe RbBioLab::Gui::ConsequenceWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("consequence-windows") do |dir|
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

  def domains_file
    write("domains.csv", "coiled-coil,oligomerisation,10,120\n" \
                         "DNA-binding,binding,150,300\n" \
                         "kinase,catalytic,500,780\n")
  end

  it "runs every command it claims and no others" do
    expect(described_class::ASKS.keys)
      .to eq(%i[transcript truncation bystanders regulation silencing alleles])
    expect(described_class.runs?(:alleles)).to be true
    expect(described_class.runs?(:guides)).to be false
  end

  it "declares a default for every optional choice" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].reject { |key| asks[:required].include?(key) }.each do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        expect(parameter[:default] || described_class::DEFAULTS.dig(id, key))
          .not_to be_nil, "#{id}/#{key} is an optional dropdown with no default"
      end
    end
  end

  it "says in the title when a transcript escapes decay and makes a protein" do
    path = write("allele.fa", ">a\nATG#{"AAG" * 100}TAA\n")
    result = run(:transcript, { allele: path, junctions: [60] })
    expect(result.title).to include("escapes decay")
    expect(result.notes.join(" ")).to include("not a measurement")
  end

  it "says in the title when the transcript is degraded" do
    path = write("allele.fa", ">a\nATG#{"AAG" * 100}TAA#{"AAG" * 100}\n")
    result = run(:transcript, { allele: path, junctions: [200, 600] })
    expect(result.title).to include("no protein")
  end

  it "names a dominant-negative in the title, not in a footnote" do
    result = run(:truncation, { residues_kept: 400, protein_domains: domains_file })
    expect(result.title).to include("dominant-negative is in play")
  end

  it "says when a bystander alone would reject the design" do
    path = write("cds.fa", ">a\nATGCAACGGTAA\n")
    result = run(:bystanders, { allele: path, edits: ["4:T"] })
    expect(result.title).to include("reasons to reject")
  end

  it "shows each edit with the class it falls in" do
    path = write("cds.fa", ">a\nATGGAAGAGTGCAAATAA\n")
    result = run(:bystanders, { allele: path, edits: ["5:G", "11:A"], intended: [5] })
    expect(result.columns).to include("CLASS")
    expect(result.rows.flatten).to include("intended", "bystander")
  end

  it "puts an imprinted locus in the title with the parental allele named" do
    path = write("region.fa", ">r\n#{"CG" * 200}\n")
    result = run(:regulation, { fasta: path, chromosome: "chr11", start: 1_999_500,
                                stop: 2_000_500 })
    expect(result.title).to include("IMPRINTED LOCUS")
    expect(result.title).to include("paternal allele methylated")
  end

  it "shows no silencing probability, and says why" do
    result = run(:silencing, { site: "heterochromatin", promoter: "CAG" })
    expect(result.notes.join(" ")).to include("No probability of silencing is given here")
    expect(result.notes.join(" ")).to include("reported to silence in vivo")
  end

  it "puts both allele rankings on screen" do
    sequence = "ATG#{(%w[A C G T] * 160).shuffle(random: Random.new(5)).join}TAA"
    path = write("gene.fa", ">g\n#{sequence}\n")
    result = run(:alleles, { fasta: path, cut_site: 300, junctions: [100, 500], top: 4 })
    expect(result.rows.map(&:first).uniq).to contain_exactly("frequency", "consequence")
    expect(result.notes.join(" ")).to include("Two rankings are shown and they disagree")
  end

  it "offers no field in any window that could switch off a refusal" do
    fields = described_class::ASKS.values.flat_map { |asks| asks[:keys] }.map(&:to_s)
    expect(fields.grep(/germline|override|force|unsafe|skip/)).to be_empty
  end
end
