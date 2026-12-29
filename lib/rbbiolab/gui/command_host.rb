# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "commands"

module RbBioLab
  module Gui
    # The window's side of a ribbon press: which button belongs to which
    # command, what carrying it out answered, and the status line that answer
    # is written on.
    #
    # It lives beside the window rather than inside it because a window is the
    # frame around the work, and because a press has to be testable: a visual
    # scenario presses a real button here and reads the real answer, which is
    # how a button connected to nothing is caught.
    module CommandHost
      # What the status line says before anything has been pressed.
      READY = "Ready."

      # :call-seq:
      #   activate_command(command) -> Commands::Response
      #
      # Carries out a ribbon command and writes what it answered on the status
      # line. +command+ is an entry of Ribbon::TABS.
      def activate_command(command)
        response = Commands.run(self, command)
        @last_response = response
        @status_label&.text = remember(response.text)
        response
      end

      # :call-seq:
      #   click_command(id) -> Commands::Response
      #
      # Presses a ribbon button by its command id, as a user does, by emitting
      # the button's own "clicked" signal — so a button connected to nothing
      # answers nothing here either, and the visual scenario sees it.
      def click_command(id)
        button = command_button(id)
        # signal_emit is the press itself: it runs whatever is connected to
        # the button, and nothing at all when nothing is.
        button.signal_emit("clicked")
        @last_response
      end

      # The ribbon button of a command, by id.
      def command_button(id)
        @command_buttons.fetch(id.to_sym) do
          raise UnknownComponentError, "unknown ribbon command #{id.inspect}"
        end
      end

      # What the status line says now.
      def status = @status_label ? @status_label.text : READY

      # :call-seq:
      #   open_project(project) -> project
      #
      # Puts a project in the window and refreshes the dashboard.
      def open_project(project)
        @document.project = project
        @project = project
        refresh_dashboard
        project
      end

      # The status line: what the last command answered. Every ribbon command
      # writes here, so a press is never silent.
      def build_status
        @status_label = Gtk::Label.new(remember(READY))
        @status_label.name = MainWindow::WIDGET_IDS[:status]
        @status_label.xalign = 0
        @status_label.wrap = true
        %i[margin_start margin_end].each { |margin| @status_label.send("#{margin}=", 12) }
        @status_label.margin_bottom = 4
        @status_label
      end
    end
  end
end
