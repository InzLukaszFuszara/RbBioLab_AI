# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"
require "rbbiolab/gui/immunity_windows"
require "rbbiolab/gui/document"

# The windows that answer whether the patient's immune system will recognise
# what is delivered. These examples check in the window that no binding score of
# this application's own appears, that the published figures are shown with
# their disagreement rather than averaged, that no window declares a construct
# safe or a patient ineligible, and that a peptide not found in a ligandome run
# is not reported as absent.
RSpec.describe RbBioLab::Gui::ImmunityWindows do
  let(:document) { RbBioLab::Gui::Document.new }
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("immunity-windows") do |dir|
      @scratch = dir
      example.run
    end
  end

  after { RbBioLab::Immunogenicity::Predictors.clear }

  def write(name, content)
    path = File.join(scratch, name)
    File.write(path, content)
    path
  end

  def run(id, values)
    described_class.run(id, document, values)
  end

  def protein_file
    write("protein.fa", ">p\nMKRTADGSEFCPGIIILLLVVVFFFKKRRHH\n")
  end

  it "runs every command it claims and no others" do
    expect(described_class::ASKS.keys)
      .to eq(%i[epitopes neoantigens deimmunise immunity ligandome])
    expect(described_class.runs?(:epitopes)).to be true
    expect(described_class.runs?(:guides)).to be false
  end

  it "declares a default for every optional choice" do
    described_class::ASKS.each do |id, asks|
      asks[:keys].reject { |key| asks[:required].include?(key) }.each do |key|
        parameter = RbBioLab::Parameters.fetch(key)
        next unless parameter[:kind] == :choice

        expect(parameter[:default] || described_class::DEFAULTS.dig(id, key))
          .not_to be_nil, "#{id}/#{key} is an optional dropdown with no default"
      end
    end
  end

  it "says in the title when no predictor is installed" do
    result = run(:epitopes, { residues: protein_file })
    expect(result.title).to include("no predictor installed")
    expect(result.notes.join(" ")).to include("Apache-2.0")
    expect(result.notes.join(" ")).to include("cannot be redistributed")
  end

  it "refuses to pretend a predictor that is not installed is" do
    expect { run(:epitopes, { residues: protein_file, predictor: "netmhcpan" }) }
      .to raise_error(RbBioLab::UnknownComponentError, /DTU academic licence/)
  end

  it "shows the published figures with their disagreement in the title" do
    result = run(:immunity, { antigen: "SpCas9" })
    expect(result.title).to include("range from 2.5 % to 58.0 %")
    expect(result.columns).to include("ASSAY", "COHORT")
  end

  it "says in every immunity answer that this is not an eligibility rule" do
    expect(run(:immunity, { antigen: "AAV8" }).notes.join(" "))
      .to include("not an eligibility rule")
  end

  it "marks the novel peptides that span the junction" do
    edited = write("edited.fa", ">e\nMKRTADGSEFQQWWYYRRTT\n")
    proteome = write("proteome.fa", ">ref\nMKRTADGSEFESPKKKRKV\n")
    result = run(:neoantigens, { residues: edited, proteome: proteome, junction: 11 })
    expect(result.rows.flatten).to include("spans the junction")
    expect(result.notes.join(" ")).to include("cannot have been used to delete the T cells")
  end

  it "applies no substitution, and says so in the title" do
    result = run(:deimmunise, { residues: protein_file, epitope: "FCPGIIILL" })
    expect(result.title).to include("none applied")
    expect(result.columns).to include("pI_SHIFT", "CAUTION")
  end

  it "writes the ligandome experiment with the reason for each requirement" do
    result = run(:ligandome, { antigen: "SpCas9", intended: ["KRTADGSEF"] })
    expect(result.columns).to include("WHY")
    expect(result.notes.join(" ")).to include("does not say whether a patient will mount")
  end

  it "does not report a peptide that was not found as absent" do
    result = run(:ligandome, { presented: ["KRTADGSEF"], intended: %w[KRTADGSEF MISSINGPEP] })
    expect(result.rows.flatten).to include("not found")
    expect(result.notes.join(" ")).to include("not evidence that it was not presented")
  end

  it "offers no field that could switch off a refusal, and none that uploads the HLA type" do
    fields = described_class::ASKS.values.flat_map { |asks| asks[:keys] }.map(&:to_s)
    expect(fields.grep(/germline|override|force|unsafe|skip|upload|submit|share/)).to be_empty
  end

  # The phrase "safe for a patient" does appear — inside the sentence that
  # refuses to say it. So the test is that every mention of safety is a denial,
  # which is a stronger check than the absence of the word.
  it "never claims safety, and denies it where the subject comes up" do
    answers = [run(:epitopes, { residues: protein_file }),
               run(:immunity, { antigen: "SpCas9" }),
               run(:ligandome, { antigen: "SpCas9" })]
    answers.each do |result|
      sentences = ([result.title] + result.rows.flatten + Array(result.notes))
                  .join(" ").split(/(?<=\.)\s+/)
      sentences.grep(/\bsafe\b/i).each do |sentence|
        expect(sentence).to match(/does not say|not a (clinical|safety)|never says/i),
                            "a safety claim was made: #{sentence}"
      end
    end
  end
end
