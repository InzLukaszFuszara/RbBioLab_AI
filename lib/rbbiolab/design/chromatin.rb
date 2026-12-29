# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "../errors"
require_relative "../evidence"
require_relative "../epigenome/cell_type"
require_relative "../epigenome/accessibility"
require_relative "../epigenome/marks"
require_relative "../epigenome/methylation"
require_relative "guide"

module RbBioLab
  module Design
    # What the chromatin at a candidate's own position says about it, in one
    # cell type.
    #
    # A sequence score answers one question: how well does this spacer work
    # when the protein can reach the DNA. Whether it can reach the DNA is a
    # different question with a different answer in every cell type, and the two
    # disagree often enough that folding them into one number hides the
    # disagreement. So the chromatin term is computed here, reported as its own
    # column beside the sequence score, and the user decides which of the two to
    # believe.
    #
    # What this module will not do: it will not predict an efficiency in
    # percent for a cell type nobody measured, and it will not drop a candidate
    # for chromatin alone. A flagged candidate stays in the table with its
    # reason, the way a candidate the patient's own variants invalidate does.
    #
    #   reading = RbBioLab::Design::Chromatin.assess(
    #     guide, cell_type: :hspc, chromosome: "chr11", offset: 5_225_000,
    #     accessibility: atac_track
    #   )
    #   reading.term          # => 0.9
    #   reading.advice        # => []
    #
    module Chromatin
      # Length of nucleosomal DNA, in bases (Luger et al. 1997, Nature 389:251).
      NUCLEOSOME = 147

      # How the term is built. Each component contributes a factor between its
      # floor and 1.0, and the term is their product. The weights are the
      # project's own, declared here rather than buried in the code, and the
      # answer always says they are a heuristic: no public dataset supports a
      # calibrated per-cell-type efficiency.
      COMPONENTS = {
        accessibility: { floor: 0.2, says: "a closed target is the commonest reason a " \
                                           "well-scoring spacer does nothing" },
        nucleosome: { floor: 0.4, says: "a target inside a positioned nucleosome is " \
                                        "protected; the linker beside it is not" },
        marks: { floor: 0.3, says: "repressive marks predict low efficiency even where " \
                                   "a peak was called" },
        methylation: { floor: 0.9, says: "CpG methylation changes the term only for a " \
                                         "nuclease whose own recognition is " \
                                         "methylation-sensitive; for every other one it is " \
                                         "reported and the term is left alone" }
      }.freeze

      # Nucleases whose recognition is reported as methylation-sensitive, with
      # what was shown and where. SpCas9 is the deliberate negative case: its
      # insensitivity is the reason a methylation flag must not read as a
      # warning for every design.
      METHYLATION_SENSITIVE = {
        AceCas9: {
          effect: "methylation of the first PAM cytosine blocks cleavage; the second " \
                  "cytosine has no effect",
          citation: "Das et al. 2020, Nat Commun 11:6346", evidence: :published_once,
          note: "the sensitivity shown is to 5mCpC in the PAM, which is not the CpG " \
                "methylation that dominates in mammalian cells"
        }
      }.freeze

      # What is said about SpCas9 and methylation, every time methylation is
      # reported, so the flag is not read as a warning about the nuclease.
      SPCAS9_NOTE =
        "SpCas9 cleavage is not blocked by CpG methylation of the protospacer: the " \
        "chromatin around it is what impedes access, not the methyl group itself. " \
        "Methylation here matters for cloning — a methylation-sensitive restriction " \
        "enzyme will not cut what the map says it will — and for the few nucleases " \
        "whose PAM recognition is methylation-sensitive."

      # The alternatives offered for a target in repressive chromatin, in the
      # order they cost the user least. None of them is a promise.
      ALTERNATIVES = [
        "move the target window: a different protospacer a few hundred bases away may " \
        "sit in the accessible flank of the same element",
        "pre-activate the locus: a dCas9 activator or a chromatin-opening effector " \
        "before the nuclease, which is v2.3.0's modality and its own experiment",
        "change modality: where the aim is to turn the locus down rather than cut it, " \
        "repression does not need the DNA to be open in the same way",
        "measure first: an ATAC-seq or a CUT&RUN in the actual target cells, since the " \
        "track being read here may come from the nearest available biosample"
      ].freeze

      # What the chromatin says about one candidate.
      Reading = Struct.new(:guide, :cell_type, :term, :accessible, :covered_fraction,
                           :dyad_distance, :state, :methylated_sites, :claims, :advice,
                           :flags, keyword_init: true) do
        # True when something about the chromatin argues against this candidate.
        def flagged? = !flags.empty?

        # The column a candidate table shows, as a short string: the term and
        # the headline reason, never a predicted efficiency.
        def column = format("%.2f %s", term, flags.first || state_word)

        # One word for the state, for the table's narrow column.
        def state_word
          return "open" if accessible
          return "no data" if covered_fraction.nil?

          "closed"
        end

        # The lines a report or a window prints.
        def lines
          ["cell type:  #{cell_type.label}",
           "chromatin:  #{format("%.2f", term)} (a heuristic, not a predicted efficiency)",
           "state:      #{state}"] +
            (dyad_distance ? ["nucleosome: cut site #{dyad_distance} bp from the dyad"] : []) +
            methylation_line +
            flags.map { |flag| "flag:       #{flag}" } +
            advice.map { |line| "try:        #{line}" }
        end

        # The methylation line, when there is one to show.
        def methylation_line
          return [] unless methylated_sites.positive?

          ["methylation: #{methylated_sites} methylated CpG(s) in the protospacer or PAM"]
        end

        # The reading as data, for +--json+ and the project record.
        def to_h
          { cell_type: cell_type.name, term: term, accessible: accessible,
            covered_fraction: covered_fraction, dyad_distance: dyad_distance,
            state: state, methylated_sites: methylated_sites, flags: flags,
            advice: advice, claims: claims.map(&:to_h) }.compact
        end
      end

      module_function

      # :call-seq:
      #   Chromatin.assess(guide, cell_type:, chromosome:, offset: 0,
      #                    accessibility: nil, nucleosome: nil, marks: [],
      #                    methylation: nil) -> reading
      #
      # What the chromatin at +guide+'s own position says, in +cell_type+.
      #
      # +offset+ is the 0-based genome coordinate of the first base of the
      # sequence the guide was found in, so a candidate's position in a FASTA
      # record becomes a position on a chromosome. The cell type is required and
      # a track measured in another biosample is refused, exactly as everywhere
      # else in the epigenome layer: an answer from the wrong cells looks the
      # same as the right one.
      def assess(guide, cell_type:, chromosome:, offset: 0, accessibility: nil,
                 nucleosome: nil, marks: [], methylation: nil)
        cell = Epigenome::CellType.require!(cell_type)
        region = genome_range(guide, offset)
        parts = { accessibility: access_part(accessibility, chromosome, region, cell),
                  nucleosome: nucleosome_part(nucleosome, guide, chromosome, offset, cell),
                  marks: marks_part(marks, chromosome, region, cell),
                  methylation: methylation_part(methylation, guide, chromosome, offset, cell) }
        build(guide, cell, parts)
      end

      # The protospacer and its PAM as a 0-based half-open genome range.
      def genome_range(guide, offset)
        range = guide.protospacer_range
        pam = guide.pam_range
        low = [range.first, pam.first].min + offset
        high = [range.last + 1, pam.last + 1].max + offset
        low...high
      end

      # Builds the reading from the components, each of which answers with a
      # factor, the claims it made, the flags it raised and a word for the
      # state.
      def build(guide, cell, parts)
        term = parts.values.map { |part| part[:factor] }.reduce(1.0, :*)
        flags = parts.values.flat_map { |part| part[:flags] }
        claims = parts.values.flat_map { |part| part[:claims] }
        claims << Evidence.claim(heuristic_note, :inferred, biosample: cell.label)
        Reading.new(guide: guide, cell_type: cell, term: term.round(3),
                    accessible: parts[:accessibility][:accessible],
                    covered_fraction: parts[:accessibility][:covered_fraction],
                    dyad_distance: parts[:nucleosome][:dyad_distance],
                    state: parts[:marks][:state] || parts[:accessibility][:state],
                    methylated_sites: parts[:methylation][:sites],
                    claims: claims, advice: flags.empty? ? [] : ALTERNATIVES.dup,
                    flags: flags)
      end

      # The sentence that says what the term is and is not. It travels with
      # every reading, because a number between 0 and 1 beside a sequence score
      # invites being read as a probability.
      def heuristic_note
        "The chromatin term is a heuristic of this project's own: a product of factors " \
          "for accessibility, nucleosome occupancy, repressive marks and methylation, " \
          "with the weights declared in Design::Chromatin::COMPONENTS. It is not a " \
          "predicted editing efficiency, and no efficiency in percent is given for a cell " \
          "type nobody measured."
      end

      # An empty component, for a measurement the caller did not supply.
      def absent(extra = {})
        { factor: 1.0, flags: [], claims: [], accessible: nil, covered_fraction: nil,
          state: nil, dyad_distance: nil, sites: 0 }.merge(extra)
      end

      # Accessibility at the candidate's own position.
      def access_part(track, chromosome, region, cell)
        return absent(state: "chromatin not measured here") if track.nil?

        finding = Epigenome::Accessibility.at(track, chromosome: chromosome, start: region.first,
                                                     stop: region.last + 1, cell_type: cell)
        factor = finding.open? ? 1.0 : COMPONENTS[:accessibility][:floor]
        flags = finding.open? ? [] : ["closed chromatin in #{cell.label}"]
        absent(factor: factor, flags: flags, claims: finding.claims,
               accessible: finding.open?, covered_fraction: finding.fraction,
               state: finding.open? ? "accessible" : "no accessible peak at the target")
      end

      # Where the cut site falls relative to a positioned nucleosome. The
      # published result is that a target inside a nucleosome is protected and
      # the linker beside it is not, so the distance to the dyad is reported
      # rather than a verdict.
      def nucleosome_part(track, guide, chromosome, offset, cell)
        return absent if track.nil?

        cut = guide.cut_site + offset
        covering = track.at(chromosome, cut)
        claims = [nucleosome_claim(track, covering, cut)]
        return absent(claims: claims) if covering.empty?

        nucleosome = covering.first
        distance = (cut - ((nucleosome.start + nucleosome.stop) / 2)).abs
        absent(factor: COMPONENTS[:nucleosome][:floor], dyad_distance: distance, claims: claims,
               flags: ["the cut site is inside a positioned nucleosome in #{cell.label}"])
      end

      # What the nucleosome data says, with the evidence behind it.
      def nucleosome_claim(track, covering, cut)
        if covering.empty?
          track.claim("the cut site at #{cut + 1} is not inside a called nucleosome, which " \
                      "is where Cas9 reaches the DNA best (Horlbeck et al. 2016, eLife " \
                      "5:e12677; Hinz et al. 2015, Nat Struct Mol Biol 22:321)")
        else
          track.claim("the cut site is inside a called nucleosome. Cas9 cleavage is " \
                      "blocked on nucleosomal DNA in vitro and anti-correlated with " \
                      "occupancy in cells, while an adjacent linker is cut (Horlbeck " \
                      "et al. 2016, eLife 5:e12677)")
        end
      end

      # What the histone marks over the target say.
      def marks_part(tracks, chromosome, region, cell)
        tracks = Array(tracks)
        return absent if tracks.empty?

        reading = Epigenome::Marks.read(tracks, chromosome: chromosome, start: region.first,
                                                stop: region.last + 1, cell_type: cell)
        repressive = (reading.marks.keys.map { |assay| assay.to_s.downcase.to_sym } &
                      Epigenome::Marks.repressive)
        factor = repressive.empty? ? 1.0 : COMPONENTS[:marks][:floor]
        absent(factor: factor, claims: reading.claims, state: reading.state,
               flags: repressive.map { |mark| repressive_flag(mark, cell) })
      end

      # The flag a repressive mark raises, naming what to expect rather than a
      # number.
      def repressive_flag(mark, cell)
        "#{Epigenome::Marks.label_for(mark)} over the target in #{cell.label}: " \
          "#{Epigenome::Marks.find(mark)[:editing]}"
      end

      # CpG methylation inside the protospacer and the PAM.
      def methylation_part(track, guide, chromosome, offset, cell)
        return absent if track.nil?

        region = genome_range(guide, offset)
        sites = track.overlapping(chromosome, region.first, region.last + 1)
        methylated = sites.count { |site| site.value.to_f >= 50 }
        claims = methylation_claims(track, guide, sites, methylated, cell)
        # The term moves only for a nuclease whose recognition methylation
        # actually affects. Penalising every candidate with a methylated CpG
        # would be wrong for SpCas9 — and it would also push the candidate out
        # of a top-N view, hiding the note that explains the penalty.
        penalised = methylated.positive? && sensitive?(guide.nuclease)
        factor = penalised ? COMPONENTS[:methylation][:floor] : 1.0
        flags = if penalised
                  ["#{guide.nuclease.name} recognition is methylation-sensitive " \
                   "and the target is methylated in #{cell.label}"]
                else
                  []
                end
        absent(factor: factor, sites: methylated, claims: claims, flags: flags)
      end

      # What methylation in the protospacer means, for the nuclease and for the
      # cloning that follows.
      def methylation_claims(track, guide, sites, methylated, cell)
        return [track.claim("the assay covered no CpG in the protospacer or its PAM")] if sites.empty?

        claims = [track.claim("#{methylated} of #{sites.length} measured CpG(s) in the " \
                              "protospacer or PAM are methylated above 50% in #{cell.label}")]
        claims << Evidence.claim(SPCAS9_NOTE, :replicated,
                                 source: "Hsu et al. 2013, Nat Biotechnol 31:827")
        sensitivity = METHYLATION_SENSITIVE[guide.nuclease.name.to_sym]
        if sensitivity
          claims << Evidence.claim("#{guide.nuclease.name}: #{sensitivity[:effect]}. " \
                                   "#{sensitivity[:note]}",
                                   sensitivity[:evidence], source: sensitivity[:citation])
        end
        claims
      end

      # :call-seq:
      #   Chromatin.sensitive?(nuclease) -> boolean
      #
      # Whether a nuclease's own recognition is reported as methylation-
      # sensitive. Everything else is reported as insensitive, which is the
      # honest answer for SpCas9 and the common case.
      def sensitive?(nuclease)
        name = nuclease.respond_to?(:name) ? nuclease.name : nuclease
        METHYLATION_SENSITIVE.key?(name.to_sym)
      end

      # Every nuclease this version reports as methylation-sensitive.
      def sensitive_nucleases = METHYLATION_SENSITIVE
    end
  end
end
