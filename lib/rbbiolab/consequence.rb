# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # What an edit leaves behind, which is the question an efficiency number does
  # not answer.
  #
  # Up to v2.6.0 the application could say how often a cut would be made and
  # what the repair spectrum would look like. Module 19 asks the next question
  # of every one of those alleles: what protein does it make, does the
  # transcript survive nonsense-mediated decay, does a truncated product still
  # bind its partners — and therefore poison them — and what regulatory element
  # was in the way.
  #
  # The honest shape of these answers is a classification with its reasoning,
  # never a probability. Whether a given truncated protein acts as a
  # dominant-negative is a laboratory result, and this module says which
  # features put it in play rather than scoring the risk.
  module Consequence
  end
end
