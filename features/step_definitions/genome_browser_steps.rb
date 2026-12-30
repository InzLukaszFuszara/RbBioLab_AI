# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"
require "rbbiolab/gui/browser_windows"
require "rbbiolab/gui/document"

# The genome browser, v3.0.0. Every step goes through the window.
def browser_window(id, values)
  RbBioLab::Gui::BrowserWindows.run(id, RbBioLab::Gui::Document.new, values)
end

def browser_text
  result = @browser_result
  ([result.title] + result.rows.flatten + Array(result.notes)).join(" ")
end

When("I put accessibility from HSPC and a ChromHMM state from K562 on one frame") do
  @browser_refusal = begin
    RbBioLab::Browser::Tracks.view(
      cell_type: "HSPC", locus: 5_225_000...5_230_000,
      layers: [{ kind: :accessibility, features: [[5_226_000, 5_226_400, 0.8]] },
               { kind: :states, biosample: "K562", features: [[5_226_000, 5_227_000, 0.5]] }]
    )
    nil
  rescue ArgumentError => e
    e
  end
end

When("I draw a guide candidate over the accessibility track in HSPC") do
  @browser_result = browser_window(
    :browse, { cell_type: "HSPC", locus: "5225000-5230000",
               layers: { "accessibility" => "5226000-5226400:0.8",
                         "guides" => "5226100-5226123" } }
  )
end

When("I map ten reads where half are fully methylated and half are not") do
  @browser_result = browser_window(
    :heatmap, { reads: (%w[11111] * 5) + (%w[00000] * 5), positions: [1, 2, 3, 4, 5] }
  )
end

When("I map reads that cover no CpG in the region") do
  @browser_result = browser_window(:heatmap, { reads: %w[..... .....] })
end

When("I ask what is within reach of a target inside a domain") do
  @browser_result = browser_window(
    :contacts, { matrix: ["1|0.7|0.1", "0.7|1|0.2", "0.1|0.2|1"],
                 bins: [5_220_000, 5_240_000, 5_260_000], bin_size: 20_000,
                 boundaries: [5_240_000], reach_genes: { "HBB" => "5225464-5229395" },
                 position: 5_226_000 }
  )
end

When("I draw a protein whose edited region no peptide covers") do
  @browser_result = browser_window(
    :linear, { residue_count: 480, ruler_domains: { "kinase" => "40-300" }, ptms: [221],
               coverage: %w[40-120 300-480], edit_region: "121-180" }
  )
end

When("I annotate a spectrum against the peptide PEPTIDEK") do
  @browser_result = browser_window(:ions, { peaks: ["147.1128|2400"], peptide: "PEPTIDEK" })
end

Then("the browser refuses the frame") do
  expect(@browser_refusal).to be_a(ArgumentError)
end

Then("the refusal says the average would be a picture of neither") do
  expect(@browser_refusal.message).to include("picture of neither")
end

Then("the view says a guide drawn over a track is a position") do
  expect(browser_text).to include("is a position")
end

Then("the view says the tracks were not measured in the same cells at the same time") do
  expect(browser_text).to include("not of cells or of time")
end

Then("the map shows two distinct patterns") do
  expect(@browser_result.title).to include("2 distinct pattern(s)")
end

Then("the map says the mean over them describes no molecule in the mixture") do
  expect(browser_text).to include("describes no molecule in it")
end

Then("the map says that is a coverage result rather than a methylation result") do
  expect(browser_text).to include("coverage result, not a")
end

Then("the panel lists the gene in that domain") do
  expect(@browser_result.rows.map(&:first)).to include("HBB")
end

Then("the panel says reach is where to start looking rather than the answer") do
  expect(browser_text).to include("where to start looking")
end

Then("the view says in its title that the edited region is not covered") do
  expect(@browser_result.title).to include("the edited region is not covered")
end

Then("the view says an uncovered region is unmeasured rather than unchanged") do
  expect(browser_text).to include("unmeasured, not unchanged")
end

Then("the ions that did not match are listed beside the ones that did") do
  expect(@browser_result.rows.map(&:last)).to include("no")
  expect(@browser_result.rows.map(&:last).join(" ")).to include("yes")
end

Then("the view says the identification was the search engine's") do
  expect(browser_text).to include("the identification is the search engine's")
end
