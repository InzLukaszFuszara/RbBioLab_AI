# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab/gui/work_area_host"
require "rbbiolab/gui/file_host"
require "rbbiolab/gui/document"

# The panes that show what the document holds.
#
# All of this file is about one bug, fixed in v3.4.0: the sequence pane and the
# candidate table were filled once, when the window was built, and nothing
# refilled them. Opening a FASTA through the Open button counted the bases in
# the dashboard's summary while the pane beside it went on saying "Open a FASTA
# or GenBank file to see the target sequence", and candidates ranked by Find
# guides never reached the table. No test had caught it because the visual
# scenarios handed the window its sequence at construction time.
#
# The whole window needs GTK and a display; what is checked here is the
# refreshing itself, with the two widgets replaced by doubles. That the real
# panes fill is settled by the crop visual scenarios, which open a file through
# the button and photograph the pane.
RSpec.describe RbBioLab::Gui::WorkAreaHost do
  # A text view's buffer, as far as the refresh is concerned.
  buffer = Struct.new(:text)

  # A list store, as far as the refresh is concerned.
  store = Class.new do
    attr_reader :rows

    def initialize = @rows = []
    def clear = @rows = []

    def append
      row = {}
      @rows << row
      row
    end
  end

  # A window stand-in carrying the two panes and nothing else.
  let(:pane) do
    Class.new do
      include RbBioLab::Gui::WorkAreaHost

      attr_accessor :sequence, :guides, :sequence_text, :guide_store

      def initialize(text_view, list_store)
        @sequence = nil
        @guides = []
        @sequence_text = text_view
        @guide_store = list_store
      end
    end
  end

  let(:text_view) { Struct.new(:buffer).new(buffer.new("")) }
  let(:list_store) { store.new }
  let(:window) { pane.new(text_view, list_store) }
  let(:example) { File.expand_path("../../examples/crops/rice_SWEET14_promoter.fa", __dir__) }

  it "says the pane is empty while nothing is open" do
    window.refresh_work_area
    expect(text_view.buffer.text).to start_with("Open a FASTA")
  end

  it "puts the open sequence into the pane, numbered as a user reads it" do
    sequence = RbBioLab::IO::Fasta.read(example).first
    window.sequence = sequence
    window.refresh_work_area
    expect(text_view.buffer.text).to include(sequence.to_s[0, 60])
    expect(text_view.buffer.text.lines.first).to match(/\A\s+1 {2}[ACGTN]{60}\n\z/)
  end

  it "replaces the old listing rather than appending to it" do
    window.sequence = RbBioLab::Sequence.new("ACGT" * 20, id: "first")
    window.refresh_work_area
    window.sequence = RbBioLab::Sequence.new("TTTT" * 20, id: "second")
    window.refresh_work_area
    expect(text_view.buffer.text).not_to include("ACGT")
    expect(text_view.buffer.text).to include("TTTT")
  end

  it "puts the candidates into the table, and empties it when they change" do
    guides = RbBioLab.design_guides(RbBioLab::IO::Fasta.read(example).first, top: 4)
    window.guides = guides
    window.refresh_work_area
    expect(list_store.rows.length).to eq(4)
    window.guides = guides.first(2)
    window.refresh_work_area
    expect(list_store.rows.length).to eq(2)
  end

  it "does nothing at all where the window was built without widgets" do
    headless = pane.new(nil, nil)
    expect { headless.refresh_work_area }.not_to raise_error
  end

  describe "the open button" do
    it "refreshes the panes as well as the dashboard" do
      source = File.read(File.expand_path("../../lib/rbbiolab/gui/file_host.rb", __dir__),
                         encoding: "UTF-8")
      refresh = source[/def refresh_document.*?\n      end/m]
      expect(refresh).to include("refresh_dashboard")
      expect(refresh).to include("refresh_work_area")
    end
  end

  describe "a command that ranks candidates" do
    it "puts what it ranked back on screen" do
      source = File.read(File.expand_path("../../lib/rbbiolab/gui/form_host.rb", __dir__),
                         encoding: "UTF-8")
      run = source[/def run_command.*?\n      end/m]
      expect(run).to include("refresh_work_area")
    end

    it "answers an unexpected error rather than letting it out of the handler" do
      source = File.read(File.expand_path("../../lib/rbbiolab/gui/form_host.rb", __dir__),
                         encoding: "UTF-8")
      run = source[/def run_command.*?\n      end/m]
      expect(run).to include("rescue StandardError")
      expect(run).to include("Nothing was changed.")
    end
  end
end
