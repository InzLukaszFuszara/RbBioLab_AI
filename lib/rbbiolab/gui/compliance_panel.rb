# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The compliance panel: the gate's verdict, and everything that follows
    # from it before the work may start.
    #
    # The order on screen is the order the questions are answered in practice —
    # may this be done at all, under what containment, with whose consent,
    # where does the data sit, who decides, and what is still missing — and the
    # missing items are last and in full, because a packet is read to find them.
    module CompliancePanel
      module_function

      # :call-seq:
      #   CompliancePanel.build(window, packet, verdict:) -> Gtk::Box
      #
      # The whole panel: the verdict, the packet's prepared sections, and the
      # documents nobody has written yet.
      def build(window, packet, verdict:)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:compliance]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading("#{packet.title} — #{packet.committee}"))
        panel.append(verdict_box(window, verdict))
        panel.append(sections_box(window, packet))
        panel.append(missing_box(window, packet))
        panel
      end

      # The gate's verdict, which decides whether anything else matters.
      def verdict_box(window, verdict)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:compliance_verdict]
        box.append(window.line("Gate: #{verdict.status}"))
        verdict.flags.each { |flag| box.append(window.line("FLAGGED: #{flag}")) }
        verdict.notes.each { |note| box.append(window.line(note)) }
        box
      end

      # One block per prepared section.
      def sections_box(window, packet)
        box = Gtk::Box.new(:vertical, 6)
        box.name = MainWindow::WIDGET_IDS[:compliance_sections]
        packet.sections.each do |section|
          box.append(window.heading(section.title))
          section.lines.first(6).each { |line| box.append(window.line(line)) }
        end
        box
      end

      # What is still to be written, which is why a reader opens the panel.
      def missing_box(window, packet)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:compliance_missing]
        box.append(window.heading("Still to be written"))
        box.append(window.line("nothing: every required document was provided")) if packet.complete?
        packet.missing.each { |doc| box.append(window.line("MISSING: #{doc[:name]} — #{doc[:purpose]}")) }
        box
      end
    end
  end
end
