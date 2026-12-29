# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # One causal chain through the whole application, and what it is for.
  #
  #   effector binding or DNA edit → chromatin state → methylation →
  #   transcript → protein → phenotype
  #
  # The chain is not drawn to look complete. It is drawn so that the places
  # where the measurements disagree become visible, because a disagreement
  # between two levels is a finding and not a mistake: high editing with no
  # change in protein says something definite about decay, translation or
  # half-life, and nobody notices it while each level is read on its own.
  #
  # Nothing here infers a level that was not measured. A missing level is
  # named as missing, and a chain with a gap in it is reported as a chain with
  # a gap in it.
  module Integration
  end
end
