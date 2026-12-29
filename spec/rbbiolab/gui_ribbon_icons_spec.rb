# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/ribbon"

# The ribbon's icons. An icon is decoration until it is wrong, and then it is
# a lie about what a button does, so what is checked here is the part a reader
# would not notice until it bit them: that every button has one, that it is a
# single character, that it is not an emoji whose colour font the desktop may
# not have, and that two buttons share an icon only where they do the same
# thing.
RSpec.describe RbBioLab::Gui::RibbonIcons do
  let(:commands) { RbBioLab::Gui::Ribbon.commands }

  # Nuclease and Digest both cut; the Notebook's audit trail and the Safety
  # tab's are the same trail.
  let(:deliberate_repeats) { { "✂" => %i[choose_nuclease digest], "⚭" => %i[trail audit_trail] } }

  it "gives every command of the ribbon an icon" do
    commands.each do |command|
      expect { described_class.for(command[:id]) }.not_to raise_error,
                                                          "#{command[:id]} has no icon"
    end
  end

  it "names no command the ribbon does not have" do
    expect(described_class::ALL.keys - commands.map { |command| command[:id] }).to be_empty
  end

  it "uses one character for each" do
    described_class::ALL.each do |id, glyph|
      expect(glyph.grapheme_clusters.length).to eq(1), "#{id} is #{glyph.inspect}"
    end
  end

  # An emoji is drawn by a colour font the desktop may not have, and a missing
  # one is a tofu box where the icon should be. Every glyph here is a symbol
  # from the basic multilingual plane, which the ordinary interface font
  # carries.
  it "uses no emoji" do
    described_class::ALL.each do |id, glyph|
      codepoint = glyph.codepoints.first
      expect(codepoint).to be < 0x1F000, "#{id} is #{glyph.inspect}, which needs an emoji font"
      expect(glyph.codepoints).not_to include(0xFE0F), "#{id} carries a variation selector"
    end
  end

  it "repeats an icon only where two commands do the same thing" do
    repeated = described_class::ALL.values.tally.select { |_, times| times > 1 }
    expect(repeated.keys).to match_array(deliberate_repeats.keys)
    deliberate_repeats.each do |glyph, ids|
      expect(described_class::ALL.select { |_, value| value == glyph }.keys).to match_array(ids)
    end
  end

  it "puts the icon before the label and keeps the label" do
    command = commands.find { |entry| entry[:id] == :find_guides }
    expect(RbBioLab::Gui::Ribbon.button_label(command)).to eq("⌕ Find guides")
  end

  it "says which command has no icon rather than drawing nothing" do
    expect { described_class.for(:invented) }
      .to raise_error(RbBioLab::UnknownComponentError, /invented/)
  end
end
