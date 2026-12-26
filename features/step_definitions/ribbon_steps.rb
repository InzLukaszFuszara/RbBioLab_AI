# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Then("the ribbon has the tabs {string}") do |titles|
  labels = RbBioLab::Gui::Ribbon::TABS.map { |tab| tab[:label] }
  expect(labels).to eq(titles.split(", "))
end

Then("every ribbon tab has at least one group of commands") do
  RbBioLab::Gui::Ribbon::TABS.each do |tab|
    expect(tab[:groups]).not_to be_empty
    tab[:groups].each { |group| expect(group[:commands]).not_to be_empty }
  end
end

Then("every ribbon command names an action") do
  RbBioLab::Gui::Ribbon.commands.each do |command|
    expect(command[:action]).to match(/\Aapp\.[a-z0-9-]+\z/)
  end
end

Then("the command {string} is present but disabled") do |label|
  command = RbBioLab::Gui::Ribbon.commands.find { |c| c[:label] == label }
  expect(command).not_to be_nil
  expect(command[:enabled]).to be(false)
end

Then("the command {string} is enabled") do |label|
  command = RbBioLab::Gui::Ribbon.commands.find { |c| c[:label] == label }
  expect(command[:enabled]).not_to be(false)
end
