# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../../codon_table"
require_relative "../nuclease"

module RbBioLab
  module Design
    module Donor
      # Works out how to stop a nuclease cutting an allele it has already
      # repaired. The cut site is blocked in preference at the PAM, which
      # abolishes binding, and otherwise at the PAM-proximal seed, which only
      # slows re-cutting; inside a coding sequence only changes that leave the
      # protein untouched are offered.
      module Blocking
        module_function

        # :call-seq:
        #   blocking_changes(locus, guide, edit, cds) -> array
        #
        # Changes that stop the repaired allele being cut again: first the PAM,
        # then the six PAM-proximal seed bases. Inside a coding sequence only
        # changes that leave the protein untouched are offered; outside one, any
        # change is fair game. An edit that already destroys the PAM or the seed
        # needs no block, and none is returned.
        def changes_for(locus, guide, edit, cds = nil)
          return [] if breaks_site?(guide, edit)

          pam = pam_blocks(locus, guide, cds)
          return pam unless pam.empty?

          seed_blocks(locus, guide, cds)
        end

        # True when +edit+ itself already changes the PAM or the seed.
        def breaks_site?(guide, edit)
          touched = (edit.position...(edit.position + [edit.span, 1].max))
          sites = guide.pam_range.to_a + narrow_seed(guide).to_a
          sites.any? { |position| touched.include?(position) }
        end

        # The six PAM-proximal protospacer bases: narrower than Guide#seed_range,
        # because a change further from the PAM often leaves the enzyme cutting.
        def narrow_seed(guide, width = 6)
          seed = guide.seed_range
          pam_after = guide.pam_range.first >= seed.last
          pam_after ? ((seed.last - width)...seed.last) : (seed.first...(seed.first + width))
        end

        # :call-seq:
        #   pam_blocks(locus, guide, cds) -> array
        #
        # Changes to the PAM that stop the enzyme binding. Every base of the PAM
        # that the grammar constrains is tried; inside +cds+ only changes that
        # leave the protein untouched are offered.
        def pam_blocks(locus, guide, cds)
          grammar = pam_grammar(guide)
          guide.pam_range.filter_map.with_index do |position, index|
            code = grammar[index]
            next if code.nil? || code == "N"

            replacement = escape_base(code, locus, position)
            next if replacement.nil?

            change = change_at(locus, position, replacement, cds)
            next if cds && !change[:silent]

            Block.new(position: position, from: locus.to_s[position], to: replacement,
                      target: :pam, silent: change[:silent], rationale: change[:rationale])
          end
        end

        # :call-seq:
        #   seed_blocks(locus, guide, cds) -> array
        #
        # Changes to the PAM-proximal seed, used when the PAM itself cannot be
        # changed silently. The first silent change found is enough, so only one
        # is returned; a seed change is weaker than a PAM change and is reported
        # as such in the plan's warnings.
        def seed_blocks(locus, guide, cds)
          narrow_seed(guide).each do |position|
            base = locus.to_s[position]
            next if base.nil?

            %w[A C G T].each do |replacement|
              next if replacement == base

              change = change_at(locus, position, replacement, cds)
              next if cds && !change[:silent]

              return [Block.new(position: position, from: base, to: replacement,
                                target: :seed, silent: change[:silent],
                                rationale: change[:rationale])]
            end
          end
          []
        end

        # The PAM grammar in locus orientation, so its codes line up with
        # Guide#pam_range.
        def pam_grammar(guide)
          codes = guide.nuclease.pam.chars
          guide.strand == :plus ? codes : codes.reverse.map { |code| complement_code(code) }
        end

        # A base, in locus orientation, that the PAM code at this position
        # cannot match, or +nil+ when every base matches. +code+ has already been
        # put in locus orientation by pam_grammar.
        def escape_base(code, locus, position)
          allowed = Nuclease::IUPAC.fetch(code, %w[A C G T])
          current = locus.to_s[position]
          (%w[A C G T] - allowed - [current]).first
        end

        # The complement of an IUPAC code, so a minus-strand PAM can be read in
        # locus orientation.
        def complement_code(code)
          bases = Nuclease::IUPAC.fetch(code, %w[A C G T])
                                 .map { |base| Sequence::DNA_COMPLEMENT.fetch(base) }.sort
          Nuclease::IUPAC.find { |_, matches| matches.sort == bases }&.first || "N"
        end

        # :call-seq:
        #   change_at(locus, position, replacement, cds) -> hash
        #
        # Whether changing +position+ to +replacement+ leaves the protein
        # untouched, with the sentence that says why. Outside +cds+ a change is
        # silent by definition, and the rationale says so.
        def change_at(locus, position, replacement, cds)
          return { silent: true, rationale: "outside the coding sequence" } if cds.nil? ||
                                                                               !cds.include?(position)

          text = locus.to_s
          offset = position - cds.first
          codon_start = cds.first + ((offset / 3) * 3)
          codon = text[codon_start, 3].to_s
          edited = codon.dup
          edited[position - codon_start] = replacement
          before = CodonTable.amino_acid(codon)
          after = CodonTable.amino_acid(edited)
          { silent: before == after && !before.nil?,
            rationale: codon_rationale(codon, edited, before, after) }
        end

        # The sentence that explains a codon change.
        def codon_rationale(codon, edited, before, after)
          return "#{codon} is not a whole codon of unambiguous bases" if before.nil? || after.nil?
          return "#{codon} and #{edited} both encode #{before}" if before == after

          "#{codon} encodes #{before} but #{edited} encodes #{after}"
        end
      end
    end
  end
end
