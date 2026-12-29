# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of the effector-engineering module, added in v2.6.0:
    # +domains+, +fusion+, +split+, +switches+, +solubility+ and +coding+.
    #
    # +domains+ comes first for the same reason +proteome+ does: it states that
    # no protein sequence ships here and where each domain has to be obtained
    # from, before anything is designed with it.
    module Engineering
      private

      # +domains+: the domains and linkers a fusion is built from.
      def command_domains(options)
        domains = RbBioLab::Effector::Domains
        listed = options[:domain] ? [domains[options[:domain]]] : domains.all
        return @out.puts(JSON.pretty_generate(domains_hash(listed))) if options[:json]

        @out.puts(domains::NO_SEQUENCE)
        listed.each { |domain| print_domain(domain) }
        print_linkers(domains) unless options[:domain]
      end

      # The domains as data, for --json.
      def domains_hash(listed)
        { note: RbBioLab::Effector::Domains::NO_SEQUENCE,
          domains: listed.map(&:to_h),
          linkers: RbBioLab::Effector::Domains::LINKERS }
      end

      # One domain, as the command line prints it.
      def print_domain(domain)
        @out.puts("#{domain.name}  #{domain.label} (#{domain.role}, #{domain.residues} residues)")
        @out.puts("  from #{domain.source}; #{domain.licence}")
        @out.puts("  #{domain.note}")
      end

      # The linkers, with what each is for.
      def print_linkers(domains)
        @out.puts("linkers:")
        domains::LINKERS.each do |name, linker|
          @out.puts("  #{name} (#{linker[:residues]} residues, #{linker[:rigidity]}): " \
                    "#{linker[:note]}")
        end
      end

      # +fusion+: a fusion laid out, with what it costs to deliver.
      def command_fusion(options)
        plan = RbBioLab::Effector::Fusion.design(
          enzyme: options[:nuclease] || "SpCas9", effector: options[:effector],
          linker: options[:linker] || :XTEN, tags: options[:tags] || [],
          control: options[:control_method], effector_first: options[:effector_first]
        )
        return @out.puts(JSON.pretty_generate(plan.to_h)) if options[:json]

        print_fusion(plan, options[:delivery])
      end

      # One layout, as the command line prints it.
      def print_fusion(plan, route)
        @out.puts(plan.to_s)
        @out.puts("#{plan.residues} residues, #{plan.coding_bases} bases of coding sequence")
        @out.puts("fits: #{plan.routes.join(", ")}")
        if route
          budget = RbBioLab::Effector::Fusion.budget(route)
          @out.puts("#{route}: #{plan.fits?(route) ? "fits" : "does not fit"} — #{budget[:note]}")
        end
        plan.claims.each { |claim| @out.puts("  #{claim.statement} (#{claim.level})") }
        (plan.advice + plan.notes).each { |line| @out.puts(line) }
      end

      # +split+: splitting an editor across two vectors with an intein.
      def command_split(options)
        enzyme = options[:nuclease] || "SpCas9"
        plans = if options[:position]
                  [RbBioLab::Effector::Split.plan(enzyme, at: options[:position],
                                                          intein: options[:intein] || "Npu DnaE")]
                else
                  RbBioLab::Effector::Split.suggest(enzyme,
                                                    intein: options[:intein] || "Npu DnaE")
                end
        return @out.puts(JSON.pretty_generate(plans.map(&:to_h))) if options[:json]

        plans.each { |plan| print_split(plan) }
      end

      # One split plan, as the command line prints it.
      def print_split(plan)
        @out.puts("#{plan.enzyme} split at residue #{plan.position} with #{plan.intein}")
        plan.halves.each do |half|
          @out.puts("  #{half.side} half: #{half.residues} residues plus the intein, " \
                    "#{half.coding_bases} bases#{", fits an AAV" if half.fits?(:aav)}")
        end
        @out.puts("  published: #{plan.published}") if plan.published?
        plan.warnings.each { |line| @out.puts("  #{line}") }
        plan.advice.each { |line| @out.puts("  #{line}") }
      end

      # +switches+: how to turn the editor off, and when.
      def command_switches(options)
        control = RbBioLab::Effector::Control
        if options[:control_method]
          answer = control.plan(options[:control_method], duration_hours: options[:duration])
          return @out.puts(JSON.pretty_generate(answer)) if options[:json]

          return print_switch(answer)
        end
        listed = control.options(options[:kind])
        return @out.puts(JSON.pretty_generate(listed.map(&:to_h))) if options[:json]

        listed.each { |method| print_method(method) }
      end

      # One control method, listed.
      def print_method(method)
        @out.puts("#{method.name}  #{method.label} (#{method.kind}, acts on #{method.acts_on})")
        @out.puts("  onset #{method.onset}#{", reversible" if method.reversible}")
        @out.puts("  needs #{method.needs}")
        @out.puts("  #{method.note}")
      end

      # One control plan, as the command line prints it.
      def print_switch(answer)
        print_method(RbBioLab::Effector::Control[answer[:method][:name]])
        answer[:notes].each { |line| @out.puts(line) }
        @out.puts("measure:")
        answer[:measurements].each { |line| @out.puts("  #{line}") }
      end

      # +solubility+: what the fusion's own sequence says about it.
      def command_solubility(options)
        path = options[:residues] or
          raise Error, "give --residues, the fusion's amino-acid sequence from your own file"
        report = RbBioLab::Effector::Properties.assess(read_residues(path),
                                                       buffer_ph: options[:buffer_ph] || 7.4)
        return @out.puts(JSON.pretty_generate(report.to_h)) if options[:json]

        print_solubility(report)
      end

      # A protein sequence from the user's file, FASTA or plain text.
      def read_residues(path)
        File.read(path).lines.reject { |line| line.start_with?(">") }.join.gsub(/\s+/, "")
      end

      # One report, as the command line prints it.
      def print_solubility(report)
        @out.puts("#{report.residues} residues, isoelectric point " \
                  "#{report.isoelectric_point.round(2)}")
        report.charge_at.each do |acidity, value|
          @out.puts("  net charge #{value.round(1)} at pH #{acidity}")
        end
        report.patches.each do |patch|
          @out.puts("  hydrophobic window #{patch.start}-#{patch.finish}, " \
                    "mean hydropathy #{patch.mean.round(2)}")
        end
        report.notes.each { |line| @out.puts(line) }
      end

      # +coding+: the editor's coding sequence, optimised and scanned.
      def command_coding(options)
        path = options[:coding] or
          raise Error, "give --coding, the editor's coding sequence from your own file"
        review = RbBioLab::Effector::Coding.review(
          read_residues(path), avoid: options[:enzymes] || [],
                               context: options[:upstream]
        )
        return @out.puts(JSON.pretty_generate(review)) if options[:json]

        print_coding(review)
      end

      # One review, as the command line prints it.
      def print_coding(review)
        @out.puts("#{review[:bases]} bases, #{review[:changes]} codons changed, " \
                  "protein #{review[:protein_unchanged] ? "unchanged" : "CHANGED — do not use"}")
        review[:warnings].each { |line| @out.puts("  #{line}") }
        review[:splice_sites].each do |match|
          @out.puts("  #{match[:label]} at base #{match[:position]}: #{match[:motif]}")
        end
        kozak = review[:kozak]
        @out.puts("  start context #{kozak[:context]}: " \
                  "#{kozak[:matches] ? "matches" : "does not match"} the Kozak consensus")
        review[:notes].each { |line| @out.puts(line) }
      end
    end
  end
end
