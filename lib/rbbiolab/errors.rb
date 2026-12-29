# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Base class of every error raised by RbBioLab AI.
  #
  # The GUI catches +RbBioLab::Error+ and shows its message; any other exception
  # is a bug and is reported as one.
  class Error < StandardError; end

  # Raised when a sequence contains characters outside its alphabet, or when a
  # coordinate range is outside the sequence.
  class SequenceError < Error; end

  # Raised when a file cannot be parsed as the format it claims to be.
  class FormatError < Error; end

  # Raised when an unknown nuclease, editor or scoring model is requested.
  class UnknownComponentError < Error; end

  # Raised when the safety gate refuses a design.
  #
  # A refusal is final: it is produced in the domain layer and cannot be
  # overridden by configuration, by a command-line flag, or by a project file.
  class SafetyRefusal < Error
    # [Array<String>] the reasons the design was refused, in the order they were found.
    attr_reader :reasons

    # :call-seq:
    #   SafetyRefusal.new(reasons) -> error
    #
    # +reasons+ is an array of human-readable refusal reasons.
    def initialize(reasons)
      @reasons = Array(reasons)
      super("design refused by the safety gate: #{@reasons.join("; ")}")
    end
  end

  # Raised when a native kernel is requested explicitly but is not loadable.
  class NativeUnavailableError < Error; end

  # Raised when a value given for a parameter is not what that parameter takes:
  # a word where a number belongs, for instance. The message names the flag, so
  # it reads the same whether the value came from a flag or from a field in a
  # window.
  class ValidationError < Error; end
end
