# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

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
