# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Which experiment settles which question, and which questions no experiment
  # in the list can settle.
  #
  # Module 21 is a catalogue of assays rather than an analysis: what each one
  # needs, what it answers, and — the part that is usually left out — what it
  # cannot answer however well it is done. A short-read run cannot phase an
  # edited allele with its own methylation, because the two facts are on one
  # molecule and short reads do not keep molecules together. A population mean
  # cannot show a mosaic. A targeted mass-spectrometry assay cannot see a
  # protein region whose peptides the protease never produces.
  #
  # Nothing here runs anything. The pipeline writer of v0.9 writes workflows
  # for someone else to run, and that stays true: these modules write down the
  # experiment and what it would and would not establish.
  module Validation
  end
end
