# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "json"
require "tmpdir"
require "rbbiolab/gui/safety_windows"
require "rbbiolab/gui/document"

# What each window of the Safety and Programme tabs asks for, and what it
# answers. These are the windows it would be easiest to make dishonest, so
# what they refuse to do is checked here and not only described.
RSpec.describe RbBioLab::Gui::SafetyWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:somatic) { { gene: "HBB", context: "hspc", delivery: "rnp" } }

  def project
    RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                          design: { gene: "HBB", context: :hspc })
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  # The refusal is raised by Safety::Gate, in the domain layer. No field in
  # any of these windows reaches it, and no setting turns it off.
  describe "the germline refusal" do
    %w[zygote embryo germline].each do |context|
      it "refuses a #{context} design in the gate window" do
        result = described_class.run(:run_gate, document, gene: "HBB", context: context,
                                                          delivery: "rnp")
        expect(result).to be_refusal
        expect(result.lines.join(" ")).not_to be_empty
      end
    end

    it "lets a somatic design through, so the refusal is a judgement and not a wall" do
      expect(described_class.run(:run_gate, document, **somatic)).not_to be_refusal
    end

    it "offers no field that could turn the refusal off" do
      keys = described_class::ASKS.values.flat_map { |asks| asks[:keys] }.uniq
      expect(keys.grep(/germline|override|force|allow/)).to be_empty
    end
  end

  describe "the flags window" do
    it "gives every finding a reason beside it" do
      result = described_class.run(:show_flags, document, **somatic)
      expect(result.columns).to eq(%w[KIND WHY])
      result.rows.each { |row| expect(row.last.to_s).not_to be_empty }
    end
  end

  describe "the GMO window" do
    # A non-viral delivery is not a shortcut, and the answer says so either
    # way.
    it "says the clinical-trial regime applies whichever the answer is" do
      %w[aav rnp].each do |delivery|
        result = described_class.run(:gmo, document, delivery: delivery)
        expect(result.notes.join(" ")).to include("clinical-trial regime applies in addition")
      end
    end
  end

  describe "consent" do
    it "checks the six elements one by one" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "consent.json")
        File.write(path, JSON.generate(purpose: "research"))
        result = described_class.run(:consent, document, consent: path)
        expect(result.rows.length).to eq(RbBioLab::Safety::Consent::ELEMENTS.length)
        expect(result.rows.map { |row| row[1] }).to include("missing")
      end
    end
  end

  # The record stays in the local project store. Nothing in the window offers
  # to send it anywhere.
  describe "data protection" do
    it "says where the data sits and that nothing sends it anywhere" do
      document.project = project
      result = described_class.run(:privacy, document, {})
      expect(result.notes.join(" ")).to include("local project store")
      expect(described_class::ASKS[:privacy][:keys]).not_to include(:url, :endpoint, :upload)
    end
  end

  describe "the committee and the packet" do
    it "names a missing document rather than writing one" do
      result = described_class.run(:committee, document, **somatic)
      expect(result.columns.first).to eq("DOCUMENT")
      expect(result.rows.map { |row| row[1] }).to include("missing")
    end

    it "says RbBioLab AI files nothing and writes nothing that is missing" do
      Dir.mktmpdir do |dir|
        document.project = project
        result = described_class.run(:packet, document, output: File.join(dir, "submission"),
                                                        **somatic)
        expect(result.notes.join(" ")).to include("investigator writes it",
                                                  "Nothing has been filed")
      end
    end
  end

  # Silence is never a pass: missing evidence outranks a recorded failure.
  describe "the milestone gate" do
    it "answers insufficient_evidence when nothing is recorded" do
      result = described_class.run(:gate, document, milestone: "safety_studies")
      expect(result.title).to include("insufficient_evidence")
    end
  end

  describe "the animal models" do
    it "puts what a model cannot answer beside what it models" do
      result = described_class.run(:animal_models, document, {})
      expect(result.columns).to include("CANNOT ANSWER")
      result.rows.each { |row| expect(row.last.to_s).not_to be_empty }
    end
  end

  describe "the estimate" do
    it "answers in a range and shows no cost it was not quoted" do
      result = described_class.run(:estimate, document, {})
      expect(result.title).to match(/\d+–\d+ months/)
      expect(result.notes.join(" ")).to include("not quoted")
    end
  end

  describe "the dossier" do
    it "lists the modules with what is still outstanding" do
      Dir.mktmpdir do |dir|
        document.project = project
        result = described_class.run(:dossier, document, output: File.join(dir, "dossier"),
                                                         **somatic)
        expect(result.columns).to eq(%w[MODULE TITLE OUTSTANDING])
        expect(result.notes.join(" ")).to include("not a statement that the package suffices")
      end
    end
  end
end
