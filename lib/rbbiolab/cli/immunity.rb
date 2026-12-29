# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the immunogenicity module, added in v2.8.0: +epitopes+,
    # +neoantigens+, +deimmunise+, +immunity+ and +ligandome+.
    #
    # +immunity+ comes first in practice: it is the one that answers with
    # measurements rather than with hypotheses, and it answers with several
    # studies rather than one number.
    module Immunity
      private

      # +epitopes+: the peptides a protein could present, and the characterised
      # ones among them.
      def command_epitopes(options)
        path = options[:residues] or
          raise Error, "give --residues, the protein's sequence from your own file"
        known = options[:iedb] ? RbBioLab::Immunogenicity::Epitopes.read_iedb(options[:iedb]) : []
        answer = RbBioLab::Immunogenicity::Epitopes.map(
          read_residues(path), epitopes: known, mhc_class: options[:mhc_class] || "i",
                               predictor: options[:predictor]&.to_sym
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_epitopes(answer)
      end

      # One peptide map, as the command line prints it.
      def print_epitopes(answer)
        @out.puts("#{answer[:peptides]} peptide(s) of #{answer[:length]} residues, " \
                  "class #{answer[:mhc_class]}")
        answer[:known].each do |known|
          @out.puts("  #{known[:sequence]} #{known[:start]}-#{known[:stop]}: " \
                    "#{known[:outcome]}#{" with #{known[:allele]}" if known[:allele]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +neoantigens+: what the edit created that is in no reference proteome.
      def command_neoantigens(options)
        path = options[:residues] or
          raise Error, "give --residues, the edited product's sequence"
        proteome = options[:proteome] or
          raise Error, "give --proteome, a reference proteome you downloaded"
        answer = RbBioLab::Immunogenicity::Neoantigens.assess(
          read_residues(path),
          reference: RbBioLab::Immunogenicity::Neoantigens.read_proteome(proteome),
          junction: options[:junction], length: options[:peptide_length] || 9
        )
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_neoantigens(answer)
      end

      # The novel peptides, as the command line prints them.
      def print_neoantigens(answer)
        @out.puts("#{answer[:novel].length} novel peptide(s), #{answer[:spanning]} spanning " \
                  "the junction")
        answer[:novel].first(20).each do |peptide|
          @out.puts("  #{peptide[:sequence]} #{peptide[:start]}-#{peptide[:stop]}" \
                    "#{" (spans the junction)" if peptide[:spans_junction]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +deimmunise+: substitutions inside one epitope, with what they cost.
      def command_deimmunise(options)
        path = options[:residues] or raise Error, "give --residues, the protein's sequence"
        epitope = options[:epitope] or
          raise Error, "give --epitope, the peptide to work on"
        answer = RbBioLab::Immunogenicity::Deimmunisation.options(read_residues(path),
                                                                  epitope: epitope)
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_deimmunise(answer)
      end

      # The substitutions, as the command line prints them.
      def print_deimmunise(answer)
        @out.puts("#{answer[:epitope]} at residue #{answer[:at]}: " \
                  "#{answer[:substitutions].length} conservative substitution(s)")
        answer[:substitutions].each do |entry|
          @out.puts("  #{entry[:label]}  pI #{entry[:isoelectric_point]} " \
                    "(#{format("%+.2f", entry[:isoelectric_shift])})" \
                    "#{"  #{entry[:caution]}" if entry[:caution]}")
        end
        answer[:notes].each { |line| @out.puts(line) }
      end

      # +immunity+: what the population already carries, study by study.
      def command_immunity(options)
        register = RbBioLab::Immunogenicity::PriorImmunity
        if options[:antigen]
          answer = register.spread(options[:antigen])
          return @out.puts(JSON.pretty_generate(answer)) if options[:json]

          return print_immunity(register.for(options[:antigen]), answer)
        end
        return @out.puts(JSON.pretty_generate(register.all.map(&:to_h))) if options[:json]

        register.all.each { |entry| @out.puts(immunity_line(entry)) }
        @out.puts(register::PREVALENCE_IS_AN_ASSAY)
      end

      # One antigen's published measurements.
      def print_immunity(measurements, answer)
        measurements.each { |entry| @out.puts(immunity_line(entry)) }
        answer[:notes].each { |line| @out.puts(line) }
        RbBioLab::Immunogenicity::PriorImmunity.second_dose.each { |line| @out.puts(line) }
      end

      # One measurement on one line.
      def immunity_line(entry)
        "#{entry.antigen}  #{entry.percent}  #{entry.measured}  " \
          "#{"n=#{entry.cohort}  " if entry.cohort}#{entry.assay}  (#{entry.citation})"
      end

      # +ligandome+: the experiment that tests the prediction.
      def command_ligandome(options)
        peptidomics = RbBioLab::Immunogenicity::Peptidomics
        if options[:presented]
          answer = peptidomics.read(Array(options[:presented]),
                                    expected: Array(options[:intended]))
          return @out.puts(JSON.pretty_generate(answer)) if options[:json]

          return print_ligandome_result(answer)
        end
        answer = peptidomics.plan(antigen: options[:antigen] || "the delivered protein",
                                  mhc_class: options[:mhc_class] || "i",
                                  peptides: Array(options[:intended]))
        return @out.puts(JSON.pretty_generate(answer)) if options[:json]

        print_ligandome_plan(answer)
      end

      # The plan, as the command line prints it.
      def print_ligandome_plan(answer)
        answer[:requirements].each { |key, value| @out.puts("#{key}: #{value}") }
        @out.puts("controls:")
        answer[:controls].each { |key, value| @out.puts("  #{key}: #{value}") }
        answer[:notes].each { |line| @out.puts(line) }
      end

      # The result, as the command line prints it.
      def print_ligandome_result(answer)
        @out.puts("presented: #{answer[:presented].join(", ")}") unless answer[:presented].empty?
        @out.puts("not found: #{answer[:not_found].join(", ")}") unless answer[:not_found].empty?
        @out.puts("unexpected: #{answer[:unexpected].join(", ")}") unless answer[:unexpected].empty?
        answer[:notes].each { |line| @out.puts(line) }
      end
    end
  end
end
