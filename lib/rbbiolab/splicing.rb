# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Where the spliceosome cuts, and what an edit does to it.
  #
  # Module 28, added in v3.6.0 for the somatic-therapy projects. Two of the
  # published projects this version is checked against turn on splicing rather
  # than on a protein: a deep-intronic change in CEP290 that creates a splice
  # donor and puts a cryptic exon into the transcript, and the Duchenne
  # deletions that are treated by taking one more exon out so that the reading
  # frame comes back. Neither question is about the amino acid the edit sits
  # in, so neither is answered by the consequence windows of v2.7.0.
  #
  # * Splicing::Sites scans a locus for the consensus of a 5' donor and a 3'
  #   acceptor, on both strands.
  # * Splicing::Change puts an allele beside its reference and reports the
  #   sites one gained and the other lost.
  # * Splicing::Skipping is the arithmetic of leaving exons out: what the
  #   reading frame does, and which exons end up next to each other.
  #
  # What this module does not do, by decision rather than by omission:
  #
  # * **A consensus match is a place to look, not a splice site.** This is a
  #   motif scan, not a splice-site predictor; the published predictors are
  #   trained models and are not reimplemented here from memory. Every answer
  #   says how many consensus positions matched, and nothing more.
  # * **No inclusion level, ever.** Whether a created donor is used, and in
  #   what share of transcripts, is a measurement — RNA from the edited cells,
  #   not a number from a sequence.
  # * **Arithmetic is not an outcome.** Skipping one exon restoring the reading
  #   frame says the frame reads through; it says nothing about whether the
  #   protein folds, localises or works, and the window says so.
  module Splicing
  end
end

require_relative "splicing/sites"
require_relative "splicing/change"
require_relative "splicing/skipping"
