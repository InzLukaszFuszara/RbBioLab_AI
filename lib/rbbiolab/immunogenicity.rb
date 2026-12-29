# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Whether the patient's immune system will recognise what is delivered.
  #
  # Every protein in a genome-editing therapy is foreign: SpCas9 comes from a
  # streptococcus, the deaminase of a base editor from a bacterium or a rat, the
  # capsid from a virus most people have already met. Module 20 asks what that
  # means — which peptides could be presented, which of them are already known
  # epitopes, what the edit itself created that is in no reference proteome, and
  # how much of the population has already made antibodies and T cells against
  # the enzyme before the first dose.
  #
  # Two refusals run through all of it. **This application does not predict a
  # clinical immune response from a binding score**: binding is necessary and
  # nowhere near sufficient, and the step from a peptide–MHC affinity to a
  # patient's reaction is not one any model here can take. And **it never says a
  # construct is safe for a patient**. It says what was measured, in whom, and
  # by which assay.
  module Immunogenicity
  end
end
