# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "ribbon"
require_relative "windows"

module RbBioLab
  module Gui
    # Keyboard access to every command.
    #
    # A ribbon is a wall of buttons, and a wall of buttons is the hardest kind
    # of menu to drive from the keyboard: there is no menu bar to walk, and
    # eighty-four accelerators would collide with each other and with GTK's
    # own. So there are two ways in, and between them they reach everything:
    #
    # * the handful of **named accelerators** below, for the commands a user
    #   reaches all day — opening, saving, finding guides, running the gate;
    # * **Ctrl+K**, which focuses the command search. Typing part of a
    #   command's name, its id, or the name of the command line's own command
    #   narrows the list, and Enter presses the button — the same button a
    #   mouse presses, so a command that answers nothing answers nothing here
    #   too.
    #
    # The search is what makes the claim "keyboard access to every command"
    # true, and `Shortcuts.reachable?` is how the spec checks it for each id.
    module Shortcuts
      # The commands that have an accelerator of their own.
      ACCELERATORS = {
        new_project: "<Control>n",
        open_project: "<Control>o",
        save_project: "<Control>s",
        open_fasta: "<Control><Shift>o",
        find_guides: "<Control>g",
        scan_offtargets: "<Control><Shift>g",
        wizard: "<Control>w",
        run_gate: "<Control>e",
        cache_status: "<Control>r",
        preferences: "<Control>comma",
        about: "F1"
      }.freeze

      # The accelerator that focuses the command search.
      SEARCH = "<Control>k"

      module_function

      # The accelerator of a command, or nil where it is reached by search.
      def accelerator(id) = ACCELERATORS[id.to_sym]

      # Every command is reachable from the keyboard: by its own accelerator
      # where it has one, and through the search otherwise.
      def reachable?(id) = Ribbon.commands.any? { |command| command[:id] == id.to_sym }

      # :call-seq:
      #   Shortcuts.matches(text) -> array of command
      #
      # The commands the search offers for what has been typed, best first: a
      # label that starts with the text, then one that contains it, then an id
      # or a command-line name that contains it. An empty search offers every
      # command, so the list is never a dead end.
      def matches(text)
        needle = text.to_s.strip.downcase
        return Ribbon.commands if needle.empty?

        scored = Ribbon.commands.filter_map do |command|
          rank = rank(command, needle)
          [rank, command] if rank
        end
        scored.sort_by { |rank, command| [rank, command[:label].to_s] }.map(&:last)
      end

      # How well a command matches what was typed; nil when it does not.
      def rank(command, needle)
        label = command[:label].to_s.downcase
        return 0 if label.start_with?(needle)
        return 1 if label.include?(needle)
        return 2 if command[:id].to_s.include?(needle)
        return 3 if Windows::COVERS.fetch(command[:id], []).any? { |cli| cli.include?(needle) }

        nil
      end

      # A line of help, for the window's own About and for the manual.
      def help_lines
        ACCELERATORS.map do |id, keys|
          command = Ribbon.commands.find { |entry| entry[:id] == id }
          "#{keys} — #{command ? command[:label] : id}"
        end + ["#{SEARCH} — search every command by name"]
      end
    end
  end
end
