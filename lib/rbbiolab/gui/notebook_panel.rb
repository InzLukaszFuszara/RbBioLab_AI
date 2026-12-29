# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The notebook panel: the record behind an experiment.
    #
    # The panel shows the chain in the order a reader checks it — what was
    # done, to which construct, under which protocol version, on cells of which
    # passage, against which files — and ends with the gaps. The gaps are last
    # and are not hidden, because a notebook is read to find out what is
    # missing as often as to find out what was done.
    module NotebookPanel
      # How many register gaps the panel lists before it stops.
      GAPS = 8

      module_function

      # :call-seq:
      #   NotebookPanel.build(window, document, gaps: []) -> Gtk::Box
      #
      # The whole panel: the report's sections, then the register's gaps.
      def build(window, document, gaps: [])
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:notebook]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading(document.title))
        panel.append(sections_box(window, document))
        panel.append(gaps_box(window, gaps))
        panel
      end

      # One block per report section, with its lines.
      def sections_box(window, document)
        box = Gtk::Box.new(:vertical, 6)
        box.name = MainWindow::WIDGET_IDS[:notebook_sections]
        RbBioLab::Lab::Report::SECTIONS.each do |key, label|
          box.append(window.heading(label))
          lines = document.section(key)
          box.append(window.line("not on record")) if lines.empty?
          lines.each { |line| box.append(window.line(line)) }
        end
        box
      end

      # The register's gaps, which the reader is meant to act on.
      def gaps_box(window, gaps)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:notebook_gaps]
        box.append(window.heading("Gaps"))
        box.append(window.line("nothing outstanding in the register")) if gaps.empty?
        gaps.first(GAPS).each { |gap| box.append(window.line(gap[:text])) }
        box
      end
    end
  end
end
