# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require_relative "ribbon"

module RbBioLab
  module Gui
    # What a ribbon button does when it is pressed.
    #
    # Up to v1.0.3 the ribbon's buttons were built, named and shown — and
    # connected to nothing, so pressing one did nothing at all and said
    # nothing either. That is worse than a disabled button: a button that
    # answers nothing looks like a broken application.
    #
    # Every command in Ribbon::TABS has an entry here, and every entry answers.
    # A command the window can carry out with what it already has runs and
    # shows its result. A command that needs a file, a project or an answer
    # from the user says which, and names the command line that does the same
    # work today — RbBioLab AI's command line is complete where its window is
    # not, and sending someone there is an answer; silence is not.
    module Commands
      # What pressing a button did: the command's id, the line the window
      # shows, and whether the work was done (+:shown+) or the command needs
      # something first (+:needs+).
      Response = Struct.new(:id, :text, :kind, keyword_init: true) do
        # True when the command carried out its work.
        def done? = kind == :shown
      end

      # Commands that need something before they can run, with the command
      # line that does the same work now. The text is what the window shows.
      NEEDS = {
        apply_variants: ["a patient VCF and a guide set", "rbbiolab guides --vcf patient.vcf"],
        add_construct: ["a project and a construct", nil],
        add_experiment: ["a project and an experiment", nil],
        audit_trail: ["a project with an audit trail", nil]
      }.freeze

      module_function

      # :call-seq:
      #   Commands.run(window, command) -> Response
      #
      # Carries out a ribbon command and returns what the window should show.
      # Never returns nil and never answers nothing: a command that cannot run
      # yet says what it needs.
      def run(window, command)
        id = command[:id].to_sym
        handler = "do_#{id}"
        return send(handler, window) if respond_to?(handler)

        needs, cli = NEEDS.fetch(id, ["something this version does not describe", nil])
        text = "#{command[:label]} needs #{needs}."
        text = "#{text} From the command line now: #{cli}" if cli
        Response.new(id: id, text: text, kind: :needs)
      end

      # :call-seq:
      #   Commands.described?(id) -> true or false
      #
      # Whether a command id has an answer here at all. Every id in
      # Ribbon::TABS must, which a spec checks.
      def described?(id)
        id = id.to_sym
        respond_to?("do_#{id}") || NEEDS.key?(id)
      end

      # The commands that ask the user for something before they can answer: a
      # file from the chooser, or the fields of a form. They run — the window
      # does the asking — but what they answer depends on what comes back, so
      # they are not among the commands that simply carry out their work.
      ASKS = %i[open_fasta open_genbank load_gff3 load_vcf open_project save_project
                choose_nuclease choose_assembly offline_mode
                target_context mechanism strategy wizard find_guides scan_offtargets
                repair_outcomes base_editor prime_editor modulator integrase
                donor plasmid digest assemble primers optimise cassette synthesis
                export payload aav lnp gold integrating electroporation animal_dose
                biodistribution regulatory_path
                tide cleavage amplicon measured structural p53 readout
                fetch_structure complex viewer hybridisation folding mfe secondary
                dynamics kinetics
                protocol inventory passages register pipeline trail export_report
                run_gate show_flags gmo consent privacy committee packet programme
                milestones gate animal_models safety_studies estimate dossier].freeze

      # Ids of the commands that ask the user for something first.
      def asks = ASKS

      # Ids of the commands that carry out their work with what the window
      # already has, asking for nothing.
      def immediate = runnable - ASKS

      # Ids of the commands that run now, rather than saying what they need.
      def runnable
        Ribbon::TABS.flat_map { |tab| tab[:groups] }
                    .flat_map { |group| group[:commands] }
                    .map { |command| command[:id] }
                    .select { |id| respond_to?("do_#{id}") }
      end

      # -- the windows of the Home and Design tabs ---------------------------
      #
      # Each opens the form its command needs and carries the command out when
      # Run is pressed; DesignWindows holds what each asks for and what it
      # answers.
      WINDOWS = %i[target_context mechanism strategy wizard find_guides scan_offtargets
                   repair_outcomes base_editor prime_editor modulator integrase
                   donor plasmid digest assemble primers optimise cassette synthesis
                   export
                   payload aav lnp gold integrating electroporation animal_dose
                   biodistribution regulatory_path
                   tide cleavage amplicon measured structural p53 readout
                   fetch_structure complex viewer hybridisation folding mfe secondary
                   dynamics kinetics
                   protocol inventory passages register pipeline trail export_report
                   run_gate show_flags gmo consent privacy committee packet programme
                   milestones gate animal_models safety_studies estimate dossier].freeze

      WINDOWS.each { |id| define_method("do_#{id}") { |window| window.ask_command(id) } }
      module_function(*WINDOWS.map { |id| "do_#{id}" })

      # -- the commands that open and save files ------------------------------

      # A FASTA file: its first record becomes the target sequence.
      def do_open_fasta(window) = window.open_file(:fasta, id: :open_fasta)

      # A GenBank file: the sequence and the features annotated on it.
      def do_open_genbank(window) = window.open_file(:genbank, id: :open_genbank)

      # A GFF3 file, overlaid on whatever sequence is open.
      def do_load_gff3(window) = window.open_file(:gff3, id: :load_gff3)

      # A patient VCF, overlaid on the candidates.
      def do_load_vcf(window) = window.open_file(:vcf, id: :load_vcf)

      # A project file, upgraded on the way in where it was written by an
      # older version.
      def do_open_project(window) = window.open_file(:project, id: :open_project)

      # The open project, written back to where it came from.
      def do_save_project(window) = window.save_project_file

      # -- the commands that set what the next command works from -------------

      # The nuclease the designer will work against.
      def do_choose_nuclease(window) = window.ask(:choose_nuclease, %i[nuclease])

      # The reference assembly the project works against.
      def do_choose_assembly(window) = window.ask(:choose_assembly, %i[assembly])

      # Whether to go to the network at all. Off, nothing is fetched: the local
      # cache answers or the command says what is missing from it.
      def do_offline_mode(window) = window.ask(:offline_mode, %i[offline])

      # -- the commands that run with what the application already has --------

      # A new, empty project, held in memory until it is saved.
      def do_new_project(window)
        project = Project.new(name: "Untitled project")
        window.open_project(project)
        Response.new(id: :new_project,
                     text: "New project \"#{project.name}\", held in memory. " \
                           "Save writes it to a file.",
                     kind: :shown)
      end

      # Every reference source with its licence, restricted ones marked.
      def do_cache_status(window)
        sources = Data::Source.all
        window.show_sources(sources)
        Response.new(id: :cache_status,
                     text: "#{sources.length} reference source(s), " \
                           "#{sources.count(&:restricted?)} restricted by their terms.",
                     kind: :shown)
      end
    end
  end
end
