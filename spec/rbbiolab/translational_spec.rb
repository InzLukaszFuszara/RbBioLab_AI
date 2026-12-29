# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe "the translational path" do
  describe RbBioLab::Translate::Milestone do
    it "orders the path from a target to a trial" do
      expect(described_class.path.map(&:name).first).to eq(:target_selection)
      expect(described_class.path.map(&:name).last).to eq(:first_in_human)
      expect(described_class.path.map(&:order)).to eq((1..7).to_a)
    end

    it "names what each milestone has to show, in measurable terms" do
      step = described_class.find(:lead_selection)
      expect(step.exit_criteria).to include(a_string_including("target cell type"))
      expect(step.evidence_keys).to include(:editing_rate, :off_target)
    end

    it "refuses a milestone it does not know" do
      expect { described_class.find(:marketing) }.to raise_error(RbBioLab::Error, /unknown/)
    end

    it "reports what a milestone unlocks and what it waits on" do
      expect(described_class.next_after(:safety_studies).map(&:name)).to eq([:regulatory])
      expect(described_class.blocked_by(:first_in_human).map(&:name))
        .to include(:regulatory, :safety_studies, :manufacturing)
    end

    it "says plainly that it does not calculate the first dose" do
      expect(described_class.find(:first_in_human).note)
        .to include("does not calculate the starting dose")
    end
  end

  describe RbBioLab::Translate::AnimalModel do
    it "says what a humanised mouse cannot answer" do
      model = described_class.find(:nbsgw)
      expect(model.answers).to include(a_string_including("engraftment"))
      expect(model.cannot_answer).to include(a_string_including("immune response"))
      expect(model).not_to be_immunocompetent
    end

    it "treats the macaque as the model that answers immunity and not dose" do
      model = described_class.find(:macaque)
      expect(model).to be_immunocompetent
      expect(model.cannot_answer).to include(a_string_including("a human dose"))
    end

    it "refuses a question it has no model for rather than offering a wrong one" do
      expect { described_class.for(:human_efficacy) }
        .to raise_error(RbBioLab::Error, /no model listed/)
    end

    it "reports the questions a set of models leaves unanswered" do
      expect(described_class.gaps(%i[nsg mdx])).to include(:immunity)
      expect(described_class.gaps(%i[nsg mdx macaque])).not_to include(:immunity)
    end

    it "refuses a person as a model" do
      expect { described_class.refuse_person!("human") }
        .to raise_error(RbBioLab::SafetyRefusal)
    end
  end

  describe RbBioLab::Translate::Toxicology do
    it "asks for clonality only where the vector integrates" do
      expect(described_class.plan(delivery: :lentivirus, cells: :hspc)).to be_clonality
      expect(described_class.plan(delivery: :rnp, cells: :hspc)).not_to be_clonality
    end

    it "asks for tumorigenicity where the cells are expanded or self-renewing" do
      names = described_class.plan(delivery: :rnp, expanded: true).studies.map(&:name)
      expect(names).to include(:tumorigenicity)
    end

    it "always asks for a measured off-target assay and for structural variants" do
      names = described_class.plan(delivery: :rnp).studies.map(&:name)
      expect(names).to include(:off_target_in_vivo, :structural_variants)
      study = described_class.study(:off_target_in_vivo)
      expect(study.when_needed).to include("prediction alone is not evidence")
    end

    it "samples the gonads for a systemic product, as a safety study" do
      names = described_class.plan(delivery: :aav).studies.map(&:name)
      expect(names).to include(:germline_transmission)
      expect(described_class.plan(delivery: :gold, systemic: false).studies.map(&:name))
        .not_to include(:germline_transmission)
    end

    it "does not claim to say when enough has been done" do
      expect(described_class.plan(delivery: :rnp).notes.join(" "))
        .to include("RbBioLab AI does not say when enough has been done")
    end
  end

  describe RbBioLab::Translate::Decision do
    it "returns insufficient evidence, not a no-go, when evidence is missing" do
      verdict = described_class.judge(:lead_selection, evidence: { editing_rate: true })
      expect(verdict.outcome).to eq(:insufficient_evidence)
      expect(verdict).not_to be_go
      expect(verdict.missing.map(&:key)).to include(:off_target, :outcomes)
    end

    it "returns a go only when every requested piece of evidence is recorded" do
      verdict = described_class.judge(:lead_selection,
                                      evidence: { editing_rate: { pass: true },
                                                  off_target: { pass: true },
                                                  outcomes: { pass: true } })
      expect(verdict.outcome).to eq(:go)
    end

    it "returns a no-go for a recorded failure" do
      verdict = described_class.judge(:lead_selection,
                                      evidence: { editing_rate: { pass: true },
                                                  off_target: { pass: false, note: "a cut in " \
                                                                                   "an exon" },
                                                  outcomes: true })
      expect(verdict.outcome).to eq(:no_go)
      expect(verdict.failures.first.reason).to include("a cut in an exon")
    end

    it "lets missing evidence outrank a failure" do
      verdict = described_class.judge(:lead_selection,
                                      evidence: { editing_rate: { pass: false } })
      expect(verdict.outcome).to eq(:insufficient_evidence)
    end

    it "reads a JSON project's string keys" do
      verdict = described_class.judge(:target_selection,
                                      evidence: { "mechanism" => true, "strategy" => true })
      expect(verdict.outcome).to eq(:go)
    end

    it "says a gate is a record of a decision, not a permission" do
      expect(described_class.judge(:target_selection).note).to include("not a permission")
    end

    it "routes a programme across several gates" do
      passed = described_class.judge(:target_selection,
                                     evidence: { mechanism: true, strategy: true })
      waiting = described_class.judge(:lead_selection)
      route = described_class.route([passed, waiting])
      expect(route[:passed]).to eq([:target_selection])
      expect(route[:open]).to include(:lead_selection)
      expect(route[:waiting]).to eq([:lead_selection])
    end
  end

  describe RbBioLab::Translate::Estimate do
    it "answers in a range and never in a single number" do
      span = described_class.duration(%i[lead_selection])
      expect(span.months).to be_a(Range)
      expect(span.months.first).to be < span.months.last
    end

    it "runs milestones in parallel unless told otherwise" do
      names = %i[safety_studies manufacturing]
      parallel = described_class.duration(names).months
      serial = described_class.duration(names, parallel: false).months
      expect(parallel.last).to be < serial.last
    end

    it "adds up the prerequisites along a chain" do
      span = described_class.duration(%i[lead_selection proof_of_concept])
      expect(span.months.first).to eq(6 + 9)
    end

    it "cites a statutory clock to its article" do
      expect(described_class::CLOCKS[:us_ind][:basis]).to include("21 CFR 312.40")
      expect(described_class::CLOCKS[:eu_part_one][:basis]).to include("536/2014")
    end

    it "refuses to total a programme with an unpriced stage" do
      costing = described_class.cost(quotes: { manufacturing: 1_400_000 },
                                     stages: %i[manufacturing safety_studies])
      expect(costing.total).to be_nil
      expect(costing).not_to be_complete
      expect(costing.note).to include("does not invent one")
    end

    it "adds up the quotes it was given, and nothing else" do
      costing = described_class.cost(quotes: { manufacturing: 1_400_000,
                                               safety_studies: 900_000 })
      expect(costing.total).to eq(2_300_000)
      expect(costing).to be_complete
    end
  end

  describe RbBioLab::Translate::Dossier do
    let(:design) do
      { gene: "HBB", germline: false, delivery: :lentivirus, cells: :hspc,
        strategy: "knock-in" }
    end
    let(:project) { RbBioLab::Project.new(name: "Sickle programme", gene: "HBB", design: design) }

    it "lays the dossier out in the Common Technical Document's five modules" do
      dossier = described_class.assemble(project, design: design)
      expect(dossier.modules.map(&:number)).to eq([1, 2, 3, 4, 5])
      expect(dossier.modules.map(&:title)).to include(a_string_including("Module 3 — Quality"))
    end

    it "lists what only the sponsor can write as outstanding" do
      dossier = described_class.assemble(project, design: design)
      expect(dossier).not_to be_complete
      expect(dossier.outstanding).to include("clinical trial protocol", "investigator's brochure")
    end

    it "drops a document the sponsor says it already holds" do
      dossier = described_class.assemble(project, design: design,
                                                  held: ["investigator's brochure"])
      expect(dossier.outstanding).not_to include("investigator's brochure")
      expect(dossier.outstanding).to include("clinical trial protocol")
    end

    it "carries the GMO status of the delivery into module 3" do
      quality = described_class.assemble(project, design: design).modules[2]
      expect(quality.parts.first.lines.join(" ")).to include("contained_use")
    end

    it "names the non-clinical studies the delivery requires" do
      non_clinical = described_class.assemble(project, design: design).modules[3]
      expect(non_clinical.parts.first.lines.join(" "))
        .to include("Insertional mutagenesis")
    end

    it "says in module 5 that it does not calculate a human starting dose" do
      clinical = described_class.assemble(project, design: design).modules[4]
      expect(clinical.parts.first.lines.join(" "))
        .to include("does not calculate a starting dose for a person")
    end

    it "refuses to assemble a dossier for a refused design" do
      expect { described_class.assemble(project, design: design.merge(context: "zygote")) }
        .to raise_error(RbBioLab::SafetyRefusal)
    end

    it "writes one file per module plus an index" do
      Dir.mktmpdir do |dir|
        paths = described_class.write(described_class.assemble(project, design: design), dir)
        expect(paths.length).to eq(6)
        expect(File.read(paths.first, encoding: "UTF-8")).to include("Not a submission")
        expect(File.read(paths.last, encoding: "UTF-8")).to include("Module 5")
      end
    end

    it "never claims to file anything" do
      expect(described_class::STATEMENT).to include("Nothing is filed by RbBioLab AI")
    end
  end
end
