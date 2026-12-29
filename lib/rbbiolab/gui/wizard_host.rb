# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "wizard"
require_relative "wizard_panel"

module RbBioLab
  module Gui
    # The window's side of the design wizard: opening it on a strategy plan
    # and moving between its steps.
    #
    # Separate from the window for the same reason as the panel openers: the
    # window is the frame around the work, not a method per feature area.
    module WizardHost
      # :call-seq:
      #   show_wizard(plan) -> Gtk::Box
      #
      # Replaces the work area with the design wizard for a
      # Design::Strategy::Plan: the numbered steps, the ranked strategies and
      # the rationale panel that says why the top one is recommended and what
      # is still open. Steps belonging to a later version are shown disabled.
      def show_wizard(plan)
        @wizard_plan = plan
        panel = Gtk::Box.new(:vertical, 8)
        panel.name = MainWindow::WIDGET_IDS[:wizard]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }

        panel.append(heading("Design wizard — #{plan.gene}"))
        panel.append(WizardPanel.steps_row(self))
        @wizard_prompt = line(Wizard.step(:target)[:prompt])
        @wizard_prompt.name = MainWindow::WIDGET_IDS[:wizard_prompt]
        panel.append(@wizard_prompt)
        panel.append(WizardPanel.strategies(self, plan))
        panel.append(WizardPanel.rationale(self, plan))

        @wizard_step = Wizard::STEPS.first[:id]
        @work_area.visible = false
        @root.append(panel)
        @wizard_panel = panel
      end

      # :call-seq:
      #   select_wizard_step(id) -> string
      #
      # Moves the wizard to a step, as clicking its button does, and returns the
      # prompt now showing. Raises UnknownComponentError for an unknown step and
      # for a step this version does not implement.
      def select_wizard_step(id)
        step = Wizard.step(id)
        step[:available] or
          raise UnknownComponentError, "wizard step #{id} is not implemented in this version"

        @wizard_step = step[:id]
        @wizard_prompt.text = remember(step[:prompt])
        step[:prompt]
      end

      # The id of the wizard step showing, or +nil+ when the wizard is closed.
      def current_wizard_step = @wizard_step
    end
  end
end
