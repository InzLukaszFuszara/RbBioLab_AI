# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Crop disease work: the reference genomes of agricultural plants, and the
  # three design questions that a crop locus asks and a human locus does not.
  #
  # Module 26 adds no new chemistry. It adds the things that were missing when
  # the application was pointed at a published crop project and run end to end:
  #
  # * **A polyploid has several copies of the gene.** Bread wheat carries an A,
  #   a B and a D copy of _MLO_, and a design checked against one of them
  #   answers for one third of the locus. `Crop::Homoeologs` takes one spacer
  #   and every copy the user has open and says, copy by copy, whether it would
  #   be cut there.
  # * **A knockout can be a deletion rather than a frameshift.** Two guides cut,
  #   the fragment between them is lost, and what has to be shown afterwards is
  #   the size and the junction. `Crop::Excision` works out the geometry and
  #   lists the other three things a pair of cuts does.
  # * **Some crop resistance is engineered in a promoter.** The published
  #   broad-spectrum blight resistance in rice broke the TAL-effector binding
  #   elements of three _SWEET_ promoters and left the genes intact.
  #   `Crop::Elements` answers whether a cut lands inside a named element.
  #
  # `Crop::Genomes` holds the reference genomes themselves, with the ploidy, the
  # subgenomes and — for the plantain, whose B genome is in no Ensembl Plants
  # assembly — what cannot be fetched at all.
  #
  # Nothing in this module changes the safety gate, and none of it reaches a
  # human context: these are plant loci, the disease is caused by a pathogen,
  # and the edit is to the plant's own sequence.
  module Crop
  end
end
