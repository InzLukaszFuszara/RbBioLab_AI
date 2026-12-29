# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../codon_table"
require_relative "../consequence"

module RbBioLab
  module Consequence
    # What an allele translates to: the reading frame it leaves, where the new
    # stop falls, and whether the transcript is degraded before it is ever
    # translated.
    #
    # Nonsense-mediated decay is the part worth getting right. The rule of
    # thumb is that a stop more than 50–55 nucleotides upstream of the last
    # exon–exon junction triggers decay, and it is a rule with real exceptions:
    # a stop in the last exon escapes, a stop very close to the start codon can
    # escape through reinitiation, an intronless transcript has no junction to
    # measure against, and a long last exon shifts the boundary. An allele that
    # escapes decay makes a truncated protein, which is a different problem from
    # making none — and sometimes a worse one.
    #
    #   RbBioLab::Consequence::Protein.assess(cds, edit: …, junctions: […])
    module Protein
      # The distance upstream of the last exon–exon junction within which a
      # premature stop escapes decay.
      BOUNDARY = 55

      # How close to the start codon a stop has to be for reinitiation to be
      # worth considering.
      REINITIATION = 200

      # Said whenever decay is predicted rather than measured.
      DECAY_IS_A_RULE =
        "Nonsense-mediated decay here is the 50–55 nucleotide rule applied to the junctions " \
        "you gave, not a measurement. The rule has exceptions this module names where it can " \
        "see them, and others it cannot: a transcript's own decay depends on its sequence, its " \
        "untranslated regions and the cells it is in. Measure the transcript, by RT-qPCR with " \
        "and without a translation inhibitor, before treating a predicted knockout as one."

      # Said whenever a truncated protein is reported.
      TRUNCATION_IS_NOT_ABSENCE =
        "A transcript that escapes decay makes a protein. A shortened protein is not the same " \
        "as no protein, and where the shortened form still joins a complex or binds DNA it can " \
        "be worse than the variant it was meant to correct."

      # What an allele came to.
      Outcome = Struct.new(:allele, :frame_shift, :protein, :residues, :stop_at, :stop_codon,
                           :decay, :reason, :notes, keyword_init: true) do
        # True when the reading frame is shifted.
        def frameshift? = !frame_shift.zero?

        # True when the transcript is predicted to be degraded.
        def decayed? = decay == :predicted

        # Hash form for reports, +--json+ and the windows.
        def to_h
          { allele: allele, frameshift: frameshift?, residues: residues, stop_at: stop_at,
            stop_codon: stop_codon, decay: decay, reason: reason, notes: notes,
            protein: protein }
        end
      end

      module_function

      # :call-seq:
      #   Protein.assess(cds, label: "allele", junctions: [], intronless: false) -> Outcome
      #
      # Translates a coding sequence and says what happens to it. +junctions+
      # are the positions, in coding-sequence coordinates, of the exon–exon
      # junctions of the transcript; the last one is what decay is measured
      # against. +intronless+ says the transcript has no junction at all, which
      # is a documented escape from decay.
      def assess(cds, label: "allele", junctions: [], intronless: false)
        text = cds.to_s.upcase.gsub(/[^ACGTN]/, "")
        raise ValidationError, "an allele needs a coding sequence" if text.empty?

        codons = CodonTable.codons(text)
        index = codons.index { |codon| CodonTable.stop?(codon) }
        build(label: label, text: text, codons: codons, index: index, junctions: junctions,
              intronless: intronless)
      end

      # :call-seq:
      #   Protein.compare(reference, allele, **options) -> Hash
      #
      # The reference allele beside an edited one, with what the edit cost in
      # residues.
      def compare(reference, allele, **options)
        before = assess(reference, label: "reference", **options)
        after = assess(allele, label: "edited", **options)
        { reference: before.to_h, edited: after.to_h,
          residues_lost: (before.residues - after.residues),
          shared: shared_prefix(before.protein, after.protein),
          notes: [DECAY_IS_A_RULE] + (after.decayed? ? [] : [TRUNCATION_IS_NOT_ABSENCE]) }
      end

      # How many residues the two proteins share from the N terminus, which is
      # what a truncation question turns on.
      def shared_prefix(first, second)
        limit = [first.to_s.length, second.to_s.length].min
        (0...limit).find { |i| first[i] != second[i] } || limit
      end

      # The outcome itself.
      def build(label:, text:, codons:, index:, junctions:, intronless:)
        residues = index || codons.length
        protein = CodonTable.translate(text)[0, residues].to_s
        stop_at = index ? (index * 3) + 1 : nil
        decay, reason = decay_for(stop_at, text.length, junctions, intronless)
        Outcome.new(allele: label, frame_shift: text.length % 3, protein: protein,
                    residues: residues, stop_at: stop_at,
                    stop_codon: index ? codons[index] : nil, decay: decay, reason: reason,
                    notes: notes_for(decay, stop_at, text, junctions))
      end

      # Whether the transcript is degraded, and why.
      def decay_for(stop_at, _length, junctions, intronless)
        return [:none, "no stop codon in frame: the transcript runs into the 3' end"] if
          stop_at.nil?
        if intronless
          return [:escaped, "the transcript has no exon–exon junction, so there is nothing for " \
                            "the decay machinery to measure the stop against"]
        end
        if Array(junctions).empty?
          return [:unknown, "no exon–exon junctions were given, so the rule cannot be applied; " \
                            "supply them to get an answer"]
        end

        last = Array(junctions).max
        if stop_at >= last
          return [:escaped, "the stop at #{stop_at} is downstream of the last junction at " \
                            "#{last}: a stop in the last exon escapes decay"]
        end
        if (last - stop_at) <= BOUNDARY
          return [:escaped, "the stop at #{stop_at} is within #{BOUNDARY} nucleotides of the " \
                            "last junction at #{last}, inside the window where decay is not " \
                            "triggered"]
        end
        if stop_at <= REINITIATION
          return [:escaped, "the stop at #{stop_at} is within #{REINITIATION} nucleotides of the " \
                            "start codon, where reinitiation downstream can rescue translation"]
        end

        [:predicted, "the stop at #{stop_at} is #{last - stop_at} nucleotides upstream of the " \
                     "last junction at #{last}, beyond the #{BOUNDARY} nucleotide boundary"]
      end

      # What the designer has to be told about this allele.
      def notes_for(decay, stop_at, text, junctions)
        notes = [DECAY_IS_A_RULE]
        notes << TRUNCATION_IS_NOT_ABSENCE unless decay == :predicted
        if (text.length % 3) != 0
          notes << "The allele is not whole codons, so the reading frame downstream of the " \
                   "edit is shifted: every residue after the edit is a different one."
        end
        if decay == :predicted && Array(junctions).length == 1
          notes << "Only one junction was given. A transcript with several junctions may place " \
                   "the stop differently relative to the last one, which changes the answer."
        end
        if stop_at.nil?
          notes << "No stop codon was found in frame, which usually means the allele given is " \
                   "not the whole coding sequence."
        end
        notes
      end

      private_class_method :build, :decay_for, :notes_for
    end
  end
end
