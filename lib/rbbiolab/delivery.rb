# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Getting an editor into a cell: payload formats, vectors and doses.
  #
  # The modules here answer three questions a design cannot avoid. What is the
  # editor made of — protein, RNA or DNA? What carries it — a lipid
  # nanoparticle, an AAV, a lentivirus, or an electroporator? And how much of
  # it goes in?
  #
  # Every number is a planning figure from the published literature, with the
  # work it comes from named. None of it is a dose for a person: the safety
  # gate refuses that, and a figure here is a starting point for an experiment.
  module Delivery
  end
end
