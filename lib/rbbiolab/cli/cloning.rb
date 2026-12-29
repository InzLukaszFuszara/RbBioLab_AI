# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the donor and cloning layer: +donor+, +plasmid+,
    # +digest+, +optimise+, +primers+, +assemble+ and +export+.
    #
    # They live apart from CLI so that the class stays inside the length the
    # linter allows, and because they share the helpers that load a construct
    # from a file.
    module Cloning
      private

      # +donor+: design a repair template for an edit at a cut site.
      def command_donor(options)
        sequence = sequence_from(options)
        guide = guide_for(options, sequence)
        plan = Design::Donor.design(sequence, guide: guide, edit: donor_edit(options),
                                              format: options[:format]&.to_sym,
                                              cds: cds_range(options),
                                              splice_sites: Array(options[:splice_sites]))
        options[:json] ? @out.puts(JSON.pretty_generate(donor_hash(plan))) : print_donor(plan)
      end

      # The edit a donor command was asked for.
      def donor_edit(options)
        position = options[:position] or raise Error, "give --position"
        return Design::Donor.deletion(position: position, span: options[:delete]) if options[:delete]

        sequence = options[:insert_sequence]
        return Design::Donor.insertion(position: position, sequence: sequence) if sequence

        to = options[:to] or raise Error, "give --to, --insert or --delete"
        Design::Donor.substitution(position: position, to: to)
      end

      # The coding sequence range, when one was given.
      def cds_range(options)
        return nil if options[:cds].nil?

        from, to = options[:cds].split("-").map { |value| Integer(value) }
        from...to
      end

      # A guide for the donor: the one named by +--spacer+, or the best
      # candidate the finder reports near the edit.
      def guide_for(options, sequence)
        return nearest_guide(sequence, options) if options[:spacer].nil?

        candidates(sequence, options)
          .find { |candidate| candidate.spacer.to_s == options[:spacer].upcase } ||
          raise(Error, "--spacer is not a protospacer of this sequence")
      end

      # The candidate that cuts closest to the edit.
      def nearest_guide(sequence, options)
        position = options[:position].to_i
        candidates = candidates(sequence, options)
        raise Error, "no protospacer in this sequence" if candidates.empty?

        candidates.min_by { |candidate| (candidate.cut_site - position).abs }
      end

      # Every protospacer of the chosen nuclease in the sequence.
      def candidates(sequence, options)
        Design::GuideFinder.new.candidates(sequence, nuclease: options[:nuclease])
      end

      # Prints a donor plan as a table of its parts.
      def print_donor(plan)
        @out.puts("FORMAT      #{plan.format.label}")
        @out.puts("STRAND      #{plan.strand}")
        @out.puts("LENGTH      #{plan.length} (arms #{plan.left_arm.length}/#{plan.right_arm.length})")
        @out.puts("ORDER       #{plan.order}")
        @out.puts("SEQUENCE    #{plan.sequence}")
        plan.blocking.each do |block|
          @out.puts("BLOCK       #{block.from}>#{block.to} at #{block.position + 1} " \
                    "(#{block.target}): #{block.rationale}")
        end
        plan.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        plan.notes.each { |note| @out.puts("NOTE        #{note}") }
      end

      # A donor plan as JSON-ready data.
      def donor_hash(plan)
        { format: plan.format.name, strand: plan.strand, sequence: plan.sequence.to_s,
          left_arm: plan.left_arm.to_s, right_arm: plan.right_arm.to_s,
          insert_length: plan.insert_length, order: plan.order,
          blocking: plan.blocking.map(&:to_h), warnings: plan.warnings, notes: plan.notes }
      end

      # +plasmid+: annotate a construct and list what is on its map.
      def command_plasmid(options)
        plasmid = construct_from(options)
        annotated = plasmid.with_features(RbBioLab::Cloning::Elements.annotate(plasmid) +
                                          plasmid.orfs(min_codons: options[:min_codons] || 50))
        return @out.puts(JSON.pretty_generate(plasmid_hash(annotated))) if options[:json]

        @out.puts(annotated.to_s_summary)
        annotated.features.each do |feature|
          @out.puts(format("%-14s %7d %7d %-6s %s", feature.kind, feature.start + 1, feature.stop,
                           feature.strand, feature.name))
        end
      end

      # An annotated construct as JSON-ready data.
      def plasmid_hash(plasmid)
        { name: plasmid.name, length: plasmid.length, circular: plasmid.circular?,
          features: plasmid.features.map do |feature|
            { kind: feature.kind, start: feature.start, stop: feature.stop,
              strand: feature.strand, name: feature.name }
          end }
      end

      # +digest+: cut a construct and report the fragments.
      def command_digest(options)
        plasmid = construct_from(options)
        names = Array(options[:enzymes])
        raise Error, "give --enzymes" if names.empty?

        fragments = plasmid.digest(*names)
        @out.puts("FRAGMENT    START   LENGTH LEFT       RIGHT")
        fragments.each_with_index do |fragment, index|
          @out.puts(format("%-8d %8d %8d %-10s %-10s", index + 1, fragment.start + 1,
                           fragment.length, end_label(fragment.left), end_label(fragment.right)))
        end
      end

      # How a fragment end is shown in the digest table.
      def end_label(entry) = entry.blunt? ? "blunt" : "#{entry.sequence} #{entry.kind}"

      # +optimise+: rewrite a coding sequence without changing the protein.
      def command_optimise(options)
        sequence = sequence_from(options)
        result = RbBioLab::Cloning::CodonOptimiser.optimise(
          sequence.to_s, avoid: Array(options[:enzymes]),
                         keep: Array(options[:keep]).map { |value| Integer(value) }
        )
        @out.puts("PROTEIN     #{result.protein}")
        @out.puts("SEQUENCE    #{result.sequence}")
        @out.puts("CHANGES     #{result.change_count} codon(s)")
        @out.puts("GC          #{(result.gc_content * 100).round(1)} %")
        result.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
      end

      # +primers+: design a primer pair around a position.
      def command_primers(options)
        sequence = sequence_from(options)
        position = options[:position] or raise Error, "give --position"
        purpose = (options[:purpose] || "pcr").to_sym
        pair = RbBioLab::Cloning::Primer.pair(sequence.to_s, around: position, purpose: purpose)
        @out.puts("STRAND   SEQUENCE                           TM     GC START")
        [pair.forward, pair.reverse].each do |oligo|
          @out.puts(format("%-8s %-30s %6.1f %5.0f%% %d", oligo.strand, oligo.to_s, oligo.tm,
                           oligo.gc_content * 100, oligo.start + 1))
        end
        @out.puts("PRODUCT     #{pair.product_length} bp")
        (pair.warnings + pair.forward.warnings + pair.reverse.warnings).each do |warning|
          @out.puts("WARNING     #{warning}")
        end
      end

      # +assemble+: plan a cloning reaction between a vector and an insert.
      def command_assemble(options)
        vector = construct_from(options)
        insert = insert_from(options)
        plan = assembly_for(vector, insert, options)
        @out.puts("ROUTE       #{plan.route}")
        @out.puts(plan.assembled? ? "PRODUCT     #{plan.length} bp" : "PRODUCT     none")
        plan.primers.each { |oligo| @out.puts("PRIMER      #{oligo} (#{oligo.strand})") }
        plan.steps.each { |step| @out.puts("STEP #{step.order}      #{step.action}: #{step.detail}") }
        plan.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
      end

      # The assembly the flags asked for.
      def assembly_for(vector, insert, options)
        case (options[:route] || "restriction").to_sym
        when :restriction
          RbBioLab::Cloning::Assembly.restriction(vector, insert, enzymes: Array(options[:enzymes]))
        when :golden_gate
          RbBioLab::Cloning::Assembly.golden_gate(vector, [insert],
                                                  enzyme: (options[:enzymes] || ["BsaI"]).first)
        when :gibson
          RbBioLab::Cloning::Assembly.gibson(vector, insert,
                                             linearise: Array(options[:enzymes]).first)
        else
          raise Error, "unknown route #{options[:route]}; use restriction, golden_gate or gibson"
        end
      end

      # +export+: write a construct as GenBank, SBOL or an order sheet.
      def command_export(options)
        plasmid = construct_from(options)
        path = options[:output] or raise Error, "give --output"
        case (options[:format] || "genbank").to_sym
        when :genbank then IO::Genbank.write(path, IO::Genbank.record_for(plasmid))
        when :sbol then IO::Sbol.write(path, plasmid)
        when :order then write_order_sheet(path, plasmid)
        else raise Error, "unknown export format #{options[:format]}; use genbank, sbol or order"
        end
        @out.puts("WROTE       #{path}")
      end

      # Writes the construct as a one-row synthesis order sheet.
      def write_order_sheet(path, plasmid)
        item = IO::OrderSheet.item(name: plasmid.name || "construct", sequence: plasmid.to_s)
        IO::OrderSheet.write(path, [item])
      end

      # +cassette+: plan an expression or selection cassette from the parts
      # catalogue.
      def command_cassette(options)
        plan = cassette_plan(options)
        @out.puts("LAYOUT      #{plan.layout}")
        @out.puts("LENGTH      #{plan.length} bp")
        RbBioLab::Cloning::Cassette::BUDGETS.each_key do |payload|
          @out.puts(format("FITS        %-12s %s", payload, plan.fits?(payload) ? "yes" : "no"))
        end
        @out.puts("SEQUENCE    #{plan.sequence}") if plan.assembled?
        plan.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
        plan.attribution.each { |line| @out.puts("SOURCE      #{line}") }
      end

      # The cassette the flags asked for.
      def cassette_plan(options)
        marker = options[:marker]
        if marker
          return RbBioLab::Cloning::Cassette.selection(marker: marker.to_sym,
                                                       excisable: options[:excisable])
        end

        cds = options[:part] or raise Error, "give --marker or --part"
        RbBioLab::Cloning::Cassette.build(promoter: (options[:promoter] || "EFS").to_sym,
                                          cds: cds.to_sym,
                                          terminator: (options[:terminator] || "SV40_polyA").to_sym,
                                          linker: options[:linker]&.to_sym,
                                          flank: options[:excisable] ? :loxP : nil)
      end

      # +synthesis+: report what will make a sequence hard to synthesise. Named
      # +synthesis+, not +structure+, because +structure+ reads a solved
      # molecular structure: one name for both left this one unreachable.
      def command_synthesis(options)
        sequence = sequence_from(options)
        report = RbBioLab::Cloning::Structure.assess(sequence)
        @out.puts("DIFFICULTY  #{report.difficulty}")
        @out.puts("GC          #{(report.gc_content * 100).round(1)} %")
        @out.puts("LONGEST RUN #{report.longest_run}")
        report.hairpins.first(5).each do |hairpin|
          @out.puts("HAIRPIN     #{hairpin.length} bp stem at #{hairpin.start + 1}, " \
                    "#{hairpin.loop_length} base loop, #{(hairpin.gc * 100).round} % GC")
        end
        report.repeats.first(5).each do |repeat|
          @out.puts("REPEAT      #{repeat.length} bp at #{repeat.first + 1} and #{repeat.second + 1}")
        end
        report.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
      end

      # The construct a cloning command works on.
      def construct_from(options)
        if options[:genbank]
          return RbBioLab::Cloning::Plasmid.from_genbank(IO::Genbank.read(options[:genbank]))
        end

        RbBioLab::Cloning::Plasmid.new(sequence_from(options), name: options[:name],
                                                               circular: !options[:linear])
      end

      # The insert of an assembly, which is always linear.
      def insert_from(options)
        path = options[:insert] or raise Error, "give --insert"
        RbBioLab::Cloning::Plasmid.new(first_record(path), name: "insert", circular: false)
      end
    end
  end
end
