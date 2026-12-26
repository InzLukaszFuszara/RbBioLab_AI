# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # In-silico cloning: plasmid maps, restriction enzymes, assembly and primers.
  #
  # The modules here work on the same Sequence the design layer uses, and they
  # keep the plasmid's circularity in mind: a site that straddles the origin is
  # a real site, and a linear fragment has ends that an assembly has to join.
  module Cloning
  end
end
