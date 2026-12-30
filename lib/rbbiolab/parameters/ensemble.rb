# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the structure ensemble takes, added in v3.2.0.
    #
    # Reused rather than declared again: +--spacer+ for the RNA itself, as
    # +mfe+ takes it, and +--sequence+ for a sequence read from a file.
    #
    # The window of an opening energy needs its own flags: +--position+ is the
    # target a reach panel is centred on and +--length+ is a simulation length
    # in nanoseconds, so neither can mean a stretch of RNA held open.
    module Ensemble
      # The window an opening energy is asked about.
      OPENING = [
        { key: :open_from, flag: "--open-from", arg: "N", kind: :integer,
          help: "the first base of the window to hold open, 1-based" },
        { key: :open_length, flag: "--open-length", arg: "N", kind: :integer, default: 8,
          help: "how many bases the window covers, default 8" }
      ].freeze
    end
  end
end
