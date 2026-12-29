# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Gui
    # The window's panel openers: each one hides the work area and puts a
    # panel in its place.
    #
    # They live here rather than in MainWindow so that the window stays the
    # frame around the work and does not grow a method per feature area.
    module PanelHost
      # :call-seq:
      #   show_plasmid(construct, enzymes: []) -> Gtk::Box
      #
      # Shows a construct's map in the work area: a summary line, the features
      # annotated on it, and the fragments the named enzymes would cut it into.
      # The panel itself is built by PlasmidPanel.
      def show_plasmid(construct, enzymes: [])
        panel = PlasmidPanel.build(self, construct, enzymes)
        @work_area.visible = false
        @root.append(panel)
        @plasmid_panel = panel
      end

      # :call-seq:
      #   show_delivery(payload, vector: nil) -> Gtk::Box
      #
      # Shows a delivery plan in the work area: the payload's chemistry, the
      # vector carrying it and the warnings both of them carry. The panel is
      # built by DeliveryPanel.
      def show_delivery(payload, vector: nil)
        panel = DeliveryPanel.build(self, payload, vector)
        @work_area.visible = false
        @root.append(panel)
        @delivery_panel = panel
      end

      # :call-seq:
      #   show_amplicon(report, structural: nil) -> Gtk::Box
      #
      # Shows an amplicon report in the work area: the editing rate with its
      # denominator, the alleles behind it, the indel spectrum and the
      # warnings. The panel is built by AmpliconPanel.
      def show_amplicon(report, structural: nil)
        panel = AmpliconPanel.build(self, report, structural: structural)
        @work_area.visible = false
        @root.append(panel)
        @amplicon_panel = panel
      end

      # :call-seq:
      #   show_notebook(document, gaps: []) -> Gtk::Box
      #
      # Shows the record behind an experiment in the work area: the report's
      # sections, then the gaps the register found. The panel is built by
      # NotebookPanel.
      def show_notebook(document, gaps: [])
        panel = NotebookPanel.build(self, document, gaps: gaps)
        @work_area.visible = false
        @root.append(panel)
        @notebook_panel = panel
      end
    end
  end
end
