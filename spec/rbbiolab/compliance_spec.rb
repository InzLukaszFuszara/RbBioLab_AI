# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe RbBioLab::Safety::Gmo do
  it "calls a lentiviral vector a modified organism and asks for notification" do
    obligation = described_class.classify(delivery: :lentivirus)
    expect(obligation.regime).to eq(:contained_use)
    expect(obligation).to be_notifiable
    expect(obligation.steps.join(" ")).to match(/notification of category 2/)
  end

  it "puts AAV in category 1 and still notifies it" do
    obligation = described_class.classify(delivery: :aav)
    expect(obligation.category).to eq(1)
    expect(obligation).to be_notifiable
  end

  it "raises no GMO obligation for a ribonucleoprotein" do
    obligation = described_class.classify(delivery: :rnp)
    expect(obligation.regime).to eq(:none)
    expect(obligation).not_to be_notifiable
    expect(obligation.notes.join(" ")).to match(/clinical-trial regime still applies/)
  end

  it "raises none for a CRISPR-Gold particle either" do
    expect(described_class.classify(delivery: :gold).regime).to eq(:none)
  end

  it "moves work that leaves the laboratory to deliberate release" do
    obligation = described_class.classify(delivery: :aav, release: true)
    expect(obligation.regime).to eq(:deliberate_release)
    expect(obligation.instruments.join(" ")).to include("2001/18/EC")
  end

  it "asks for consent rather than notification above category 2" do
    allow(described_class).to receive(:steps_for).and_call_original
    expect(described_class.steps_for(:contained_use, 3).join(" ")).to match(/consent, not merely/)
  end

  it "says that edited human cells are not a modified organism under these acts" do
    obligation = described_class.classify(delivery: :lentivirus, host: "human primary cells")
    expect(obligation.notes.join(" ")).to match(/not a genetically modified organism/)
  end

  it "names the Polish authority and register" do
    expect(described_class.classify(delivery: :aav).authority).to include("Minister Klimatu")
  end

  it "refuses a delivery format it does not know" do
    expect { described_class.classify(delivery: :telepathy) }
      .to raise_error(RbBioLab::Error, /unknown delivery format/)
  end
end

RSpec.describe RbBioLab::Safety::Consent do
  let(:record) do
    { purpose: "HBB correction", withdrawal: true, findings: :actionable,
      secondary_use: :related, retention_years: 20, signed_on: Date.today.to_s }
  end

  it "accepts a record that carries every element" do
    expect(described_class.review(record)).to be_clean
  end

  it "names a missing element and says what it is for" do
    review = described_class.review(record.except(:findings))
    expect(review).not_to be_complete
    expect(review.missing.first).to include(element: :findings)
    expect(review.missing.first[:why]).to match(/incidental finding/)
  end

  it "warns about a use the consented purpose does not cover" do
    review = described_class.review(record, protocol: "muscular dystrophy")
    expect(review.warnings.join(" ")).to match(/does not cover/)
  end

  it "accepts the use when the record is broad consent" do
    broad = record.merge(secondary_use: :broad)
    expect(described_class.covers?(broad, "anything else")).to be(true)
  end

  it "covers nothing when no purpose was recorded" do
    expect(described_class.covers?(record.merge(purpose: ""), "HBB correction")).to be(false)
  end

  it "reports a consent older than five years as one to renew" do
    old = record.merge(signed_on: (Date.today - (6 * 365)).to_s)
    expect(described_class.review(old).warnings.join(" ")).to match(/years old/)
  end

  it "warns about open-ended retention" do
    expect(described_class.review(record.merge(retention_years: "indefinite")).warnings.join(" "))
      .to match(/nobody decided to keep/)
  end
end

RSpec.describe RbBioLab::Safety::DataProtection do
  let(:project) do
    RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                          design: { target: :somatic, cells: :hspc, purpose: :research })
  end
  let(:consent) do
    { purpose: "HBB correction", withdrawal: true, findings: :none, secondary_use: :none,
      retention_years: 10, signed_on: Date.today.to_s }
  end

  def with_variants
    construct = project.add_construct(name: "pX458", kind: :plasmid)
    experiment = project.add_experiment(construct_id: construct[:id], title: "run")
    project.attach_data(experiment_id: experiment[:id], path: "patient.vcf", kind: :vcf)
    project
  end

  it "finds no special-category data in a project with none" do
    check = described_class.check(project)
    expect(check).not_to be_special_category
    expect(check.obligations).to be_empty
  end

  it "treats an attached VCF as special-category data" do
    expect(described_class.check(with_variants)).to be_special_category
  end

  it "rests on explicit consent when the record is complete" do
    expect(described_class.check(with_variants, consent: consent).ground).to include("9(2)(a)")
  end

  it "falls back to the research ground when no record is attached" do
    check = described_class.check(with_variants)
    expect(check.ground).to include("9(2)(j)")
    expect(check.findings.join(" ")).to match(/no consent record is attached/)
  end

  it "lists the data protection impact assessment among the obligations" do
    expect(described_class.check(with_variants).obligations.join(" ")).to include("Article 35")
  end

  it "says the patient file stays on this machine" do
    expect(described_class.check(with_variants).notes.join(" "))
      .to match(/stay on this machine/).and match(/never leaves the machine/)
  end
end

RSpec.describe RbBioLab::Safety::Ethics do
  it "sends a trial to the Naczelna Komisja Bioetyczna" do
    submission = described_class.review(:clinical_trial)
    expect(submission.committee).to eq("Naczelna Komisja Bioetyczna")
    expect(submission.basis).to include("9 marca 2023")
  end

  it "names the documents a submission is missing" do
    submission = described_class.review(:human_material, provided: %w[protocol consent_form])
    expect(submission.missing.map { |doc| doc[:name] })
      .to contain_exactly("information_sheet", "data_plan", "investigator_cv")
  end

  it "says that no answer is not an approval" do
    expect(described_class.review(:laboratory).notes.join(" "))
      .to match(/No answer is not an approval/)
  end

  it "reads a trial out of a design that names patients" do
    expect(described_class.study_for(subjects: "patients")).to eq(:clinical_trial)
  end

  it "reads human material out of a design with patient variants" do
    expect(described_class.study_for(patient_variants: true)).to eq(:human_material)
  end

  it "treats anything else as laboratory work" do
    expect(described_class.study_for(gene: "HBB")).to eq(:laboratory)
  end

  it "refuses a study kind it does not know" do
    expect { described_class.review(:vibes) }.to raise_error(RbBioLab::Error, /unknown study kind/)
  end
end

RSpec.describe RbBioLab::Safety::Programme do
  it "enters through a clinical trial application in the union" do
    expect(described_class.plan(:eu).entry).to include("536/2014")
  end

  it "enters through an IND in the United States, and names RMAT" do
    plan = described_class.plan(:us)
    expect(plan.entry).to include("21 CFR Part 312")
    expect(plan.expedited.join(" ")).to include("RMAT")
  end

  it "puts the toxicology under GLP and the manufacturing under GMP" do
    plan = described_class.plan(:eu)
    expect(plan.stage(:non_clinical).standard).to include("Good Laboratory Practice")
    expect(plan.stage(:manufacturing).standard).to include("GMP for advanced therapy")
  end

  it "asks the potency assay to measure editing, not only protein" do
    expect(described_class.plan(:eu).stage(:cmc).outputs.join(" ")).to include("measures editing")
  end

  it "says the starting dose is not calculated here" do
    expect(described_class.plan(:eu).stage(:first_in_human).note)
      .to include("does not calculate it")
  end

  it "says it is not an assurance that a package is sufficient" do
    expect(described_class.plan(:eu).notes.join(" ")).to include("regulator decides that")
  end

  it "refuses a route it does not map" do
    expect { described_class.plan(:mars) }.to raise_error(RbBioLab::Error, /no programme map/)
  end
end

RSpec.describe RbBioLab::Safety::Packet do
  let(:project) do
    RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                          design: { target: :somatic, cells: :hspc, purpose: :research })
  end
  let(:design) do
    { gene: "HBB", context: :hspc, delivery: "lentivirus", patient_variants: true,
      host: "human primary cells" }
  end
  let(:consent) do
    { purpose: "HBB correction", withdrawal: true, findings: :none, secondary_use: :none,
      retention_years: 10, signed_on: Date.today.to_s }
  end

  def packet(**extra)
    described_class.assemble(project, design: design, consent: consent, **extra)
  end

  it "prepares every section it can answer" do
    expect(packet.filled).to include("01-safety-gate", "03-gmo", "05-data-protection",
                                     "07-regulatory-path")
  end

  it "reads the study kind from the design" do
    expect(packet.study).to eq(:human_material)
  end

  it "is incomplete while a document nobody wrote is missing" do
    expect(packet).not_to be_complete
    expect(packet.missing.map { |doc| doc[:name] }).to include("investigator_cv")
  end

  it "is complete when every document is provided" do
    documents = RbBioLab::Safety::Ethics::DOCUMENTS[:human_material]
    expect(packet(provided: documents)).to be_complete
  end

  it "refuses to assemble a packet for a germline design" do
    expect { described_class.assemble(project, design: { context: :embryo }) }
      .to raise_error(RbBioLab::SafetyRefusal)
  end

  it "writes one file per section plus an index" do
    Dir.mktmpdir do |dir|
      paths = described_class.write(packet, dir)
      expect(File.basename(paths.first)).to eq("README.md")
      expect(paths.length).to eq(packet.sections.length + 1)
      expect(File.read(paths.first)).to include("Still to be written by the investigator")
    end
  end

  it "carries the research-use-only statement into the index" do
    Dir.mktmpdir do |dir|
      index = described_class.write(packet, dir).first
      expect(File.read(index)).to include(RbBioLab::Safety::RESEARCH_USE_ONLY)
    end
  end
end

RSpec.describe RbBioLab::Safety::SensitiveGenes do
  it "sorts a listed gene into the kind of oversight it needs" do
    expect(described_class.kind("MSTN")).to eq(:enhancement)
    expect(described_class.kind("APOE")).to eq(:heritable_pressure)
    expect(described_class.kind("HERC2")).to eq(:trait)
  end

  it "returns nothing for a gene that is not listed" do
    expect(described_class.kind("HBB")).to be_nil
    expect(described_class.flag("HBB")).to be_nil
  end

  it "gives every listed gene a reason" do
    expect(described_class.listed).to all(include(:gene, :reason, :kind))
    expect(described_class.listed.map { |entry| entry[:reason] }).to all(be_a(String))
  end

  it "still flags a listed gene through the gate without refusing it" do
    verdict = RbBioLab::Safety::Gate.evaluate(gene: "MSTN", context: :muscle)
    expect(verdict.status).to eq(:flagged)
    expect(verdict).to be_allowed
  end
end
