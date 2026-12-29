# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Gui
    # A command that takes long enough to be waited for.
    #
    # A genome-wide off-target scan reads a reference record by record and a
    # report export writes a PDF; run on the main loop either freezes the
    # window, and a frozen window is indistinguishable from a crashed one.
    #
    # Work runs the command on a thread of its own and hands it a token it is
    # expected to look at. Cancelling sets the token, and the command stops at
    # the next record it looks at — which is a real cancellation, not a window
    # that stops listening while the work carries on behind it.
    #
    #   work = RbBioLab::Gui::Work.new("Scanning the genome") do |token|
    #     genome.each_record { |record| break if token.cancelled?; scan(record) }
    #   end
    #   work.start
    #   work.cancel
    #
    class Work
      # What a running command is asked to look at. A command that never looks
      # at its token cannot be cancelled, which is why every long command in
      # this application takes one.
      class Token
        # :call-seq:
        #   Token.new -> token
        #
        # A token that has not been cancelled. It is read from the work's
        # thread and written from the main loop, so it is locked.
        def initialize
          @cancelled = false
          @lock = Mutex.new
        end

        # Asks the work to stop at its next opportunity.
        def cancel! = @lock.synchronize { @cancelled = true }

        # Whether a cancellation has been asked for.
        def cancelled? = @lock.synchronize { @cancelled }

        # Raises inside the work when it has been cancelled, for a command whose
        # loop is easier to leave by an exception than by a break.
        def check! = (raise Cancelled, "cancelled" if cancelled?)
      end

      # Raised inside the work when a cancelled token is checked.
      class Cancelled < StandardError; end

      # [String] what the window says is running.
      attr_reader :label
      # [Token] the token the work was given.
      attr_reader :token

      # :call-seq:
      #   Work.new(label) { |token| ... } -> work
      #
      # A command that has not started yet. +label+ is what the window says is
      # running, and the block is handed the token it is expected to look at.
      def initialize(label, &block)
        @label = label
        @block = block
        @token = Token.new
        @lock = Mutex.new
      end

      # :call-seq:
      #   start -> self
      #
      # Runs the command on a thread of its own. The window stays responsive,
      # and the answer — or the error, or the cancellation — is kept until it
      # is asked for.
      def start
        @thread = Thread.new do
          value = @block.call(@token)
          finish(:done, value)
        rescue Cancelled
          finish(:cancelled, nil)
        rescue StandardError => e
          finish(:failed, e)
        end
        self
      end

      # Asks the work to stop, and says so. The work decides when it notices.
      def cancel
        @token.cancel!
        self
      end

      # Whether the work is still running.
      def running? = @thread&.alive? || @state.nil?

      # :call-seq:
      #   wait(seconds = nil) -> symbol
      #
      # Waits for the work and returns its state: +:done+, +:cancelled+ or
      # +:failed+. Returns +:running+ when it has not finished in time.
      def wait(seconds = nil)
        @thread&.join(seconds)
        state
      end

      # The state the work is in now.
      def state = @lock.synchronize { @state } || :running

      # What the work produced, once it is done. Raises what the work raised
      # when it failed, because an error swallowed by a thread is an error
      # nobody sees.
      def value
        raise @value if state == :failed

        @value
      end

      private

      # Records how the work ended.
      def finish(state, value)
        @lock.synchronize do
          @state = state
          @value = value
        end
      end
    end
  end
end
