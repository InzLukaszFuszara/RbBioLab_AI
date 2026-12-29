# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The editor as a construct the application designs, rather than a black box
  # it names.
  #
  # Up to v2.5.0 an editor was a choice from a registry: SpCas9, ABE8e, a dCas9
  # carrying KRAB. Module 18 opens it up — the domains it is made of, the
  # linkers between them, the localisation signals, the split needed to fit an
  # AAV, the switch that turns it off, and the coding sequence that has to be
  # ordered. Each of those is a decision with consequences a guide design cannot
  # see.
  #
  # One rule carries over from the parts catalogue and matters as much here:
  # **no protein sequence of anyone's editor ships with this application.** The
  # catalogue holds the domain's length, its source and its licence, and the
  # sequence comes from the user's own file. Writing a nuclease sequence out
  # from memory would look right and be wrong.
  module Effector
  end
end
