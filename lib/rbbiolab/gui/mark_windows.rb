# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows that change the chromatin itself, added in v2.4.0: the
    # catalogue of writers and erasers, a plan for writing or erasing a mark,
    # what targeting a contact-domain boundary means, and where a dead Cas
    # protein is expected to bind.
    #
    # What these windows hold to, beyond what every epigenome window holds to:
    #
    # * **Durability is reported as the interval it was measured over**, never
    #   as permanence, and a mitotically heritable effect is never shown as
    #   anything to do with inheritance between people.
    # * **The genes inside the intervention are listed without being asked
    #   for.** A mark spreads from the binding site and a domain boundary is
    #   shared by everything in the domain, so a neighbour nobody asked about
    #   is the neighbour that gets missed.
    # * **The binding scan is not the nuclease off-target scan.** dCas9
    #   tolerates more mismatches for binding than a nuclease does for cutting,
    #   so no specificity score from the nuclease designer appears here, and
    #   every answer says why.
    # * **The thinnest number in the module is labelled as such.** How many
    #   methylated CpGs hold a gene down is a rule of thumb, reported as
    #   inferred, with the sentence that says so.
    module MarkWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        writers: { keys: [], required: [] },
        mark: { keys: %i[fasta genbank gene writer chromosome sequence_start position
                         genes domains cell_type top],
                required: %i[writer cell_type] },
        boundary: { keys: %i[domains genes chromosome position gene cell_type],
                    required: %i[domains chromosome position cell_type] },
        binding: { keys: %i[spacer nuclease reference genes tolerance promoter_window
                            cell_type top],
                   required: %i[spacer reference cell_type] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id)
        { writers: "Writers and erasers", mark: "Write or erase a mark",
          boundary: "Domain boundary", binding: "dCas9 binding sites" }
          .fetch(id.to_sym, id.to_s.capitalize)
      end

      # Scanning a reference for binding sites, and placing guides around a
      # mark, are work the window shows progress for. Nothing here goes to the
      # network.
      def long?(id, _document) = %i[mark binding].include?(id.to_sym)

      # The form a command's window shows, prefilled from what is open.
      def form(id, document)
        asks = ASKS.fetch(id.to_sym)
        form = Form.new(id.to_sym, asks[:keys], required: asks[:required])
        asks[:keys].each do |key|
          value = document[key]
          form.set(key, value) unless value.nil?
        end
        form
      end

      # Carries out a command with what the form holds. A refusal is an answer
      # the window shows, not an error it hides.
      def run(id, document, values, _token = nil)
        send("run_#{id}", document, values)
      rescue SafetyRefusal => e
        Result.refusal("Refused: #{label(id)}", e.reasons)
      end

      # The sequence to work in: the open document's, or the file the form
      # names.
      def sequence_of(document, values)
        sequence = document.sequence
        sequence ||= IO::Fasta.read(values[:fasta]).first if values[:fasta]
        raise Error, "open a sequence, or give a FASTA file" if sequence.nil?

        sequence
      end

      # +writers+: the catalogue of writers and erasers, with how durable each
      # one was shown to be. No fields, for the same reason the effector
      # catalogue has none.
      def run_writers(_document, _values)
        found = Epigenome::Writers::REGISTRY.each_value.to_a
        rows = found.map do |writer|
          [writer.name.to_s, writer.action.to_s, writer.mark, writer.spread.to_s,
           writer.durability.to_s, writer.measured_for.to_s]
        end
        Result.table("#{rows.length} writer(s) and eraser(s)",
                     %w[NAME ACTION MARK SPREAD LASTS MEASURED-OVER], rows,
                     notes: found.map { |writer| writer.claim.to_s } +
                            [Epigenome::Writers::NOT_PERMANENT,
                             Epigenome::Writers::MITOTIC_NOT_MEIOTIC])
      end

      # +mark+: a plan for writing or erasing a mark. The genes inside the
      # mark's spread are listed in the answer whether or not they were asked
      # about, because a neighbour nobody asked about is the one that is missed.
      def run_mark(document, values)
        plan = Design::MarkEdit.plan(sequence_of(document, values), **mark_options(values))
        rows = plan.guides.map do |placement|
          [placement.guide.spacer.to_s, placement.guide.strand.to_s,
           placement.distance.to_s, format("%.3f", placement.on_target)]
        end
        Result.table("#{plan.writer.name} at #{plan.target} — #{plan.density.cpgs} CpG(s) in " \
                     "reach, read for #{plan.cell_type}",
                     %w[SPACER STRAND DIST ON-TGT], rows,
                     notes: plan.neighbours.map { |near| "also inside: #{near}" } +
                            plan.claims.map(&:to_s) + plan.advice + plan.warnings)
      end

      # What the mark window passes to the planner, gathered here so that the
      # window method stays about what the user sees.
      def mark_options(values)
        { writer: writer_of(values), cell_type: values[:cell_type], gene: values[:gene],
          chromosome: values[:chromosome] || "seq",
          offset: (values[:sequence_start] || 1) - 1,
          position: values[:position] && (values[:position] - 1),
          start_sites: annotated_genes(values), domains: domain_tracks(values),
          top: values[:top] }
      end

      # +boundary+: every gene in the contact domain the target sits in,
      # because a boundary is shared by all of them.
      def run_boundary(_document, values)
        answer = Design::MarkEdit.boundary_plan(
          domain_tracks(values), annotated_genes(values),
          cell_type: values[:cell_type], chromosome: values[:chromosome],
          position: values[:position] - 1, gene: values[:gene]
        )
        rows = answer[:neighbours].map { |near| [near.gene, near.locus, near.distance.to_s] }
        Result.table("#{rows.length} gene(s) in the domain around #{answer[:position]}, " \
                     "read for #{answer[:cell_type]}",
                     %w[GENE LOCUS DISTANCE], rows,
                     notes: answer[:claims].map(&:to_s) + answer[:advice] + answer[:warnings])
      end

      # +binding+: where a dead Cas protein is expected to bind. This is a
      # different model from the nuclease off-target scan, and the window says
      # so on every answer rather than showing a specificity score.
      def run_binding(_document, values)
        guide = binding_guide(values)
        sites = Epigenome::Binding.sites(
          guide, reference_of(values),
          cell_type: values[:cell_type],
          tolerance: values[:tolerance] || Epigenome::Binding::TOLERANCE,
          start_sites: annotated_genes(values),
          window: values[:promoter_window] || 1_000
        )
        rows = sites.first(values[:top] || 20).map do |site|
          [site.locus, site.strand.to_s, site.mismatches.to_s, site.seed_mismatches.to_s,
           site.near_promoter? ? "yes" : "no", site.protospacer]
        end
        Result.table("#{sites.length} candidate binding site(s), " \
                     "#{Epigenome::Binding.seed_matched(sites).length} with the seed matched",
                     %w[LOCUS STRAND MM SEED AT-PROMOTER PROTOSPACER], rows,
                     notes: Epigenome::Binding.claims(sites, cell_type: values[:cell_type])
                                              .map(&:to_s) +
                            Epigenome::Binding.caution(sites, effector: values[:effector]))
      end

      # The writer the window designs for. There is no default: these systems
      # differ in durability, which is the property that matters most here.
      def writer_of(values)
        name = values[:writer]
        raise Error, "give the writer, e.g. CRISPRoff" if name.to_s.empty?

        Epigenome::Writers[name]
      end

      # The reference a binding scan reads.
      def reference_of(values)
        path = values[:reference]
        raise Error, "give a reference sequence" if path.to_s.empty?

        IO::Fasta.read(path).first.to_s
      end

      # The guide a binding scan is about, from the spacer the user typed.
      def binding_guide(values)
        spacer = values[:spacer]
        raise Error, "give the spacer" if spacer.to_s.empty?

        nuclease = Design::Nuclease[values[:nuclease] || :SpCas9]
        Design::GuideFinder.new.candidates(
          Sequence.new("#{spacer}#{nuclease.pam.tr("N", "G")}"), nuclease: nuclease.name
        ).first or raise ValidationError,
                         "the spacer given forms no candidate for #{nuclease.name}"
      end

      # The start sites the form's gene annotation holds.
      def annotated_genes(values)
        return [] if values[:genes].to_s.empty?

        Epigenome::Promoter.read_annotation(values[:genes], cell_type: values[:track_cell_type])
      end

      # The contact domains the form names.
      def domain_tracks(values)
        return [] if values[:domains].to_s.empty?

        [Epigenome::Architecture.read_domains(values[:domains], cell_type: values[:cell_type])]
      end
    end
  end
end
