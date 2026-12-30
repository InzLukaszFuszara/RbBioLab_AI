# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  class CLI
    # The commands of epigenome editing as a modality of its own: +effectors+,
    # +tss+, +repress+ and +activate+ from v2.3.0, and +writers+, +mark+,
    # +boundary+ and +binding+ from v2.4.0.
    #
    # These commands design nothing that cuts. What they place is an effector
    # domain inside a window measured from the transcription start site, so the
    # start site is the load-bearing number here and the commands refuse to pick
    # one for a gene whose files hold several far apart. The safety gate runs in
    # front of every plan exactly as it does for a nuclease: no double-strand
    # break is not a mitigating circumstance for heritable editing.
    module EpigenomeEditing
      private

      # +effectors+: the catalogue of repressor and activator domains, with
      # what each was shown to do and in what system.
      def command_effectors(options)
        wanted = if options[:mode]
                   RbBioLab::Epigenome::Effectors.for_mode(options[:mode])
                 else
                   RbBioLab::Epigenome::Effectors::REGISTRY.each_value.to_a
                 end
        return @out.puts(JSON.pretty_generate(wanted.map(&:to_h))) if options[:json]

        wanted.each { |effector| print_effector(effector) }
        @out.puts("NOTE        #{RbBioLab::Epigenome::Effectors::NO_FOLD_CHANGE}")
        @out.puts("NOTE        #{RbBioLab::Epigenome::Effectors::NO_BREAK_IS_NOT_NO_RISK}")
      end

      # One catalogue entry, as the command line prints it.
      def print_effector(effector)
        @out.puts("#{effector.name}  #{effector.fusion}")
        @out.puts("  mode:     #{effector.mode}#{", works from distal elements" if effector.distal?}")
        @out.puts("  window:   #{effector.window.first} to #{effector.window.last} nt from the TSS, " \
                  "best #{effector.optimum.first} to #{effector.optimum.last}")
        @out.puts("  shown:    #{effector.shown}")
        @out.puts("  system:   #{effector.system}")
        @out.puts("  cargo:    about #{effector.cargo} amino acids")
        @out.puts("CLAIM       #{effector.claim}")
        @out.puts("  note:     #{effector.note}")
      end

      # +tss+: the transcription start sites of a gene, and whether choosing
      # between them is a guess.
      def command_tss(options)
        gene = RbBioLab::Epigenome::Promoter.gene(start_sites(options), gene_name(options))
        return @out.puts(JSON.pretty_generate(gene.to_h)) if options[:json]

        gene.sites.each do |site|
          @out.puts("#{site.locus}  #{site.strand} strand  #{site.name}" \
                    "#{"  #{site.support} CAGE tags" if site.support}")
        end
        print_claims(gene.claims)
        gene.warnings.each { |warning| @out.puts("WARNING     #{warning}") }
      end

      # +repress+: guides for a repressor, placed against the start site.
      def command_repress(options) = run_epigenome_edit(options, :repression)

      # +activate+: guides for an activator, placed against the start site.
      def command_activate(options) = run_epigenome_edit(options, :activation)

      # Both commands are the same work with a different default effector: the
      # placement, the gate in front of it and the warnings do not differ by
      # mode, and writing them twice would let them drift apart.
      def run_epigenome_edit(options, mode)
        plan = epigenome_plan(options, mode)
        return @out.puts(JSON.pretty_generate(plan.to_h)) if options[:json]

        print_epigenome_plan(plan)
      end

      # The plan itself, from a promoter or from an element.
      def epigenome_plan(options, mode)
        sequence = sequence_from(options)
        effector = options[:effector] || default_effector(mode)
        common = { effector: effector, cell_type: options[:cell_type] || options[:context],
                   gene: gene_name(options), offset: (options[:sequence_start] || 1) - 1,
                   top: options[:top] }
        if options[:enhancer]
          RbBioLab::Design::EpigenomeEdit.element_plan(
            sequence, element: element_from(options[:enhancer]), **common
          )
        else
          RbBioLab::Design::EpigenomeEdit.plan(
            sequence, site: chosen_site(options), panel: options[:panel],
                      window_only: !options[:outside_window], **common
          )
        end
      end

      # The effector used when the user named none. Stated here rather than in
      # a parameter default, because the default differs by command.
      def default_effector(mode) = mode == :activation ? :VPR : :"ZIM3-KRAB"

      # The start site to design against. A gene whose files hold several far
      # apart is not resolved silently: the user is told to pick one with
      # --start-site, because the window is measured from whichever site the
      # cells actually use and this application cannot know which that is.
      def chosen_site(options)
        return named_site(options) if options[:start_site]

        gene = RbBioLab::Epigenome::Promoter.gene(start_sites(options), gene_name(options))
        if gene.ambiguous?
          raise Error, "#{gene.name} has #{gene.sites.length} start sites far enough apart " \
                       "to need different guides (#{gene.sites.map(&:locus).join(", ")}). " \
                       "#{RbBioLab::Epigenome::Promoter::AMBIGUITY_WARNING} Give one with " \
                       "--start-site."
        end
        gene.dominant
      end

      # The start site the user named by position.
      def named_site(options)
        RbBioLab::Epigenome::Promoter::Site.new(
          gene: gene_name(options), chromosome: options[:chromosome] || "seq",
          position: options[:start_site] - 1,
          strand: strand_of(options[:orientation]),
          source: "given on the command line", evidence: :inferred
        )
      end

      # The strand a user named. The declared choices are "forward" and
      # "reverse", and "plus" and "minus" are what the coordinates are written
      # in, so both spellings are read here rather than one of them being
      # silently taken for the other. The window has its own copy of this, and
      # the two agree; a spec drives both.
      def strand_of(value)
        %w[reverse minus -].include?(value.to_s.downcase) ? :minus : :plus
      end

      # The start sites named by --tss and --cage, read together so that a
      # measurement and an annotation of the same gene are compared rather than
      # chosen between by the order of the flags.
      def start_sites(options)
        sites = []
        if options[:annotation]
          sites.concat(RbBioLab::Epigenome::Promoter.read_annotation(
                         options[:annotation], cell_type: options[:track_cell_type]
                       ))
        end
        if options[:cage]
          sites.concat(RbBioLab::Epigenome::Promoter.read_cage(
                         options[:cage],
                         cell_type: options[:track_cell_type] || options[:cell_type] ||
                                    options[:context]
                       ))
        end
        raise Error, "give --annotation, --cage or --start-site" if sites.empty?

        sites
      end

      # The gene the command is about.
      def gene_name(options)
        options[:gene] or raise Error, "give --gene"
      end

      # An element given as chr:start-stop, in the 1-based inclusive form the
      # interface uses everywhere.
      def element_from(text)
        match = /\A(?<chromosome>[^:]+):(?<start>\d+)-(?<stop>\d+)\z/.match(text.to_s)
        raise Error, "--enhancer takes chr:start-stop" if match.nil?

        RbBioLab::Epigenome::Interval.new(chromosome: match[:chromosome],
                                          start: Integer(match[:start]) - 1,
                                          stop: Integer(match[:stop]), name: text.to_s)
      end

      # Where a placement sits relative to the effector's window.
      def window_word(placement)
        return "best" if placement.in_optimum?

        placement.in_window? ? "inside" : "outside"
      end

      # A plan, as the command line prints it: the placement table first,
      # because placement is the design, then what is claimed, then what the
      # user has to know before running it.
      def print_epigenome_plan(plan)
        @out.puts("#{plan.effector.name} (#{plan.effector.mode}) at #{plan.target}, " \
                  "read for #{plan.cell_type}")
        @out.puts("SPACER                   STRAND     DIST     SCORE  WINDOW")
        plan.guides.each do |placement|
          @out.puts(format("%-24s %-6s %8d %9.3f  %s", placement.guide.spacer.to_s,
                           placement.guide.strand, placement.distance, placement.score,
                           window_word(placement)))
        end
        print_claims(plan.claims)
        plan.advice.each { |line| @out.puts("ADVICE      #{line}") }
        plan.warnings.each { |line| @out.puts("WARNING     #{line}") }
      end

      # +writers+: the catalogue of writers and erasers, with the durability
      # each one was shown to have. <tt>--mode</tt> narrows it to +methylate+,
      # +demethylate+ or +histone+.
      def command_writers(options)
        # --mode rather than a flag of its own: the catalogue commands all
        # answer the same question, "which of these do I want", and one flag
        # for it keeps the two front ends asking the same thing.
        found = if options[:mode]
                  RbBioLab::Epigenome::Writers.for_action(options[:mode])
                else
                  RbBioLab::Epigenome::Writers::REGISTRY.each_value.to_a
                end
        return @out.puts(JSON.pretty_generate(found.map(&:to_h))) if options[:json]

        found.each { |writer| print_writer(writer) }
        @out.puts("NOTE        #{RbBioLab::Epigenome::Writers::NOT_PERMANENT}")
        @out.puts("NOTE        #{RbBioLab::Epigenome::Writers::MITOTIC_NOT_MEIOTIC}")
      end

      # One catalogue entry, as the command line prints it.
      def print_writer(writer)
        @out.puts("#{writer.name}  #{writer.fusion}")
        @out.puts("  action:   #{writer.action}, #{writer.mark}")
        @out.puts("  spread:   about #{writer.spread} nt from the binding site")
        measured = writer.measured_for ? ", measured over #{writer.measured_for}" : nil
        @out.puts("  lasts:    #{writer.durability}#{measured}")
        @out.puts("  shown:    #{writer.shown}")
        @out.puts("  system:   #{writer.system}")
        @out.puts("CLAIM       #{writer.claim}")
        @out.puts("  note:     #{writer.note}")
      end

      # +mark+: a plan for writing or erasing a mark, with the CpG density in
      # reach, the genes inside the spread and the durability it chooses.
      def command_mark(options)
        plan = RbBioLab::Design::MarkEdit.plan(
          sequence_from(options), writer: writer_from(options),
                                  cell_type: options[:cell_type] || options[:context], gene: options[:gene],
                                  chromosome: options[:chromosome] || "seq",
                                  offset: (options[:sequence_start] || 1) - 1,
                                  position: options[:position] && (options[:position] - 1),
                                  start_sites: annotated_genes(options), domains: domain_tracks(options),
                                  top: options[:top]
        )
        return @out.puts(JSON.pretty_generate(plan.to_h)) if options[:json]

        print_mark_plan(plan)
      end

      # A mark plan, as the command line prints it.
      def print_mark_plan(plan)
        @out.puts("#{plan.writer.name} (#{plan.writer.action}) at #{plan.target}, " \
                  "read for #{plan.cell_type}")
        island = plan.density.island? ? ", a CpG island" : nil
        @out.puts("  #{plan.density.cpgs} CpG(s) in reach of the effector, " \
                  "observed-over-expected #{plan.density.ratio.round(2)}#{island}")
        @out.puts("SPACER                   STRAND     DIST    ON-TGT")
        plan.guides.each do |placement|
          @out.puts(format("%-24s %-6s %8d %9.3f", placement.guide.spacer.to_s,
                           placement.guide.strand, placement.distance, placement.on_target))
        end
        plan.neighbours.each { |neighbour| @out.puts("ALSO INSIDE #{neighbour}") }
        print_claims(plan.claims)
        plan.advice.each { |line| @out.puts("ADVICE      #{line}") }
        plan.warnings.each { |line| @out.puts("WARNING     #{line}") }
      end

      # +boundary+: what targeting a contact-domain boundary means, which is
      # every gene in the domain.
      def command_boundary(options)
        chromosome = options[:chromosome] or raise Error, "give --chromosome"
        position = options[:position] or raise Error, "give --position"
        answer = RbBioLab::Design::MarkEdit.boundary_plan(
          domain_tracks(options), annotated_genes(options),
          cell_type: options[:cell_type] || options[:context], chromosome: chromosome,
          position: position - 1, gene: options[:gene]
        )
        return @out.puts(JSON.pretty_generate(answer_hash(answer))) if options[:json]

        @out.puts("Contact domain around #{answer[:position]} in #{answer[:cell_type]}")
        answer[:neighbours].each { |neighbour| @out.puts("IN DOMAIN   #{neighbour}") }
        print_claims(answer[:claims])
        answer[:advice].each { |line| @out.puts("ADVICE      #{line}") }
        answer[:warnings].each { |line| @out.puts("WARNING     #{line}") }
      end

      # The boundary answer as data, for --json.
      def answer_hash(answer)
        answer.merge(neighbours: answer[:neighbours].map(&:to_h),
                     claims: answer[:claims].map(&:to_h))
      end

      # +binding+: where a dead Cas protein is expected to bind, which is not
      # where a nuclease would cut.
      def command_binding(options)
        guide = binding_guide(options)
        sites = RbBioLab::Epigenome::Binding.sites(
          guide, sequence_from(options, :reference).to_s,
          cell_type: options[:cell_type] || options[:context],
          tolerance: options[:tolerance] || RbBioLab::Epigenome::Binding::TOLERANCE,
          start_sites: annotated_genes(options), window: options[:promoter_window] || 1_000
        )
        return @out.puts(JSON.pretty_generate(sites.map(&:to_h))) if options[:json]

        print_binding(sites, options)
      end

      # The binding sites, as the command line prints them.
      def print_binding(sites, options)
        @out.puts("#{sites.length} candidate binding site(s), " \
                  "#{RbBioLab::Epigenome::Binding.seed_matched(sites).length} with the seed matched")
        @out.puts("LOCUS                 STRAND  MM  SEED  PROTOSPACER")
        sites.first(options[:top] || 20).each do |site|
          @out.puts(format("%-20s %-7s %3d %5d  %s", site.locus, site.strand, site.mismatches,
                           site.seed_mismatches, site.protospacer))
        end
        print_claims(RbBioLab::Epigenome::Binding.claims(sites,
                                                         cell_type: options[:cell_type] ||
                                                                    options[:context]))
        RbBioLab::Epigenome::Binding.caution(sites, effector: options[:effector])
                                    .each { |line| @out.puts("WARNING     #{line}") }
      end

      # The guide a binding scan is about: the spacer the user named.
      def binding_guide(options)
        spacer = options[:spacer] or raise Error, "give --spacer"
        RbBioLab::Design::GuideFinder.new.candidates(
          RbBioLab::Sequence.new("#{spacer}#{RbBioLab::Design::Nuclease[options[:nuclease] || :SpCas9]
                                              .pam.tr("N", "G")}"),
          nuclease: options[:nuclease] || :SpCas9
        ).first or raise Error, "the spacer and PAM given do not form a candidate for this nuclease"
      end

      # The writer the command is about, refused when it is missing: these
      # systems differ from one another in durability, which is the property
      # that matters most here, so there is no default.
      def writer_from(options)
        name = options[:writer] or
          raise Error, "give --writer, e.g. CRISPRoff; see rbbiolab writers"

        RbBioLab::Epigenome::Writers[name]
      end

      # The start sites named by --genes, which is how the genes inside an
      # intervention are listed without the user having to ask.
      def annotated_genes(options)
        return [] if options[:genes].nil?

        RbBioLab::Epigenome::Promoter.read_annotation(options[:genes],
                                                      cell_type: options[:track_cell_type])
      end

      # The contact domains named by --domains.
      def domain_tracks(options)
        return [] if options[:domains].nil?

        [RbBioLab::Epigenome::Architecture.read_domains(
          options[:domains], cell_type: options[:cell_type] || options[:context]
        )]
      end
    end
  end
end
