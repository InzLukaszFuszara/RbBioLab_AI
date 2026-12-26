# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "gtk4"
require_relative "wizard"

module RbBioLab
  module Gui
    # Builds the widgets of the design wizard.
    #
    # The wizard's layout lives here rather than in MainWindow so that the
    # window stays what it is — the frame around the work — and the wizard can
    # grow its own steps as later versions add them. Every section is built
    # through the window's own +heading+ and +line+ helpers, and every caption
    # goes through its +remember+, so the visual harness can check what the
    # wizard displayed without walking the GTK widget tree.
    module WizardPanel
      module_function

      # :call-seq:
      #   WizardPanel.steps_row(window) -> Gtk::Box
      #
      # The row of numbered step buttons. A step a later version implements is
      # shown disabled, never hidden, exactly as a ribbon command is.
      def steps_row(window)
        row = Gtk::Box.new(:horizontal, 6)
        row.name = "rbbiolab-wizard-steps"
        Wizard::STEPS.each do |step|
          button = Gtk::Button.new(label: window.remember("#{step[:number]}. #{step[:label]}"))
          button.name = "rbbiolab-wizard-step-#{step[:id]}"
          button.sensitive = step[:available]
          row.append(button)
        end
        row
      end

      # :call-seq:
      #   WizardPanel.strategies(window, plan) -> Gtk::Box
      #
      # The ranked strategies, best first, each with its score, the chemistries
      # that can carry it out in these cells, the version that designs it and
      # the first caution against it.
      def strategies(window, plan)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:wizard_strategies]
        box.append(window.heading("Strategies"))
        Wizard.strategy_rows(plan).each do |label, score, modalities, available, caution|
          text = format("%-36s %3d  %-54s %-8s %s", label, score, modalities, available, caution)
          box.append(monospace(window, text))
        end
        box
      end

      # :call-seq:
      #   WizardPanel.rationale(window, plan) -> Gtk::Box
      #
      # The rationale panel: why this strategy, and what is still open.
      def rationale(window, plan)
        box = Gtk::Box.new(:vertical, 2)
        box.name = MainWindow::WIDGET_IDS[:wizard_rationale]
        box.append(window.heading("Rationale"))
        Wizard.rationale(plan).each do |sentence|
          label = Gtk::Label.new(window.remember(sentence))
          label.xalign = 0
          label.wrap = true
          box.append(label)
        end
        box
      end

      # A left-aligned monospace row of the strategy table.
      def monospace(window, text)
        label = Gtk::Label.new(window.remember(text))
        label.xalign = 0
        label.add_css_class("monospace")
        label
      end
    end
  end
end
