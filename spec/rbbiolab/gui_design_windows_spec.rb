# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/design_windows"
require "rbbiolab/gui/document"

# What each window of the Home and Design tabs asks for, and what it answers.
# The window is driven here without a display; that the ribbon's button opens
# it at all is checked by the visual scenarios, which press the real widget.
RSpec.describe RbBioLab::Gui::DesignWindows do
  let(:document) do
    RbBioLab::Gui::Document.new.open(:fasta, File.expand_path("../../examples/HBB_exon1.fa",
                                                              __dir__))
  end

  it "asks only for parameters the command line also takes" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].each do |key|
        expect(RbBioLab::Parameters.key?(key)).to be(true), "#{id} asks for #{key}"
      end
      expect(asks[:required] - asks[:keys]).to be_empty
    end
  end

  it "prefills a form from what the window has open" do
    document.set(:nuclease, "SaCas9")
    expect(described_class.form(:find_guides, document).value(:nuclease)).to eq("SaCas9")
  end

  it "says how to open a sequence rather than failing on nil" do
    expect { described_class.run(:find_guides, RbBioLab::Gui::Document.new, {}) }
      .to raise_error(RbBioLab::Error, /Open FASTA/)
  end

  describe "the target context" do
    it "says what editing these cells can and cannot do" do
      result = described_class.run(:target_context, document, cell_type: "hspc")
      expect(result.title).to include("Haematopoietic")
      expect(result.lines.join(" ")).to include("HDR")
    end

    # The refusal comes from the safety gate in the domain layer. No setting in
    # the window reaches it, and it is shown as a refusal, not as an answer.
    it "refuses a germline cell type, as a refusal" do
      result = described_class.run(:target_context, document, cell_type: "zygote")
      expect(result).to be_refusal
      expect(result.lines.join(" ")).to include("germline")
    end
  end

  describe "the mechanism" do
    it "shows an uncertain classification as a verdict, not as a blank" do
      result = described_class.run(:mechanism, document, consequence: "missense", gene: "HBB")
      expect(result.title).to match(/uncertain \(low confidence\)/)
      expect(result.lines).not_to be_empty
    end
  end

  describe "the guide designer" do
    subject(:result) { described_class.run(:find_guides, document, top: 5, max_mismatches: 3) }

    it "ranks the candidates and keeps them where the next command finds them" do
      expect(result.rows.length).to eq(5)
      expect(document.guides.length).to eq(5)
    end

    it "says which scoring model ranked them" do
      expect(result.notes.last).to eq("model #{RbBioLab::Design::Scoring::MODEL_VERSION}")
    end
  end

  describe "the off-target scanner" do
    it "reports each hit with its bulge, so a loop is not read as mismatches" do
      spacer = described_class.run(:find_guides, document, top: 1).rows.first.first.to_s
      result = described_class.run(:scan_offtargets, document, spacer: spacer, max_mismatches: 3)
      expect(result.columns).to include("BULGE")
      expect(result.rows).not_to be_empty
    end

    it "runs off the main loop only when a genome has to be read record by record" do
      expect(described_class.long?(:scan_offtargets, document)).to be(false)
      document.set(:genome, "genome.fa")
      expect(described_class.long?(:scan_offtargets, document)).to be(true)
    end
  end

  describe "the editors" do
    it "predicts the repair products with the frameshift they imply" do
      result = described_class.run(:repair_outcomes, document, cut_site: 100)
      expect(result.notes.first).to match(/frameshift \d/)
    end

    it "sends an impossible substitution to prime editing instead of failing silently" do
      expect { described_class.run(:base_editor, document, position: 60, to: "G") }
        .to raise_error(RbBioLab::Error, /try prime editing/)
    end

    it "designs pegRNAs with their primer binding site and template" do
      result = described_class.run(:prime_editor, document, position: 60, to: "GTG")
      expect(result.columns).to include("PBS", "RT-TEMPLATE")
    end

    it "places a modulator's guides against the transcription start site" do
      result = described_class.run(:modulator, document, tss: 120)
      expect(result.columns).to include("TSS-DIST")
    end

    it "plans an insertion and names the pseudo-sites it may also land in" do
      result = described_class.run(:integrase, document, position: 120, cargo: 3000)
      expect(result.title).to include("Bxb1")
    end
  end
end
