# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "design_windows"
require_relative "construct_windows"
require_relative "delivery_windows"
require_relative "validation_windows"
require_relative "model_windows"
require_relative "notebook_windows"
require_relative "safety_windows"

module RbBioLab
  module Gui
    # Which module holds a command's window.
    #
    # The windows are grouped by the tab they sit under, and each group is
    # built the same way: a list of parameter keys and a runner. Whoever opens
    # a window asks here rather than naming a group, so a window can move
    # between groups without the caller knowing.
    module Windows
      # The groups, in the order they are asked.
      GROUPS = [DesignWindows, ConstructWindows, DeliveryWindows, ValidationWindows,
                ModelWindows, NotebookWindows, SafetyWindows].freeze

      module_function

      # :call-seq:
      #   Windows.for(id) -> module
      #
      # The group that runs a command, or nil when no window does yet.
      def for(id) = GROUPS.find { |group| group.runs?(id) }

      # Whether any window runs a command.
      def runs?(id) = !self.for(id).nil?
    end
  end
end
