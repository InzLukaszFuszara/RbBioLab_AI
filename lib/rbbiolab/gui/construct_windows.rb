# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "form"
require_relative "result"

module RbBioLab
  module Gui
    # The windows of the Construct tab: the donor designer, the plasmid map,
    # the digest, the assembly planner, the primer designer, the codon
    # optimiser, the cassette builder, the synthesis assessment and the
    # exports.
    #
    # Built the same way as DesignWindows: a list of parameter keys the
    # command line also takes, and a runner that calls the same domain code
    # the command line calls. Nothing here decides anything a command does not
    # already decide — what is left is the shape of the answer.
    #
    # The parts catalogue is shown as what it is. No part sequence ships with
    # the project, so a cassette says where each part's bases came from and
    # under which licence, and a cassette whose parts the user has not supplied
    # is a layout with a length, not a sequence.
    module ConstructWindows
      # What each command asks for, and whether it can run without it.
      ASKS = {
        donor: { keys: %i[position to insert_sequence delete format cds splice_sites spacer
                          nuclease],
                 required: %i[position] },
        plasmid: { keys: %i[name linear min_codons], required: [] },
        digest: { keys: %i[enzymes name linear], required: %i[enzymes] },
        assemble: { keys: %i[insert route enzymes name linear], required: %i[insert] },
        primers: { keys: %i[position purpose], required: %i[position] },
        optimise: { keys: %i[enzymes keep], required: [] },
        cassette: { keys: %i[marker part promoter terminator linker excisable], required: [] },
        synthesis: { keys: [], required: [] },
        export: { keys: %i[output format name linear], required: %i[output] }
      }.freeze

      module_function

      # Whether this module runs a command.
      def runs?(id) = ASKS.key?(id.to_sym)

      # What the window says is running while a command runs.
      def label(id) = id.to_s.tr("_", " ").capitalize

      # Nothing in the construct studio works on a whole genome, so every one
      # of these runs on the main loop.
      def long?(_id, _document) = false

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

      # :call-seq:
      #   ConstructWindows.run(id, document, values) -> Result
      #
      # Carries out a command with what the form holds and what the window has
      # open. Raises RbBioLab::Error with a sentence the user can act on when
      # something it needs is not open.
      def run(id, document, values, _token = nil) = send("run_#{id}", document, values)

      # The sequence a construct command works on, or how to open one.
      def sequence(document)
        document.sequence ||
          raise(Error, "open a sequence first: Home ▸ Open FASTA, or Open GenBank")
      end

      # The construct a window works on: the one the document already holds,
      # otherwise one built from the open GenBank record, which keeps its
      # features, or from the open sequence, which has only its bases.
      def construct(document, values = {})
        return document.construct if document.construct

        plasmid =
          if document.genbank
            RbBioLab::Cloning::Plasmid.from_genbank(document.genbank)
          else
            RbBioLab::Cloning::Plasmid.new(sequence(document), name: values[:name],
                                                               circular: !values[:linear])
          end
        document.construct = plasmid
      end

      # +donor+: the repair template for an edit, with the arms it needs and
      # the silent changes that stop the nuclease cutting the template.
      def run_donor(document, values)
        target = sequence(document)
        plan = Design::Donor.design(target, guide: donor_guide(target, values),
                                            edit: donor_edit(values),
                                            format: values[:format]&.to_sym,
                                            cds: donor_cds(values),
                                            splice_sites: Array(values[:splice_sites]))
        Result.sequence("#{plan.format.label}, #{plan.strand} strand", plan.sequence.to_s,
                        notes: donor_notes(plan))
      end

      # What the donor window was asked to repair towards.
      def donor_edit(values)
        position = values[:position]
        return Design::Donor.deletion(position: position, span: values[:delete]) if values[:delete]

        bases = values[:insert_sequence]
        return Design::Donor.insertion(position: position, sequence: bases) if bases

        to = values[:to] or raise Error, "give a base to write (--to), an insert or a deletion"
        Design::Donor.substitution(position: position, to: to)
      end

      # The guide the donor repairs after: the one named, the one selected in
      # the window, or the candidate that cuts closest to the edit.
      def donor_guide(target, values)
        nuclease = values[:nuclease] || "SpCas9"
        candidates = Design::GuideFinder.new.candidates(target, nuclease: nuclease)
        raise Error, "no protospacer in this sequence" if candidates.empty?

        if values[:spacer]
          return candidates.find { |one| one.spacer.to_s == values[:spacer].to_s.upcase } ||
                 raise(Error, "that spacer is not a protospacer of this sequence")
        end

        candidates.min_by { |one| (one.cut_site - values[:position].to_i).abs }
      end

      # The coding range, when the window was given one.
      def donor_cds(values)
        return nil if values[:cds].nil? || values[:cds].to_s.empty?

        from, to = values[:cds].to_s.split("-").map { |value| Integer(value) }
        from...to
      end

      # What goes under a donor: its arms, what it costs to order, and every
      # blocking change with the reason it is there.
      def donor_notes(plan)
        ["#{plan.length} bp (arms #{plan.left_arm.length}/#{plan.right_arm.length})",
         "Order as: #{plan.order}",
         *plan.blocking.map do |block|
           "Blocking change #{block.from}>#{block.to} at #{block.position + 1} " \
             "(#{block.target}): #{block.rationale}"
         end,
         *plan.warnings, *plan.notes]
      end

      # +plasmid+: what is on the map. Drawn as a table until the instanced
      # pipeline can draw the ring; the note says which this is.
      def run_plasmid(document, values)
        plasmid = construct(document, values)
        annotated = plasmid.with_features(
          RbBioLab::Cloning::Elements.annotate(plasmid) +
          plasmid.orfs(min_codons: values[:min_codons] || 50)
        )
        document.construct = annotated
        rows = annotated.features.map do |feature|
          [feature.kind, feature.start + 1, feature.stop, feature.strand, feature.name]
        end
        Result.table(annotated.to_s_summary, %w[KIND START STOP STRAND NAME], rows,
                     notes: [map_note(annotated)])
      end

      # Whether the map in front of the user is the ring or the line.
      def map_note(plasmid)
        shape = plasmid.circular? ? "circular" : "linear"
        "Listed as a #{shape} construct, drawn as a line: the ring needs the instanced " \
          "pipeline, which is not here yet."
      end

      # +digest+: the fragments an enzyme set leaves, with the ends it leaves
      # them with — an overhang is what the next step has to match.
      def run_digest(document, values)
        plasmid = construct(document, values)
        names = Array(values[:enzymes])
        raise Error, "name at least one enzyme" if names.empty?

        fragments = plasmid.digest(*names)
        rows = fragments.each_with_index.map do |fragment, index|
          [index + 1, fragment.start + 1, fragment.length,
           end_label(fragment.left), end_label(fragment.right)]
        end
        Result.table("#{names.join(" + ")} on #{plasmid.name || "the construct"}",
                     %w[FRAGMENT START LENGTH LEFT RIGHT], rows,
                     notes: ["#{fragments.length} fragment(s)"])
      end

      # How a fragment's end reads in the table.
      def end_label(entry) = entry.blunt? ? "blunt" : "#{entry.sequence} #{entry.kind}"

      # +assemble+: the reaction junction by junction. A fragment that goes in
      # flipped is rebuilt from its bottom strand, which is the planner's
      # business, not this window's.
      def run_assemble(document, values)
        vector = construct(document, values)
        insert = RbBioLab::Cloning::Plasmid.new(first_record(values[:insert]), name: "insert",
                                                                               circular: false)
        plan = assembly_for(vector, insert, values)
        Result.report("#{plan.route}: #{plan.assembled? ? "#{plan.length} bp" : "no product"}",
                      plan.steps.map { |step| "#{step.order}. #{step.action}: #{step.detail}" },
                      notes: plan.primers.map { |oligo| "Primer #{oligo} (#{oligo.strand})" } +
                             plan.warnings)
      end

      # The assembly the window was asked for.
      def assembly_for(vector, insert, values)
        enzymes = Array(values[:enzymes])
        case (values[:route] || "restriction").to_sym
        when :restriction
          RbBioLab::Cloning::Assembly.restriction(vector, insert, enzymes: enzymes)
        when :golden_gate
          RbBioLab::Cloning::Assembly.golden_gate(vector, [insert],
                                                  enzyme: enzymes.first || "BsaI")
        when :gibson
          RbBioLab::Cloning::Assembly.gibson(vector, insert, linearise: enzymes.first)
        else
          raise Error, "unknown route #{values[:route]}; use restriction, golden_gate or gibson"
        end
      end

      # The first record of a FASTA file, for the insert.
      def first_record(path)
        records = IO::Fasta.read(path)
        raise Error, "#{path} holds no records" if records.empty?

        records.first
      end

      # +primers+: the pair around a position, with the melting temperature
      # each was designed to and what the pair will amplify.
      def run_primers(document, values)
        purpose = (values[:purpose] || "pcr").to_sym
        pair = RbBioLab::Cloning::Primer.pair(sequence(document).to_s,
                                              around: values[:position], purpose: purpose)
        rows = [pair.forward, pair.reverse].map do |oligo|
          [oligo.strand, oligo.to_s, format("%.1f", oligo.tm),
           "#{(oligo.gc_content * 100).round} %", oligo.start + 1]
        end
        Result.table("Product #{pair.product_length} bp", %w[STRAND SEQUENCE TM GC START], rows,
                     notes: pair.warnings + pair.forward.warnings + pair.reverse.warnings)
      end

      # +optimise+: the same protein, written differently. A site no synonym
      # can remove is reported rather than silently left in.
      def run_optimise(document, values)
        result = RbBioLab::Cloning::CodonOptimiser.optimise(
          sequence(document).to_s, avoid: Array(values[:enzymes]),
                                   keep: Array(values[:keep]).map { |value| Integer(value) }
        )
        Result.sequence("#{result.change_count} codon(s) changed", result.sequence.to_s,
                        notes: ["Protein: #{result.protein}",
                                "GC #{(result.gc_content * 100).round(1)} %",
                                *result.warnings])
      end

      # +cassette+: the layout, what it fits in, and where each part's bases
      # came from. No part sequence ships with the project.
      def run_cassette(_document, values)
        plan = cassette_plan(values)
        fits = RbBioLab::Cloning::Cassette::BUDGETS.keys.map do |payload|
          "#{payload}: #{plan.fits?(payload) ? "fits" : "too large"}"
        end
        notes = fits + plan.warnings + plan.attribution
        if plan.assembled?
          return Result.sequence("#{plan.layout} — #{plan.length} bp", plan.sequence.to_s,
                                 notes: notes)
        end

        Result.report("#{plan.layout} — #{plan.length} bp", notes)
      end

      # The cassette the window was asked for.
      def cassette_plan(values)
        marker = values[:marker]
        if marker && !marker.to_s.empty?
          return RbBioLab::Cloning::Cassette.selection(marker: marker.to_sym,
                                                       excisable: values[:excisable])
        end

        part = values[:part]
        raise Error, "name a marker to select with, or a part to express" if part.to_s.empty?

        RbBioLab::Cloning::Cassette.build(promoter: (values[:promoter] || "EFS").to_sym,
                                          cds: part.to_sym,
                                          terminator: (values[:terminator] || "SV40_polyA").to_sym,
                                          linker: values[:linker]&.to_sym,
                                          flank: values[:excisable] ? :loxP : nil)
      end

      # +synthesis+: what will make this sequence hard to have made.
      def run_synthesis(document, _values)
        report = RbBioLab::Cloning::Structure.assess(sequence(document))
        lines = ["GC #{(report.gc_content * 100).round(1)} %",
                 "Longest single-base run: #{report.longest_run}"]
        lines += report.hairpins.first(5).map do |hairpin|
          "Hairpin: #{hairpin.length} bp stem at #{hairpin.start + 1}, " \
            "#{hairpin.loop_length} base loop, #{(hairpin.gc * 100).round} % GC"
        end
        lines += report.repeats.first(5).map do |repeat|
          "Repeat: #{repeat.length} bp at #{repeat.first + 1} and #{repeat.second + 1}"
        end
        Result.report("Synthesis difficulty: #{report.difficulty}", lines,
                      notes: report.warnings)
      end

      # +export+: the construct written out. The file goes where the user said
      # and nowhere else; nothing is sent anywhere.
      def run_export(document, values)
        plasmid = construct(document, values)
        path = values[:output]
        case (values[:format] || "genbank").to_sym
        when :genbank then IO::Genbank.write(path, IO::Genbank.record_for(plasmid))
        when :sbol then IO::Sbol.write(path, plasmid)
        when :order
          item = IO::OrderSheet.item(name: plasmid.name || "construct", sequence: plasmid.to_s)
          IO::OrderSheet.write(path, [item])
        else raise Error, "unknown format #{values[:format]}; use genbank, sbol or order"
        end
        Result.report("Wrote #{path}", ["#{plasmid.length} bp written to this machine. " \
                                        "Nothing was sent anywhere."])
      end
    end
  end
end
