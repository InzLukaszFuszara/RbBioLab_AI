# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The inputs the structure ensemble takes, added in v3.2.0, and the
    # alignment the modified-base reader takes, added in v3.3.0.
    #
    # Reused rather than declared again: +--spacer+ for the RNA itself, as
    # +mfe+ takes it, and +--sequence+ for a sequence read from a file.
    #
    # The window of an opening energy needs its own flags: +--position+ is the
    # target a reach panel is centred on and +--length+ is a simulation length
    # in nanoseconds, so neither can mean a stretch of RNA held open.
    module Ensemble
      # The alignment a modified-base call is read from, added in v3.3.0.
      MODIFICATIONS = [
        { key: :alignment, flag: "--alignment", arg: "PATH", kind: :file,
          help: "a SAM file of aligned reads carrying MM and ML tags" },
        { key: :call_threshold, flag: "--call-threshold", arg: "P", kind: :float, default: 0.8,
          help: "above this probability a base is called modified and below one minus it " \
                "unmodified, default 0.8" }
      ].freeze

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
