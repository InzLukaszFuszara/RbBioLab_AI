# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Readers and writers for the sequence formats the workflow uses.
  #
  # v0.1 covers FASTA and a minimal GenBank reader. GFF3, VCF, SBOL, FASTQ and
  # BAM/CRAM arrive with the reference-data and validation layers (ROADMAP.md
  # §v0.2 and §v0.7).
  #
  # The namespace deliberately shadows Ruby's +::IO+ inside +RbBioLab+; refer to
  # the core class as +::IO+ in this code base.
  module IO
  end
end
