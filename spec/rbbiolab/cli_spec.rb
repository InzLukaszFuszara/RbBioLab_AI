# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "stringio"
require "rbbiolab/cli"

RSpec.describe RbBioLab::CLI do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }
  let(:fasta) { File.join(EXAMPLES, "HBB_exon1.fa") }

  def run(*argv)
    status = described_class.new(out: out, err: err).run(argv)
    [status, out.string, err.string]
  end

  it "prints usage for an unknown command" do
    status, = run("frobnicate")
    expect(status).to eq(2)
    expect(err.string).to match(/Usage: rbbiolab/)
  end

  it "prints the version" do
    status, output = run("version")
    expect(status).to eq(0)
    expect(output.strip).to eq(RbBioLab::VERSION)
  end

  it "prints the research-use-only statement on stderr" do
    _, _, errors = run("capabilities")
    expect(errors).to include("RESEARCH USE ONLY")
  end

  it "plans a strategy from the variant and the target cells" do
    status, output = run("strategy", "--gene", "HBB", "--consequence", "missense",
                         "--inheritance", "recessive", "--cell-type", "hspc")

    expect(status).to eq(0)
    expect(output).to include("mechanism: loss_of_function")
    expect(output).to include("Point correction")
    expect(output).to include("Somatic sufficiency:")
  end

  it "emits a plan as JSON" do
    status, output = run("strategy", "--gene", "HTT", "--consequence", "repeat_expansion",
                         "--inheritance", "dominant", "--cell-type", "cns_neuron", "--json")
    plan = JSON.parse(output)

    expect(status).to eq(0)
    expect(plan["mechanism"]["mechanism"]).to eq("gain_of_function")
    expect(plan["strategies"].first["id"]).to eq("silencing")
  end

  it "refuses a germline target and exits non-zero" do
    status, output, errors = run("strategy", "--gene", "HBB", "--consequence", "missense",
                                 "--cell-type", "embryo")

    expect(status).to eq(1)
    expect(errors).to include("REFUSED")
    expect(output).to be_empty
  end

  it "asks for the target cells when none were given" do
    status, _, errors = run("strategy", "--gene", "HBB", "--consequence", "missense")

    expect(status).to eq(1)
    expect(errors).to include("--cell-type")
  end

  it "reports the Vulkan device situation in its capabilities" do
    _, output = run("capabilities")

    expect(output).to match(/^vulkan:/)
  end

  it "designs base edits and names the editor" do
    status, output = run("editors", "--fasta", fasta, "--position", "62", "--to", "G", "--top", "2")

    expect(status).to eq(0)
    expect(output.lines.first).to match(/EDITOR\s+SPACER/)
    expect(output).to match(/ABE/)
  end

  it "sends a change no base editor can make to prime editing" do
    status, _, errors = run("editors", "--fasta", fasta, "--position", "62", "--to", "T")

    expect(status).to eq(1)
    expect(errors).to include("rbbiolab pegrna")
  end

  it "designs pegRNAs with their PBS, template and nicking guide" do
    status, output = run("pegrna", "--fasta", fasta, "--position", "70", "--to", "T", "--top", "2")

    expect(status).to eq(0)
    expect(output).to include("RT TEMPLATE")
    expect(output).to include("3' extension:")
    expect(output).to match(/nicking guide: (pe3|pe3b|none)/)
  end

  it "designs a deletion with a pegRNA" do
    status, output = run("pegrna", "--fasta", fasta, "--position", "75", "--delete", "4",
                         "--top", "1", "--json")
    plan = JSON.parse(output).first

    expect(status).to eq(0)
    expect(plan["edit"]["kind"]).to eq("deletion")
    expect(plan["rt_template"]).not_to be_empty
  end

  it "places effector guides against a TSS" do
    status, output = run("modulate", "--fasta", fasta, "--tss", "150", "--effector", "VPR",
                         "--top", "3")

    expect(status).to eq(0)
    expect(output).to include("TSS DIST")
    expect(output).to include("Tile several guides")
  end

  it "plans a large insertion as a protocol with its risks" do
    status, output = run("insert", "--fasta", fasta, "--position", "60", "--cargo", "60000")

    expect(status).to eq(0)
    expect(output).to include("system: Bxb1")
    expect(output).to include("WARNING")
  end

  it "predicts repair outcomes with a frameshift probability" do
    status, output = run("outcomes", "--fasta", fasta, "--cut-site", "41", "--top", "5")

    expect(status).to eq(0)
    expect(output).to match(/frameshift: \d+\.\d%/)
    expect(output.scan(/frameshift|in frame/).length).to be >= 5
  end

  it "designs guides from a FASTA file" do
    status, output = run("guides", "--fasta", fasta, "--top", "3")
    expect(status).to eq(0)
    expect(output.lines.first).to match(/SPACER/)
    expect(output.lines.length).to eq(4)
  end

  it "emits JSON when asked" do
    _, output = run("guides", "--fasta", fasta, "--top", "2", "--json")
    parsed = JSON.parse(output)
    expect(parsed.length).to eq(2)
    expect(parsed.first).to include("spacer", "pam", "on_target", "rank_score")
  end

  it "scans off-targets for a protospacer" do
    _, output = run("offtargets", "--reference", fasta, "--spacer", "CATGGTGCATCTGACTCCTG",
                    "--max-mismatches", "2")
    expect(output).to match(/POSITION/)
    expect(output).to match(/plus/)
  end

  it "refuses a germline design and exits non-zero" do
    status, output, errors = run("safety", "--gene", "HBB", "--context", "embryo")
    expect(status).to eq(1)
    expect(output).to match(/REFUSED/)
    expect(errors).to match(/REFUSED/)
  end

  it "reports a missing file as an error rather than a backtrace" do
    status, _, errors = run("guides", "--fasta", "/nonexistent.fa")
    expect(status).to eq(1)
    expect(errors).to match(/error:/)
  end

  it "asks for a sequence when none was given" do
    status, _, errors = run("guides")
    expect(status).to eq(1)
    expect(errors).to match(/give --fasta or --genbank/)
  end
end
