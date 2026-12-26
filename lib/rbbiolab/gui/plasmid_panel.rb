# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"
require_relative "panels"

module RbBioLab
  module Gui
    # The plasmid editor's panel: a construct's map, the features on it, and
    # the fragments a digest would give.
    #
    # It is built here rather than in MainWindow so that the window stays the
    # frame around the work, as the wizard's panel is. The drawn map comes from
    # Render::PlasmidMap, which produces a PNG rather than a GTK surface, so
    # the panel shows the map's parts as text and the image is saved beside the
    # window for the visual scenarios to read.
    module PlasmidPanel
      module_function

      # :call-seq:
      #   PlasmidPanel.build(window, construct, enzymes) -> Gtk::Box
      #
      # The whole panel: heading, features and, when enzymes are named, the
      # digest they would give.
      def build(window, construct, enzymes)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:plasmid]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading("Plasmid — #{construct.to_s_summary}"))
        panel.append(features_box(window, construct))
        panel.append(digest_box(window, construct, enzymes)) unless enzymes.empty?
        panel
      end

      # The features of the construct, one row each.
      def features_box(window, construct)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:plasmid_features]
        rows = Panels.plasmid_rows(window, construct)
        box.append(window.line("no features annotated")) if rows.empty?
        rows.each { |row| box.append(row) }
        box
      end

      # The fragments the named enzymes would cut the construct into.
      def digest_box(window, construct, enzymes)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:plasmid_digest]
        box.append(window.heading("Digest with #{enzymes.join(" and ")}"))
        Panels.digest_rows(window, construct, enzymes).each { |row| box.append(row) }
        box
      end
    end
  end
end
