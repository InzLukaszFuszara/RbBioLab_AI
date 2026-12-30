# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # Farm-animal disease work: the reference genomes of livestock species, and
  # the questions an animal locus asks that a cell-culture locus does not.
  #
  # Module 27 adds no new chemistry either. It adds what was missing when the
  # application was pointed at five published farm-animal projects and run end
  # to end through its own windows:
  #
  # * **The reference genome is one animal of one breed.** ARS-UCD2.0 is a
  #   Hereford cow, Sscrofa11.1 a Duroc sow, the ovine reference a Rambouillet
  #   ewe. At a locus that segregates, the reference may already carry the
  #   allele you meant to install — the ovine reference carries R171, the
  #   scrapie-resistant residue, while the RefSeq transcript the literature
  #   numbers from carries Q171. `Livestock::Breeds` records whose genome each
  #   assembly is, and `Livestock::Haplotype` asks what the animal in front of
  #   you carries instead of assuming the reference.
  # * **A variant inside a protospacer is not the same thing as a variant inside
  #   the PAM.** In a population where several codons segregate at once, the
  #   guide that works on one haplotype misses another.
  #   `Livestock::Haplotype` says which.
  # * **An edited animal is a founder, not a line.** A zygote injection gives a
  #   mosaic; what makes a line is transmission through the germ line and
  #   segregation in the next generation. `Livestock::Founder` lists the route,
  #   what the founder is, and what has to be shown before anything is called a
  #   line.
  # * **An allele has a carrier frequency in a breed, and the breed is the
  #   unit.** `Livestock::Carriers` reports the published surveys one by one and
  #   works out frequencies from the user's own genotype counts, always with the
  #   denominator beside them.
  #
  # Nothing here relaxes the safety gate. The gate refuses germline editing of
  # a human context and that refusal is untouched: these classes accept only the
  # five farm species they list and refuse any other species by name, so there
  # is no path through this module to a human design.
  module Livestock
  end
end
