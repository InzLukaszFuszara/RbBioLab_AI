# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The analysis side of the multi-omic work: which program processes which
  # data, under which licence, and the search database that the proteomics
  # route cannot do without.
  #
  # Module 22 writes workflows and runs nothing, which has been true of the
  # pipeline writer since v0.9 and stays true here. What it adds is the
  # epigenetics and proteomics tool chains, the licence position of each
  # program, and `Analysis::VariantFasta` — the search database containing the
  # patient's own alleles and every predicted edit product.
  #
  # The variant FASTA is the point of this version. A proteomics search
  # compares spectra against a database of sequences, and a peptide that is not
  # in the database cannot be identified however good the spectrum is. The
  # peptides from the edited region are exactly the ones a standard database
  # does not contain, so they come back as nothing found — not as absent, but
  # as never looked for. Standard pipelines do not build such a database, and
  # the alleles needed to build one are already predicted by v2.7.0.
  module Analysis
  end
end
