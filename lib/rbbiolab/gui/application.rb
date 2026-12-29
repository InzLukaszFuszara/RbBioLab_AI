# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"
require_relative "../../rbbiolab"
require_relative "main_window"
require_relative "file_dialog"

module RbBioLab
  # This file is required lazily — the library, the CLI and the unit tests
  # never load it — so that RbBioLab AI runs on a machine with no GTK4 and no
  # display server.
  module Gui
    # The GTK4 application: it owns the lifecycle and hands the window's
    # contents to MainWindow.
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
      # [MainWindow, nil] the window contents, once the application is active.
      attr_reader :main_window

      # :call-seq:
      #   Application.new(project: nil, sequence: nil, guides: []) -> application
      #
      # +project+ is an optional RbBioLab::Project to open on start, +sequence+
      # a target to show, and +guides+ the ranked candidates to list.
      def initialize(project: nil, sequence: nil, guides: [])
        @project = project
        @sequence = sequence
        @guides = guides
        @app = Gtk::Application.new(APPLICATION_ID, :non_unique)
        @app.signal_connect("activate") { |app| build_window(app).present }
      end

      # :call-seq:
      #   run(argv = []) -> integer
      #
      # Starts the GTK main loop and returns the application's exit status.
      def run(argv = []) = @app.run(argv)

      private

      # Builds the main window around a MainWindow.
      def build_window(app)
        @main_window = MainWindow.new(project: @project, sequence: @sequence, guides: @guides)
        window = Gtk::ApplicationWindow.new(app)
        window.title = "RbBioLab AI #{RbBioLab::VERSION}"
        window.set_default_size(*WINDOW_SIZE)
        window.child = @main_window.root
        # Without this the window has no chooser, and every Open and Save
        # answers that the choice was cancelled without showing a dialog,
        # which is what shipped up to v2.0.0.
        @main_window.file_chooser = FileDialog.chooser(window)
        window
      end
    end
  end
end
