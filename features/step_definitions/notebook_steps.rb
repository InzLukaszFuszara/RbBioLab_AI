# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"

Given("a protocol for RNP electroporation") do
  @steps = [{ text: "Thaw the RNP on ice", duration_min: 10, critical: true },
            { text: "Electroporate at 1700 V, 20 ms", duration_min: 5, critical: true }]
  @protocol = RbBioLab::Lab::Protocol.build(name: "RNP electroporation", steps: @steps)
end

When("I change the voltage in the protocol") do
  changed = @steps.dup
  changed[1] = { text: "Electroporate at 1400 V, 20 ms", duration_min: 5 }
  @revision = RbBioLab::Lab::Protocol.revise(@protocol, steps: changed)
end

Then("the change is a new version that names the digest it supersedes") do
  expect(@revision.version).to eq(2)
  expect(@revision.supersedes).to eq(@protocol.digest)
end

Then("the first version still has its own digest") do
  expect(@revision.digest).not_to eq(@protocol.digest)
  expect(@protocol).to be_frozen
end

Then("the diff names the step whose text changed") do
  expect(RbBioLab::Lab::Protocol.diff(@protocol, @revision)[:changed]).to eq([2])
end

Given("a project with an experiment run under the protocol") do
  step("a protocol for RNP electroporation")
  @project = RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                                   design: { target: :somatic, cells: :hspc, purpose: :research })
  construct = @project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
  @experiment = @project.add_experiment(construct_id: construct[:id], title: "editing rate",
                                        protocol: @protocol.digest)
  @project.attach_data(experiment_id: @experiment[:id], path: "reads.fastq", kind: :fastq)
end

When("I revise the protocol afterwards") do
  @revision = RbBioLab::Lab::Protocol.revise(@protocol, steps: [{ text: "Electroporate at 1400 V" }])
end

Then("the report warns that the experiment followed another version") do
  document = RbBioLab::Lab::Report.build(@project, experiment_id: @experiment[:id],
                                                   protocol: @revision)
  expect(document.section(:protocol).join(" ")).to match(/WARNING: the experiment records protocol/)
end

Given("{int} ug of a plasmid in the inventory") do |amount|
  @inventory = RbBioLab::Lab::Inventory.new
  @inventory.add(kind: :plasmid, name: "pX458-HBB-g3", amount: amount, unit: "ug",
                 location: "-20 box 3 A1")
end

When("I try to take out {int} ug") do |amount|
  @refusal = begin
    @inventory.consume(name: "pX458-HBB-g3", amount: amount)
    nil
  rescue RbBioLab::Error => e
    e
  end
end

Then("RbBioLab AI refuses and says how much is left") do
  expect(@refusal).to be_a(RbBioLab::Error)
  expect(@refusal.message).to include("40 ug left")
end

When("I restock it from a new lot") do
  @inventory.restock(name: "pX458-HBB-g3", amount: 20, lot: "mp-2026-12")
end

Then("the movement names the lot, so a lot-dependent result stays traceable") do
  expect(@inventory.history("pX458-HBB-g3").last[:note]).to eq("lot mp-2026-12")
end

Given("cells thawed at passage {int}") do |passage|
  @lineage = RbBioLab::Lab::Sample::Lineage.new(name: "HEK293T-HBB", cell_type: :hek293t)
  @passage = @lineage.thaw(passage: passage, vial: "wc-2026-04")
end

When("I split them 1:{int} and then 1:{int}") do |first, second|
  @passage = @lineage.split(from: @passage[:id], ratio: first)
  @passage = @lineage.split(from: @passage[:id], ratio: second)
end

Then("the record says {float} population doublings since the thaw") do |doublings|
  expect(@lineage.cumulative_doublings(@passage[:id])).to eq(doublings)
end

Then("the figure says it came from the split ratios") do
  document = RbBioLab::Lab::Report.sample_lines(@lineage, @passage[:id])
  expect(document.join(" ")).to include("from the split ratios")
end

Then("the record warns that no STR profile and no mycoplasma test are on file") do
  warnings = @lineage.warnings(@passage[:id]).join(" ")
  expect(warnings).to match(/str profile/i).and match(/mycoplasma/i)
end

Given("a project with a construct nothing was done with") do
  step("a project with an experiment run under the protocol")
  @project.add_construct(name: "pX458-HBB-g7", kind: :plasmid)
end

Then("the register names the unused construct") do
  gaps = RbBioLab::Lab::Register.gaps(@project)
  expect(gaps.select { |gap| gap[:kind] == :construct_unused }.map { |gap| gap[:subject] })
    .to eq(["pX458-HBB-g7"])
end

Then("an open experiment is named as open rather than as an error") do
  gaps = RbBioLab::Lab::Register.gaps(@project)
  expect(gaps.map { |gap| gap[:kind] }).to include(:experiment_open)
end

When("I write an amplicon pipeline with an image pinned by tag") do
  @refusal = begin
    RbBioLab::Lab::Pipeline.plan(:amplicon, engine: :nextflow,
                                            containers: { cutadapt: "cutadapt:latest" })
    nil
  rescue RbBioLab::Error => e
    e
  end
end

Then("RbBioLab AI refuses, because a tag moves under the record") do
  expect(@refusal.message).to include("pin it by digest")
end

When("I write an amplicon pipeline for Nextflow") do
  @plan = RbBioLab::Lab::Pipeline.plan(
    :amplicon, engine: :nextflow,
               containers: { cutadapt: "quay.io/bio/cutadapt@sha256:#{"a" * 64}" }
  )
  Dir.mktmpdir { |dir| @written = RbBioLab::Lab::Pipeline.write(@plan, dir).map { |p| File.read(p) } }
end

Then("the files say that nothing has been executed") do
  expect(@plan.executed?).to be(false)
  expect(@written.join("\n")).to include("Nothing has been executed")
end

Then("a tool with no container is listed rather than left out") do
  expect(RbBioLab::Lab::Pipeline.container_lines(@plan).join(" ")).to match(/minimap2.*not pinned/)
end

Given("a sealed audit trail of a project") do
  step("a project with an experiment run under the protocol")
  @sealed = RbBioLab::Lab::Audit.seal(@project.audit)
end

When("an entry in the middle is edited") do
  @sealed[1] = @sealed[1].merge(name: "pX458-HBB-g7")
end

Then("verification names the entry where the chain breaks") do
  expect(RbBioLab::Lab::Audit.verify(@sealed)).to include(ok: false, broken_at: 1)
end

When("I correct an entry") do
  @superseded = @sealed[1]
  @sealed = RbBioLab::Lab::Audit.correction(@sealed, supersedes: @superseded[:digest],
                                                     reason: "wrong tube")
end

Then("both the correction and the entry it supersedes stay in the trail") do
  expect(@sealed).to include(@superseded)
  expect(@sealed.last[:event]).to eq(:correction)
  expect(RbBioLab::Lab::Audit.verify(@sealed)).to include(ok: true)
end

When("I export the report as PDF") do
  @document = RbBioLab::Lab::Report.build(@project, experiment_id: @experiment[:id],
                                                    protocol: @protocol)
  @pdf = RbBioLab::Lab::Report.pdf_bytes(@document)
end

Then("the PDF opens with a PDF header and carries the report's text") do
  expect(@pdf).to start_with("%PDF-1.4")
  expect(@pdf).to include("HBB correction")
end

Then("the sections with nothing behind them say so") do
  expect(@document.empty_sections).not_to be_empty
  expect(@pdf).to include("Not on record.")
end
