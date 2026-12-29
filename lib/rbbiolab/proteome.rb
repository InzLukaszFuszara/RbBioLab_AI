# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The proteome as reference data: what a protein is made of, how much of it
  # there is, what it binds, and what has been measured on it.
  #
  # Module 17 extends module 1 rather than starting a layer of its own: the
  # same cache, the same source registry and the same licence discipline. Three
  # rules carry over unchanged and matter more here, because proteomics
  # resources are more varied in their terms than genome resources:
  #
  # * **No database is redistributed with the application.** Every reader here
  #   reads a file the user fetched themselves under the source's own licence.
  # * **The terms are stated before a fetch, not after.** +Proteome::Catalogue+
  #   answers which source provides a kind of data and what its licence is, and
  #   says plainly when a source's terms forbid redistribution.
  # * **Every claim carries its evidence level**, as in the epigenome modules: a
  #   curated domain annotation, an abundance measured by mass spectrometry and
  #   an interaction inferred from co-expression are not the same kind of fact.
  module Proteome
  end
end
