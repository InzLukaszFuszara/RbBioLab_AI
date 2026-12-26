# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Reading what actually happened at the bench back into the project.
  #
  # The design layer says what an edit should do; this layer says what the
  # sequencer, the capillary and the flow cytometer saw. Every result here is a
  # measurement with its denominator attached, because an editing percentage
  # without the number of reads behind it cannot be judged.
  module Assay
  end
end
