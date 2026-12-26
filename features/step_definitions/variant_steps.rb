# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Given("the patient variant file {string} on chromosome {string}") do |file, chromosome|
  @variants = RbBioLab::IO::Vcf.read(File.join(EXAMPLES, file))
  @chromosome = chromosome
end

When("I design guides with {word} and apply the patient's variants") do |nuclease|
  self.guides = RbBioLab.design_guides(sequence, nuclease: nuclease, variants: @variants,
                                                 chromosome: @chromosome)
end

Then("some candidates are reported as invalidated") do
  expect(guides.count { |entry| entry[:assessment].invalidated? }).to be_positive
end

Then("every invalidated candidate says why it was rejected") do
  guides.select { |entry| entry[:assessment].invalidated? }.each do |entry|
    expect(entry[:assessment].reasons).not_to be_empty
  end
end

Then("invalidated candidates are still listed, not dropped") do
  plain = RbBioLab.design_guides(sequence, nuclease: "SpCas9")
  expect(guides.length).to eq(plain.length)
end

Then("the first candidate is usable for this patient") do
  expect(guides.first[:assessment]).to be_usable
end

Then("no candidate carries a patient status") do
  expect(guides.map { |entry| entry[:assessment] }.compact).to be_empty
end

Then("the output has a patient column") do
  expect(cli_output.lines.first).to match(/PATIENT/)
end
