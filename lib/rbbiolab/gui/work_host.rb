# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "work"

module RbBioLab
  module Gui
    # Running a long command without freezing the window.
    #
    # The window polls the work rather than waiting on its thread: GTK keeps
    # drawing, the Cancel button keeps answering, and the answer is shown when
    # it arrives. Polling, rather than a callback from the thread, is on
    # purpose — every widget here is touched from the main loop only.
    module WorkHost
      # How often the window looks at a running command, in milliseconds.
      POLL_MS = 100

      # [Work, nil] the command running now.
      attr_reader :work

      # :call-seq:
      #   start_work(label) { |token| ... } -> Work
      #
      # Runs a command off the main loop. The block is handed a token and is
      # expected to look at it, so that Cancel really stops the work rather
      # than only stopping the window from listening.
      def start_work(label, &)
        @work = Work.new(label, &).start
        @status_label&.text = remember("#{label}… (Cancel to stop)")
        @cancel_button&.visible = true
        poll_work
        @work
      end

      # :call-seq:
      #   cancel_work -> Work, nil
      #
      # Asks the running command to stop. Nothing running, nothing to stop.
      def cancel_work
        @work&.cancel
      end

      # :call-seq:
      #   finish_work -> symbol
      #
      # What a finished command left behind, written on the status line: the
      # answer, the cancellation, or the error in the words the domain layer
      # wrote it in.
      def finish_work
        state = @work.state
        text = case state
               when :done then work_answer
               when :cancelled then "#{@work.label} was cancelled."
               when :failed then work_failure
               else return :running
               end
        @cancel_button&.visible = false
        @status_label&.text = remember(text)
        state
      end

      # The Cancel button, beside the status line and hidden until something is
      # running.
      def build_cancel
        @cancel_button = Gtk::Button.new(label: remember("Cancel"))
        @cancel_button.name = MainWindow::WIDGET_IDS[:cancel]
        @cancel_button.signal_connect("clicked") { cancel_work }
        @cancel_button.visible = false
        @cancel_button
      end

      private

      # Looks at the work until it is no longer running.
      def poll_work
        GLib::Timeout.add(POLL_MS) { finish_work == :running }
      end

      # What a finished command answered. A Result says it in its own words; a
      # command that answered something else is reported as having finished.
      def work_answer
        value = @work.value
        if value.is_a?(Result)
          show_result(value)
          value.summary
        else
          "#{@work.label}: finished."
        end
      end

      # An error a command raised. RbBioLab's own errors are written for
      # people, so they are shown as they are; anything else is a defect and
      # says which command it came from.
      def work_failure
        error = begin
          @work.value
        rescue StandardError => e
          e
        end
        return "#{@work.label}: #{error.message}" if error.is_a?(RbBioLab::Error)

        "#{@work.label} failed: #{error.class} — #{error.message}"
      end
    end
  end
end
