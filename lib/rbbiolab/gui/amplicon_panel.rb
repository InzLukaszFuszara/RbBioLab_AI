# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The amplicon panel: an editing rate, the alleles behind it and what the
    # measurement does not cover.
    #
    # The rate is shown with its denominator in the same line, because a
    # percentage on its own invites a reader to treat forty reads and forty
    # thousand as the same claim.
    module AmpliconPanel
      # How many alleles the table shows before it stops.
      ROWS = 8

      module_function

      # :call-seq:
      #   AmpliconPanel.build(window, report, structural: nil) -> Gtk::Box
      #
      # The whole panel: the rate, the allele table, the indel spectrum, and
      # every warning the report and any structural findings carry.
      def build(window, report, structural: nil)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:amplicon]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading(headline(report)))
        panel.append(allele_box(window, report))
        panel.append(spectrum_box(window, report))
        panel.append(warning_box(window, report, structural))
        panel
      end

      # The rate, with the reads it was measured on.
      def headline(report)
        format("Editing %.2f %% of %d analysed read(s) — HDR %.2f %%, end joining %.2f %%",
               report.efficiency * 100, report.analysed, report.hdr_fraction * 100,
               report.nhej_fraction * 100)
      end

      # One row per allele, most abundant first.
      def allele_box(window, report)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:amplicon_alleles]
        report.ranked(ROWS).each do |allele|
          row = Gtk::Label.new(window.remember(format("%-28s %8d  %6.2f %%", allele.label,
                                                      allele.count, allele.fraction * 100)))
          row.xalign = 0
          row.add_css_class("monospace")
          box.append(row)
        end
        box
      end

      # The indel spectrum, one row per net length change.
      def spectrum_box(window, report)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:amplicon_spectrum]
        box.append(window.heading("Indel spectrum"))
        box.append(window.line("no indels in the window")) if report.spectrum.empty?
        report.spectrum.each do |net, count|
          box.append(window.line(format("%+d  %d read(s)  %s", net, count,
                                        (net % 3).zero? ? "in frame" : "frameshift")))
        end
        box
      end

      # The warnings, which are the part a reader must not skip.
      def warning_box(window, report, structural)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:amplicon_warnings]
        warnings = report.warnings + (structural ? structural.warnings : [])
        box.append(window.line("no warnings")) if warnings.empty?
        warnings.each { |warning| box.append(window.line("WARNING: #{warning}")) }
        box
      end
    end
  end
end
