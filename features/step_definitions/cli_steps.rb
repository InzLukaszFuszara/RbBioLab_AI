# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

When("I run {string}") do |command|
  run_cli(*command.split)
end

Then("the command succeeds") do
  expect(status).to eq(0), "expected success, got status #{status}: #{cli_errors}"
end

Then("the command fails") do
  expect(status).to eq(1)
end

Then("the output has a candidate table with {int} rows") do |rows|
  expect(cli_output.lines.first).to match(/SPACER/)
  expect(cli_output.lines.length).to eq(rows + 1)
end

Then("the research-use-only statement is printed") do
  expect(cli_errors).to include("RESEARCH USE ONLY")
end

Then("the output is JSON with {int} candidates") do |count|
  parsed = JSON.parse(cli_output)
  expect(parsed.length).to eq(count)
  expect(parsed.first).to include("spacer", "pam", "rank_score")
end

Then("the output says the design is refused") do
  expect(cli_output).to match(/REFUSED/)
end

Then("no backtrace is printed") do
  expect(cli_errors).to match(/error:/)
  expect(cli_errors).not_to match(/\.rb:\d+:in/)
end
