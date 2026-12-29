# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/epigenome_edit_windows"
require "rbbiolab/gui/document"

# The windows of epigenome editing. These examples check in the window, not
# only in the domain layer, that the modality's promises hold: the gate refuses
# and the refusal is shown as an answer, no fold-change is offered anywhere, a
# gene with several start sites is handed back to the user, and an activator is
# not offered for an enhancer unless it was shown to work from one.
RSpec.describe RbBioLab::Gui::EpigenomeEditWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }
  let(:sequence) do
    srand(23)
    RbBioLab::Sequence.new(Array.new(1_500) { %w[A C G T].sample }.join, id: "promoter")
  end

  around do |example|
    Dir.mktmpdir("epigenome-edit-windows") do |dir|
      @scratch = dir
      example.run
    end
  end

  def write(name, content)
    path = File.join(scratch, name)
    File.write(path, "#{content}\n")
    path
  end

  def one_site = write("one.bed", "chr11\t17741000\t17741001\tMYOD1\t0\t+")

  def two_sites
    write("two.bed", "chr11\t17741000\t17741001\tMYOD1.1\t0\t+\n" \
                     "chr11\t17746000\t17746001\tMYOD1.2\t0\t+")
  end

  def run(id, values)
    described_class.run(id, document, values)
  end

  def design(id, **values)
    document.sequence = sequence
    run(id, { gene: "MYOD1", cell_type: "k562", annotation: one_site,
              sequence_start: 17_741_000 - 700 + 1, top: 3 }.merge(values))
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
    end
  end

  it "requires the gene and the cell type in both design windows" do
    %i[repress activate].each do |id|
      expect(described_class::ASKS.fetch(id)[:required]).to include(:gene, :cell_type)
    end
  end

  # The trap found in v2.1.0: a GTK dropdown has its first entry selected, so
  # an optional choice with no default answers for the user. These windows carry
  # an effector field whose default differs by window, which is exactly that
  # shape of mistake, so it is free text and the window fills it in.
  it "has no optional dropdown that would answer for the user" do
    described_class::ASKS.each do |id, asks|
      (asks[:keys] - asks[:required]).each do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        expect(parameter[:default]).not_to be_nil, "#{id}'s #{key} is a dropdown with no default"
      end
    end
  end

  it "lists the effectors with what each was shown to do" do
    result = run(:effectors, { mode: "" })
    expect(result.columns).to include("NAME", "MODE", "WINDOW", "DISTAL")
    expect(result.rows.length).to eq(RbBioLab::Epigenome::Effectors.names.length)
    expect(result.notes.join(" ")).to include("No fold-change is predicted")
  end

  # The window shows the whole catalogue rather than offering a mode filter;
  # the filter exists for the command line, where a flag left out means left
  # out. This example checks the filter, not a field of the window.
  it "filters the catalogue by mode when it is asked to" do
    expect(run(:effectors, { mode: "activation" }).rows.map(&:first))
      .to contain_exactly("VP64", "VPR", "SAM", "SunTag", "p300")
  end

  it "shows every start site of a gene, with its evidence" do
    result = run(:start_sites, { gene: "MYOD1", annotation: two_sites })
    expect(result.rows.length).to eq(2)
    expect(result.notes.join(" ")).to include("A single position here is a guess")
  end

  it "places a repressor and shows the chromatin-free placement columns" do
    result = design(:repress)
    expect(result.columns).to include("DIST", "ON-TGT", "SCORE", "WINDOW")
    expect(result.rows).not_to be_empty
    expect(result.title).to include("ZIM3-KRAB")
  end

  it "defaults each design window to its own effector, and says which" do
    expect(design(:repress).title).to include("ZIM3-KRAB")
    expect(design(:activate).title).to include("VPR")
  end

  it "carries the no-break sentence on every answer" do
    %i[repress activate].each do |id|
      expect(design(id).notes.join(" ")).to include("not the absence of risk")
    end
  end

  it "promises no fold-change in any window of this modality" do
    text = (design(:activate).notes + design(:repress).notes + run(:effectors, {}).notes).join(" ")
    expect(text).not_to match(/\d+(\.\d+)?[- ]?fold/i)
    expect(text).to include("No fold-change is predicted")
  end

  it "hands an ambiguous gene back to the user instead of choosing" do
    expect { design(:repress, annotation: two_sites) }
      .to raise_error(RbBioLab::ValidationError, /start sites far enough apart/)
  end

  it "takes the start site the user typed when they have chosen one" do
    result = design(:repress, annotation: nil, start_site: 17_741_001)
    expect(result.rows).not_to be_empty
  end

  it "shows a germline refusal as an answer rather than raising" do
    result = design(:repress, cell_type: "zygote")
    expect(result).to be_refusal
    expect(result.lines.join(" ")).to match(/germline/i)
  end

  it "has no field in either design window that could turn the gate off" do
    %i[repress activate].each do |id|
      keys = described_class::ASKS.fetch(id)[:keys].join(" ")
      expect(keys).not_to match(/germline|heritable|override|force|unsafe/)
    end
  end

  it "refuses an activator at an enhancer unless it was shown to work from one" do
    expect { design(:activate, enhancer: "chr11:17740301-17740900") }
      .to raise_error(RbBioLab::ValidationError, /characterised at promoters/)
    expect(design(:activate, effector: "p300", enhancer: "chr11:17740301-17740900").rows)
      .not_to be_empty
  end
end
