# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows that answer what an edit leaves behind, added in v2.7.0: the
    # transcript, the surviving product, a base editor's bystanders, the
    # regulation around the cut, a cassette's silencing risk, and the repair
    # products ranked by consequence beside the ranking by frequency.
    #
    # What these windows hold to:
    #
    # * **Decay is a rule, not a measurement.** Every answer says so, and an
    #   allele whose stop escapes decay is shown as making a protein rather than
    #   as a successful knockout.
    # * **A good knockout score can be the wrong answer.** Where the surviving
    #   product keeps its binding or oligomerisation domain with the catalytic
    #   domain gone, the window says that a dominant-negative is in play, in the
    #   title rather than in a note at the bottom.
    # * **Both rankings are shown.** The frequency ranking and the consequence
    #   ranking disagree, and the window shows them side by side rather than
    #   picking one.
    # * **An imprinted locus is a hard warning with the parental allele named.**
    #   It is not proportionate to anything and it is not dismissable.
    # * **No probability of silencing.** The cassette window lists what is known
    #   to matter and says that nobody can give that number.
    module ConsequenceWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        transcript: { keys: %i[allele junctions intronless], required: %i[allele] },
        truncation: { keys: %i[residues_kept protein_domains], required: %i[residues_kept] },
        bystanders: { keys: %i[allele edits intended], required: %i[allele edits] },
        regulation: { keys: %i[fasta chromosome start stop], required: %i[fasta] },
        silencing: { keys: %i[site promoter cassette protections], required: %i[site] },
        alleles: { keys: %i[fasta cut_site junctions protein_domains top],
                   required: %i[fasta cut_site] }
      }.freeze

      # Where leaving a field empty would otherwise answer for the user.
      DEFAULTS = { silencing: { site: "aavs1", promoter: "EF1a" } }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { transcript: "Transcript and decay", truncation: "Surviving product",
          bystanders: "Bystander edits", regulation: "Regulation around the edit",
          silencing: "Silencing risk", alleles: "Alleles by consequence" }
          .fetch(id.to_sym, id.to_s.capitalize)
      end

      # Predicting the repair spectrum and translating every allele is the work
      # here that takes long enough to show progress for.
      def long?(id, _document) = id.to_sym == :alleles

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key] || DEFAULTS.dig(id.to_sym, key)
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # +transcript+: what the allele translates to, and whether decay reaches it.
      def run_transcript(_document, values)
        outcome = Consequence::Protein.assess(sequence_of(values[:allele]),
                                              junctions: integers(values[:junctions]),
                                              intronless: values[:intronless] ? true : false)
        Result.report(transcript_title(outcome),
                      ["#{outcome.residues} residues",
                       if outcome.stop_at
                         "stop at base #{outcome.stop_at} " \
                           "(#{outcome.stop_codon})"
                       else
                         "no stop codon in frame"
                       end,
                       outcome.frameshift? ? "the reading frame is shifted" : "the frame is kept",
                       "decay: #{outcome.decay} — #{outcome.reason}"],
                      notes: outcome.notes)
      end

      # The title has to say whether a protein is made, because that is the
      # thing a knockout claim turns on.
      def transcript_title(outcome)
        return "The transcript is predicted to be degraded: no protein" if outcome.decayed?

        "The transcript escapes decay: a product of #{outcome.residues} residues is made"
      end

      # +truncation+: what survives, and whether what survives interferes.
      def run_truncation(_document, values)
        report = Consequence::Truncation.assess(values[:residues_kept],
                                                domains: domains_of(values[:protein_domains]))
        rows = report.domains.map do |fate|
          [fate.name, fate.role.to_s, "#{fate.from}-#{fate.to}", fate.fate.to_s, fate.meaning]
        end
        Result.table(truncation_title(report), %w[DOMAIN ROLE AT FATE MEANING], rows,
                     notes: report.warnings + report.advice + report.claims.map(&:to_s))
      end

      # The title names the dominant-negative where there is one.
      def truncation_title(report)
        return "A dominant-negative is in play: the product keeps what it needs to interfere" if
          report.dominant_negative?

        "#{report.kept.length} domain(s) survive a product of #{report.residues} residues"
      end

      # +bystanders+: the window read as changes to the protein.
      def run_bystanders(_document, values)
        report = Consequence::Bystander.classify(sequence_of(values[:allele]),
                                                 edits: edits_of(values[:edits]),
                                                 intended: integers(values[:intended]))
        rows = report.changes.map do |change|
          [change.position.to_s, "#{change.from}>#{change.to}", change.kind.to_s, change.label,
           change.intended ? "intended" : "bystander"]
        end
        Result.table(bystander_title(report), %w[AT CHANGE CLASS EFFECT ASKED_FOR], rows,
                     notes: report.notes)
      end

      # The title says when a bystander alone is a reason to reject the design.
      def bystander_title(report)
        rejecting = report.rejecting.reject(&:intended)
        return "#{rejecting.length} bystander(s) are reasons to reject this design" unless
          rejecting.empty?

        "#{report.bystanders.length} bystander(s), none of them a stop or a start loss"
      end

      # +regulation+: what else the edit disturbs.
      def run_regulation(_document, values)
        report = Consequence::Regulatory.assess(sequence_of(values[:fasta]),
                                                chromosome: values[:chromosome] || "seq",
                                                start: values[:start] || 1,
                                                stop: values[:stop] || values[:start] || 1)
        rows = report.findings.map do |finding|
          [finding.kind.to_s, finding.name, "#{finding.from}-#{finding.to}",
           finding.overlap.to_s, finding.meaning]
        end
        Result.table(regulation_title(report), %w[KIND ELEMENT AT OVERLAP MEANING], rows,
                     notes: report.warnings + report.advice)
      end

      # An imprinted locus goes in the title, named, not in a note.
      def regulation_title(report)
        return "#{report.findings.length} element(s) in the edited region" unless report.imprinted?

        "IMPRINTED LOCUS: #{report.imprinted.map do |locus|
          "#{locus[:label]}, #{locus[:methylated]} allele methylated"
        end.join("; ")}"
      end

      # +silencing+: what the placement risks, without a probability.
      def run_silencing(_document, values)
        report = Consequence::Position.assess(
          site: values[:site] || "aavs1", promoter: values[:promoter] || "EF1a",
          cassette: values[:cassette] && sequence_of(values[:cassette]),
          protections: Array(values[:protections])
        )
        Result.report("#{report.site} under #{report.promoter}",
                      [if report.cpg_per_kb
                         "#{report.cpg_per_kb} CpG per kilobase in the " \
                           "cassette"
                       else
                         "no cassette sequence given, so its " \
                           "CpG density was not counted"
                       end] +
                      report.protections.map { |element| "with #{element[:label]}" },
                      notes: report.risks + report.advice + report.claims.map(&:to_s))
      end

      # +alleles+: both rankings, side by side.
      def run_alleles(_document, values)
        sequence = IO::Fasta.read(values[:fasta]).first
        prediction = Design::RepairOutcome.predict(sequence, cut_site: values[:cut_site],
                                                             top: values[:top] || 10)
        ranked = Consequence::Alleles.rank(prediction, cds: sequence.to_s,
                                                       cut_in_cds: values[:cut_site],
                                                       junctions: integers(values[:junctions]),
                                                       domains: domains_of(values[:protein_domains]))
        rows = allele_rows(ranked)
        Result.table("#{rows.length} allele(s), ranked both ways",
                     %w[RANKING ALLELE CLASS RESIDUES DECAY INTERFERES], rows,
                     notes: ranked[:notes])
      end

      # One row per allele per ranking, so that the two orders are both on
      # screen rather than one of them being chosen for the user.
      def allele_rows(ranked)
        %i[by_frequency by_consequence].flat_map do |ranking|
          ranked[ranking].map do |allele|
            [ranking == :by_frequency ? "frequency" : "consequence", allele[:label],
             allele[:classification].to_s, allele[:residues].to_s, allele[:decay].to_s,
             allele[:dominant_negative] ? "yes" : "—"]
          end
        end
      end

      # A sequence from the user's own file.
      def sequence_of(path)
        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end

      # The protein's domain table, as NAME,ROLE,FROM,TO per line.
      def domains_of(path)
        return [] if path.to_s.empty?

        File.readlines(path).filter_map do |line|
          next if line.strip.empty? || line.start_with?("#")

          name, role, from, to = line.strip.split(",").map(&:strip)
          { name: name, role: role, from: from.to_i, to: to.to_i }
        end
      end

      # A list of integers from a form field.
      def integers(value) = Array(value).map(&:to_i)

      # The edits of a form field, as POSITION:BASE.
      def edits_of(value)
        Array(value).map do |entry|
          position, base = entry.to_s.split(":")
          raise ValidationError, "an edit is written POSITION:BASE, e.g. 61:G" if base.to_s.empty?

          { position: position.to_i, to: base }
        end
      end
    end
  end
end
