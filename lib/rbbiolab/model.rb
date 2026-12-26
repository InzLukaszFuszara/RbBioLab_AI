# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Structures, energetics and kinetics: the layer that reasons about the
  # physical objects a design describes.
  #
  # Nothing here simulates anything RbBioLab AI cannot simulate honestly. A
  # structure is read and measured, not folded; a hand-off writes the input
  # files a molecular-dynamics engine needs and says which engine must run
  # them; and kinetics are fitted to published animal data, never extrapolated
  # to a person.
  module Model
  end
end
