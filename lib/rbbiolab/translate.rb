# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The path from a working edit to a trial, and the decisions along it.
  #
  # A design that edits cells in a dish is the beginning of a programme, not
  # the end of one. The modules here lay out what comes next: the milestones
  # and what each has to show before the next begins, the animal models and
  # what each can and cannot answer, the safety studies a first dose rests on,
  # and the decision at each gate.
  #
  # Two habits run through all of it. A gate with evidence missing returns
  # "insufficient evidence", never a go — the absence of a result is not a
  # negative one, and it is certainly not a positive one. And where a number
  # would have to be invented, RbBioLab AI asks for a quote instead of
  # printing one: a programme budget comes from the organisations that will do
  # the work, not from a library.
  module Translate
  end
end
