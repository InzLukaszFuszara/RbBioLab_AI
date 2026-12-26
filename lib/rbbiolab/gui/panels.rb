# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # Panels the main window shows in place of, or inside, its work area.
    #
    # They are built here, through the window's own +heading+ and +remember+
    # helpers, so that the window stays the frame around the work and each
    # panel can be read on its own. Every caption goes through +remember+,
    # which is what lets a visual scenario check what was displayed without
    # walking the GTK widget tree.
    module Panels
      # How many off-target hits the panel lists before it stops.
      OFFTARGETS_SHOWN = 12

      module_function

      # :call-seq:
      #   Panels.offtarget_rows(window, guide, hits) -> array of Gtk::Label
      #
      # One row per off-target hit: where it is, on which strand, the
      # protospacer with its PAM, how many mismatches and where they fall, and
      # the CFD-style score.
      def offtarget_rows(window, guide, hits)
        hits.first(OFFTARGETS_SHOWN).map do |hit|
          positions = hit.mismatch_positions(guide).join(", ")
          label = Gtk::Label.new(window.remember("#{hit.position}  #{hit.strand}  " \
                                                 "#{hit.protospacer}|#{hit.pam}  " \
                                                 "#{hit.mismatches} mm at #{positions}  " \
                                                 "score #{format("%.3f", hit.score)}"))
          label.xalign = 0
          label.add_css_class("monospace")
          label
        end
      end

      # :call-seq:
      #   Panels.refusal(window, verdict) -> Gtk::Box
      #
      # The germline refusal panel: what the safety gate refused, every reason,
      # and the statement that the refusal cannot be overridden. The caller
      # hides the work area behind it; there is no way back into the design.
      def refusal(window, verdict)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:safety_refusal]
        panel.margin_top = 24
        panel.margin_start = 24
        panel.margin_end = 24

        panel.append(refusal_title(window))
        verdict.refusals.each { |reason| panel.append(refusal_reason(window, reason)) }
        panel.append(Gtk::Label.new(window.remember("This refusal cannot be overridden.")))
        panel
      end

      # The panel's red headline.
      def refusal_title(window)
        title = Gtk::Label.new(window.remember("DESIGN REFUSED — germline editing is not supported"))
        title.add_css_class("error")
        title.add_css_class("title-1")
        title
      end

      # One reason the gate refused the design.
      def refusal_reason(window, reason)
        label = Gtk::Label.new(window.remember("• #{reason}"))
        label.xalign = 0
        label.wrap = true
        label
      end
    end
  end
end
