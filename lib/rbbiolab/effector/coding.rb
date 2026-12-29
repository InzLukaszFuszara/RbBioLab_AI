# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../effector"
require_relative "../cloning/codon_optimiser"

module RbBioLab
  module Effector
    # The editor's own coding sequence: the codons it will be synthesised with,
    # the splice motifs it should not contain, and the few bases in front of the
    # start codon that decide how much protein is made.
    #
    # The cloning layer already optimises a coding sequence; this module applies
    # it to the editor and adds the two checks an editor needs that a generic
    # part does not. A 4.1 kb synthetic coding sequence carries cryptic splice
    # donors by chance, and a spliced editor transcript makes a truncated
    # protein that is invisible on an activity assay — it simply does not work.
    #
    #   report = RbBioLab::Effector::Coding.review(cds, usage: :human)
    #   report[:splice_sites]
    module Coding
      # The motifs scanned for. These are consensus motifs, not a splice-site
      # predictor: a match is a place to look, not a site.
      MOTIFS = {
        donor: { pattern: /[CA]AG\|?GT[AG]AG/, label: "5' splice donor consensus",
                 note: "an exonic GT that matches the donor consensus can be used as a real " \
                       "donor in a long synthetic exon" },
        acceptor: { pattern: /[CT]{10,}[ACGT]CAG[GA]/, label: "3' splice acceptor consensus",
                    note: "a polypyrimidine tract followed by AG is what the spliceosome " \
                          "recognises as an acceptor" },
        branch: { pattern: /[CT]T[AGCT]A[CT]/, label: "branch point consensus",
                  note: "common by chance; only interesting where an acceptor match sits " \
                        "within about 40 bases downstream" }
      }.freeze

      # The Kozak consensus, written out, and what each position is worth.
      KOZAK = { pattern: /[GA]CC(ATG)G/, label: "Kozak consensus gccRccATGG",
                citation: "Kozak 1987, Nucleic Acids Res 15:8125",
                note: "the purine at -3 and the G at +4 carry most of the effect; the rest of " \
                      "the context matters measurably less" }.freeze

      # Said on every review.
      MOTIF_IS_NOT_A_SITE =
        "A motif match is a place to look, not a splice site. This is a consensus scan over " \
        "the sequence, not a splice-site predictor, and a long coding sequence will match by " \
        "chance. What settles it is the transcript: sequence the mRNA from cells expressing " \
        "the construct, or at least check the protein's size on a blot, before concluding that " \
        "a construct which does not work is a splicing problem."

      # One motif match.
      Match = Struct.new(:kind, :position, :motif, :label, :note, keyword_init: true) do
        # Hash form for reports and the windows.
        def to_h
          { kind: kind, position: position, motif: motif, label: label, note: note }
        end
      end

      module_function

      # :call-seq:
      #   Coding.splice_sites(cds) -> array of Match
      #
      # Every consensus splice motif in a coding sequence, in order.
      def splice_sites(cds)
        text = cds.to_s.upcase.gsub(/[^ACGT]/, "")
        MOTIFS.flat_map do |kind, motif|
          text.enum_for(:scan, motif[:pattern]).map do
            offset = Regexp.last_match.begin(0)
            Match.new(kind: kind, position: offset + 1,
                      motif: Regexp.last_match(0).delete("|"),
                      label: motif[:label], note: motif[:note])
          end
        end.sort_by(&:position)
      end

      # :call-seq:
      #   Coding.kozak(cds, context: nil) -> Hash
      #
      # Whether the bases in front of the start codon match the Kozak
      # consensus. +context+ is the sequence upstream of the coding sequence,
      # where there is one; without it only the +4 position can be read.
      def kozak(cds, context: nil)
        text = cds.to_s.upcase
        upstream = context.to_s.upcase[-6..] || ""
        front = "#{upstream}#{text[0, 4]}"
        { context: front, matches: front.match?(KOZAK[:pattern]),
          upstream_known: !context.nil?,
          purine_at_minus_three: upstream.empty? ? nil : %w[A G].include?(upstream[-3]),
          g_at_plus_four: text[3] == "G",
          claim: Evidence.claim(KOZAK[:label], :replicated, source: KOZAK[:citation]).to_h,
          note: KOZAK[:note] }
      end

      # :call-seq:
      #   Coding.review(cds, usage: :human, avoid: [], context: nil) -> Hash
      #
      # The editor's coding sequence optimised, scanned for splice motifs and
      # checked at its start codon, in one answer.
      def review(cds, usage: :human, avoid: [], context: nil)
        optimised = Cloning::CodonOptimiser.optimise(cds, avoid: avoid, usage: usage)
        found = splice_sites(optimised.sequence)
        start = kozak(optimised.sequence, context: context)
        { bases: optimised.sequence.to_s.length, changes: optimised.change_count,
          protein_unchanged: optimised.protein_unchanged?,
          warnings: optimised.warnings, splice_sites: found.map(&:to_h), kozak: start,
          notes: notes_for(found, start, optimised) }
      end

      # What the designer has to be told.
      def notes_for(found, start, optimised)
        notes = [MOTIF_IS_NOT_A_SITE]
        unless optimised.protein_unchanged?
          notes << "The rewrite changed the protein. That is a bug in this application, not a " \
                   "design choice: do not use the sequence."
        end
        donors = found.count { |match| match.kind == :donor }
        if donors.positive?
          notes << "#{donors} donor-consensus match(es). A donor paired with an acceptor " \
                   "match downstream is the arrangement worth removing by synonymous codon " \
                   "choice before ordering; a donor alone usually is not."
        end
        unless start[:upstream_known]
          notes << "No upstream context was given, so only the G at +4 could be read. The " \
                   "purine at -3 is the other position that carries most of the effect, and " \
                   "it lives in the vector, not in the coding sequence."
        end
        notes << "Codon choice is optimised for the usage table given, which is a statement " \
                 "about the organism, not about your cell line's tRNA pool."
        notes
      end

      private_class_method :notes_for
    end
  end
end
