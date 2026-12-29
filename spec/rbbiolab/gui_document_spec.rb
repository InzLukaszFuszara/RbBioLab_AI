# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab/gui/document"
require "rbbiolab/gui/form"
require "rbbiolab/gui/result"
require "rbbiolab/gui/work"

RSpec.describe RbBioLab::Gui::Document do
  subject(:document) { described_class.new }

  let(:fasta) { File.expand_path("../../examples/HBB_exon1.fa", __dir__) }

  it "says plainly that nothing is open" do
    expect(document.summary).to eq("Nothing open.")
  end

  it "reads a FASTA file and keeps its first record as the target sequence" do
    document.open(:fasta, fasta)
    expect(document.sequence.id).to eq("HBB_exon1")
    expect(document.summary).to include("300 bp HBB_exon1")
  end

  it "names an opened file by the key the command line names it by" do
    document.open(:fasta, fasta)
    expect(document.options).to eq(fasta: fasta)
  end

  it "refuses a file that is not there, rather than opening nothing quietly" do
    expect { document.open(:fasta, "/nowhere/absent.fa") }
      .to raise_error(RbBioLab::FormatError, /no such file/)
  end

  it "refuses a kind of file the window cannot open" do
    expect { document.open(:spreadsheet, fasta) }
      .to raise_error(RbBioLab::UnknownComponentError, /cannot open/)
  end

  it "refuses to save when no project is open" do
    expect { document.save_project("/tmp/should-not-exist.json") }
      .to raise_error(RbBioLab::Error, /no project open/)
  end

  it "writes and reads a project back" do
    path = File.join(Dir.mktmpdir, "project.json")
    document.project = RbBioLab::Project.new(name: "Sickle cell")
    document.save_project(path)
    reopened = described_class.new.open(:project, path)
    expect(reopened.project.name).to eq("Sickle cell")
  end

  it "keeps a choice under the same key a flag would use" do
    document.set(:nuclease, "SaCas9")
    expect(document[:nuclease]).to eq("SaCas9")
    expect(document.summary).to include("nuclease SaCas9")
  end
end

RSpec.describe RbBioLab::Gui::Form do
  subject(:form) { described_class.new(:guides, %i[fasta nuclease top], required: %i[fasta]) }

  it "asks for what the parameters declare, in order" do
    expect(form.fields.map { |field| field[:key] }).to eq(%i[fasta nuclease top])
  end

  it "starts a field at the default its parameter declares" do
    expect(form.value(:nuclease)).to eq("SpCas9")
  end

  it "offers the choices the domain layer owns, rather than a list of its own" do
    expect(form.choices(:nuclease)).to include(:SpCas9)
  end

  it "turns what was typed into the value the command is given" do
    form.set(:top, "10")
    expect(form.values[:top]).to eq(10)
  end

  it "treats a cleared field as not given" do
    form.set(:top, "10")
    form.set(:top, "")
    expect(form.values).not_to have_key(:top)
  end

  it "says what is still needed instead of running without it" do
    expect(form).not_to be_complete
    expect(form.needs).to eq("still needed: --fasta")
  end

  it "is complete once the required fields are there" do
    form.set(:fasta, "target.fa")
    expect(form).to be_complete
    expect(form.needs).to be_nil
  end

  it "refuses a field the command does not ask for" do
    expect { form.set(:weight, "3") }
      .to raise_error(RbBioLab::UnknownComponentError, /does not ask for/)
  end
end

RSpec.describe RbBioLab::Gui::Result do
  it "carries the rationale with the rows, because the rationale is the answer" do
    result = described_class.table("Candidates", %w[Spacer Score], [%w[ACGT 0.8]],
                                   notes: ["ranked by the built-in heuristic"])
    expect(result.summary).to include("ranked by the built-in heuristic")
  end

  it "shows a refusal as a refusal, never as an ordinary answer" do
    expect(described_class.refusal("Refused", ["germline editing"])).to be_refusal
  end

  it "answers as JSON from the same description the window renders" do
    result = described_class.report("Milestones", ["1. target selection"])
    expect(JSON.parse(result.to_json)).to include("kind" => "report", "title" => "Milestones")
  end

  it "refuses a kind it cannot show" do
    expect { described_class.new(kind: :hologram, title: "x") }
      .to raise_error(RbBioLab::UnknownComponentError, /hologram/)
  end
end

RSpec.describe RbBioLab::Gui::Work do
  it "hands the work a token and reports what it produced" do
    work = described_class.new("counting") { |token| token.cancelled? ? :stopped : 42 }.start
    expect(work.wait(5)).to eq(:done)
    expect(work.value).to eq(42)
  end

  it "really stops a command that looks at its token" do
    reached = 0
    work = described_class.new("counting") do |token|
      1_000.times do
        token.check!
        reached += 1
        sleep 0.002
      end
    end
    work.start
    sleep 0.05
    work.cancel
    expect(work.wait(5)).to eq(:cancelled)
    expect(reached).to be < 1_000
  end

  it "keeps an error instead of losing it in the thread" do
    work = described_class.new("failing") { raise RbBioLab::FormatError, "not a FASTA file" }.start
    expect(work.wait(5)).to eq(:failed)
    expect { work.value }.to raise_error(RbBioLab::FormatError, /not a FASTA file/)
  end
end
