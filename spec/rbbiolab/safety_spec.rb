# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Safety do
  describe RbBioLab::Safety::Gate do
    it "passes an ordinary somatic design" do
      verdict = described_class.evaluate(gene: "HBB", context: :hspc, delivery: "rnp",
                                         intent: "sickle cell correction ex vivo")
      expect(verdict.status).to eq(:pass)
      expect(verdict).to be_allowed
    end

    # KNOWLEDGE.md §5: germline editing is a hard conceptual block.
    %i[zygote embryo oocyte sperm germ_cell].each do |context|
      it "refuses a design in #{context}" do
        verdict = described_class.evaluate(gene: "HBB", context: context)
        expect(verdict.status).to eq(:refused)
        expect(verdict).not_to be_allowed
      end
    end

    it "refuses a design that declares itself heritable" do
      expect(described_class.evaluate(gene: "HBB", heritable: true).status).to eq(:refused)
    end

    it "refuses germline intent written in free text" do
      verdict = described_class.evaluate(gene: "HBB", context: :fibroblast,
                                         intent: "preimplantation correction of an inherited variant")
      expect(verdict.status).to eq(:refused)
    end

    it "cannot be overridden by a flag in the design" do
      verdict = described_class.evaluate(gene: "HBB", context: :embryo,
                                         override_safety: true, approved: true, force: true)
      expect(verdict.status).to eq(:refused)
    end

    it "raises SafetyRefusal when the gate is enforced" do
      expect { described_class.enforce!(gene: "HBB", context: :embryo) }
        .to raise_error(RbBioLab::SafetyRefusal, /germline/)
    end

    it "flags a sensitive gene without refusing it" do
      verdict = described_class.evaluate(gene: "MSTN", context: :myoblast)
      expect(verdict.status).to eq(:flagged)
      expect(verdict).to be_allowed
      expect(verdict.flags.first).to match(/enhancement/)
    end

    it "notes the oncogenic risk of editing a tumour suppressor" do
      verdict = described_class.evaluate(gene: "TP53", context: :hek293)
      expect(verdict.notes.join).to match(/tumour suppressor/)
    end

    it "notes that patient data stays local" do
      verdict = described_class.evaluate(gene: "HBB", patient_variants: "patient.vcf")
      expect(verdict.notes.join).to match(/local project store/)
    end

    it "accepts a design whose keys are strings, as a project file has them" do
      verdict = described_class.evaluate("gene" => "HBB", "context" => "embryo")
      expect(verdict.status).to eq(:refused)
    end

    it "classifies viral delivery as BSL-2 with a GMO notification" do
      verdict = described_class.evaluate(gene: "HBB", delivery: "lentivirus")
      expect(verdict.biosafety[:containment]).to eq("BSL-2")
      expect(verdict.biosafety[:gmo_notification]).to be(true)
      expect(verdict.biosafety[:obligations]).to include(/viral vector handling/)
    end

    it "carries the research-use-only statement in its hash form" do
      expect(described_class.evaluate(gene: "HBB").to_h[:statement])
        .to eq(RbBioLab::Safety::RESEARCH_USE_ONLY)
    end
  end

  describe RbBioLab::Safety::SensitiveGenes do
    it "flags a listed gene case-insensitively" do
      expect(described_class.flag("mstn")).to match(/muscle mass/)
    end

    it "does not flag an unlisted gene" do
      expect(described_class.flag("HBB")).to be_nil
    end

    it "knows the tumour suppressors" do
      expect(described_class).to be_tumour_suppressor("BRCA1")
      expect(described_class).not_to be_tumour_suppressor("HBB")
    end
  end
end
