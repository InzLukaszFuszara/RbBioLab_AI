# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"
require_relative "../../rbbiolab"

module RbBioLab
  # The GTK4 desktop front end.
  #
  # This file is required lazily — the library, the CLI and the unit tests never
  # load it — so that RbBioLab AI runs on a machine with no GTK4 and no display
  # server. The GUI calls the domain layer and the domain layer never calls the
  # GUI (KNOWLEDGE.md §2).
  module Gui
    # Widget identifiers the visual tests refer to by name (VISUAL.md §4).
    WIDGET_IDS = {
      banner: "rbbiolab-research-use-banner",
      dashboard: "rbbiolab-project-dashboard",
      sequence_view: "rbbiolab-sequence-view",
      guide_table: "rbbiolab-guide-table",
      offtarget_view: "rbbiolab-offtarget-view"
    }.freeze

    # The application window: a research-use-only banner, the project dashboard,
    # the sequence view, the candidate table and the off-target view.
    #
    #   RbBioLab::Gui::Application.new.run
    #
    class Application
      # GTK application id.
      APPLICATION_ID = "ai.rbbiolab.Workbench"

      # Default window size, matching the visual-test size in VISUAL.md §6.
      WINDOW_SIZE = [1280, 800].freeze

      # [Gtk::Application] the underlying GTK application.
      attr_reader :app

      # :call-seq:
      #   Application.new(project: nil) -> application
      #
      # Builds the application. +project+ is an optional RbBioLab::Project to
      # open on start.
      def initialize(project: nil)
        @project = project
        @app = Gtk::Application.new(APPLICATION_ID, :non_unique)
        @app.signal_connect("activate") { |app| build_window(app).present }
      end

      # :call-seq:
      #   run(argv = []) -> integer
      #
      # Starts the GTK main loop and returns the application's exit status.
      def run(argv = []) = @app.run(argv)

      private

      # Builds the main window and its panes.
      def build_window(app)
        window = Gtk::ApplicationWindow.new(app)
        window.title = "RbBioLab AI #{RbBioLab::VERSION}"
        window.set_default_size(*WINDOW_SIZE)

        layout = Gtk::Box.new(:vertical, 0)
        layout.append(banner)
        layout.append(panes)
        window.child = layout
        window
      end

      # The research-use-only banner, shown in every window and checked by the
      # +app-startup+ visual scenario.
      def banner
        label = Gtk::Label.new(Safety::RESEARCH_USE_ONLY)
        label.name = WIDGET_IDS[:banner]
        label.wrap = true
        label.margin_top = 8
        label.margin_bottom = 8
        label.add_css_class("warning")
        label
      end

      # The three-pane body: dashboard, sequence view, candidate and off-target tables.
      def panes
        paned = Gtk::Paned.new(:horizontal)
        paned.start_child = dashboard
        paned.end_child = design_pane
        paned.position = 320
        paned.vexpand = true
        paned
      end

      # The project dashboard pane.
      def dashboard
        box = Gtk::Box.new(:vertical, 6)
        box.name = WIDGET_IDS[:dashboard]
        box.margin_start = 12
        box.margin_end = 12
        box.append(Gtk::Label.new("Projects"))
        box.append(Gtk::Label.new(@project ? @project.name : "No project open"))
        if @project
          verdict = @project.safety_verdict
          box.append(Gtk::Label.new("Safety: #{verdict.status} · #{verdict.biosafety[:containment]}"))
          box.append(Gtk::Label.new("Constructs: #{@project.constructs.length}"))
          box.append(Gtk::Label.new("Experiments: #{@project.experiments.length}"))
        end
        box
      end

      # The design pane: the sequence view above the candidate and off-target views.
      def design_pane
        box = Gtk::Box.new(:vertical, 6)
        box.append(sequence_view)
        box.append(guide_table)
        box.append(offtarget_view)
        box
      end

      # The annotated sequence view.
      def sequence_view
        view = Gtk::TextView.new
        view.name = WIDGET_IDS[:sequence_view]
        view.monospace = true
        view.editable = false
        view.buffer.text = "Open a FASTA or GenBank file to see the target sequence."
        scroller = Gtk::ScrolledWindow.new
        scroller.child = view
        scroller.vexpand = true
        scroller
      end

      # The guide-candidate table, sortable and filterable.
      def guide_table
        columns = ["Spacer", "PAM", "Strand", "Start", "On-target score", "Off-target score"]
        store = Gtk::ListStore.new(String, String, String, Integer, Float, Float)
        tree = Gtk::TreeView.new(store)
        tree.name = WIDGET_IDS[:guide_table]
        columns.each_with_index do |title, index|
          renderer = Gtk::CellRendererText.new
          column = Gtk::TreeViewColumn.new(title, renderer, text: index)
          column.sort_column_id = index
          column.resizable = true
          tree.append_column(column)
        end
        scroller = Gtk::ScrolledWindow.new
        scroller.child = tree
        scroller.vexpand = true
        scroller
      end

      # The off-target view, where mismatch positions are highlighted.
      def offtarget_view
        box = Gtk::Box.new(:vertical, 2)
        box.name = WIDGET_IDS[:offtarget_view]
        box.append(Gtk::Label.new("Off-targets"))
        box.append(Gtk::Label.new("Select a candidate to scan its off-targets."))
        box
      end
    end
  end
end
