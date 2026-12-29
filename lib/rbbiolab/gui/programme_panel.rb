# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"

module RbBioLab
  module Gui
    # The programme panel: where the work stands on the way to a trial.
    #
    # It reads downwards in the order a programme is actually reviewed. The
    # gates come first, because a gate that cannot be judged is the thing a
    # reader needs to see before anything else on the page. Then the models and
    # the questions this set of them leaves unanswered. Then the dossier, whose
    # value here is the outstanding list rather than the parts that are filled.
    module ProgrammePanel
      module_function

      # :call-seq:
      #   ProgrammePanel.build(window, dossier, verdicts: [], gaps: [], span: nil) -> Gtk::Box
      #
      # The whole panel: the gates, the models, the span and the dossier.
      def build(window, dossier, verdicts: [], gaps: [], span: nil)
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:programme]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(window.heading("Translational path — #{dossier.project}"))
        panel.append(gates_box(window, verdicts))
        panel.append(models_box(window, gaps))
        panel.append(span_box(window, span)) if span
        panel.append(outstanding_box(window, dossier))
        panel
      end

      # The gates, with the ones that cannot be judged said plainly.
      def gates_box(window, verdicts)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:programme_gates]
        box.append(window.heading("Gates"))
        box.append(window.line("No gate has been judged yet.")) if verdicts.empty?
        verdicts.each do |verdict|
          box.append(window.line("#{verdict.milestone}: #{verdict.outcome} — #{verdict.meaning}"))
          verdict.missing.each { |item| box.append(window.line("  missing: #{item.what}")) }
        end
        box
      end

      # The models, and the questions none of them answers.
      def models_box(window, gaps)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:programme_models]
        box.append(window.heading("Animal models"))
        box.append(window.line("Every listed question has a model in this set.")) if gaps.empty?
        gaps.each { |gap| box.append(window.line("GAP: #{gap} — no model in this set answers it")) }
        box
      end

      # The planning range, which is a range and says so.
      def span_box(window, span)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:programme_span]
        box.append(window.heading("Planning range"))
        box.append(window.line("#{span.months.first} to #{span.months.last} months, " \
                               "milestones that can run in parallel doing so"))
        box.append(window.line(span.note))
        box
      end

      # What the dossier is waiting on, which is why the panel is opened.
      def outstanding_box(window, dossier)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:programme_outstanding]
        box.append(window.heading("Dossier — still to be written"))
        dossier.modules.each do |mod|
          box.append(window.line("#{mod.title}: #{mod.outstanding.length} outstanding"))
        end
        dossier.outstanding.first(8).each { |item| box.append(window.line("OUTSTANDING: #{item}")) }
        box.append(window.line(dossier.statement))
        box
      end
    end
  end
end
