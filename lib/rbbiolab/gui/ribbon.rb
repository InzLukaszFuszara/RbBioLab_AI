# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../gui"
require_relative "../errors"
require_relative "ribbon_icons"
require_relative "ribbon_tabs"

module RbBioLab
  module Gui
    # The ribbon: the application's only top-level menu.
    #
    # RbBioLab AI has no classic menu bar. Commands live in a ribbon of tabs,
    # each tab holding labelled groups of buttons, because the workflow is wide
    # — reference data, target, design, donors, cloning, delivery, validation,
    # notebook — and a ribbon shows the commands of the step the user is on
    # instead of hiding them behind nested menus.
    #
    # The layout is declared here as data, so the same definition drives the
    # GTK4 widgets, the keyboard shortcuts, the wizard and the visual tests,
    # and so a tab can be checked without opening a window.
    #
    #   RbBioLab::Gui::Ribbon::TABS.map { |tab| tab[:id] }
    #   # => [:home, :data, :design, :construct, :delivery, :validation, :notebook, :safety]
    #
    module Ribbon
      # Widget id of the ribbon itself, used by the visual scenarios.
      WIDGET_ID = "rbbiolab-ribbon"

      module_function

      # The icon of a command, one Unicode character. See RibbonIcons.
      def icon(command_id) = RibbonIcons.for(command_id)

      # :call-seq:
      #   Ribbon.button_label(command) -> string
      #
      # What a ribbon button says: its icon, then its label. The label is
      # never dropped in favour of the icon, so a command is readable whatever
      # the icon suggests.
      def button_label(command) = "#{icon(command[:id])} #{command[:label]}"

      # Ids of the tabs, in the order they appear.
      def tab_ids = TABS.map { |tab| tab[:id] }

      # :call-seq:
      #   Ribbon.tab(id) -> hash
      #
      # One tab's definition. Raises UnknownComponentError for an unknown tab.
      def tab(id)
        TABS.find { |candidate| candidate[:id] == id.to_sym } or
          raise UnknownComponentError, "unknown ribbon tab #{id.inspect}"
      end

      # Every command of every tab, flattened.
      def commands
        TABS.flat_map { |tab| tab[:groups].flat_map { |group| group[:commands] } }
      end

      # Commands that are live in this version.
      def enabled_commands = commands.reject { |command| command[:enabled] == false }

      # The widget id of a ribbon button, which the visual tests name.
      def widget_id(command_id) = "rbbiolab-ribbon-#{command_id.to_s.tr("_", "-")}"
    end
  end
end
