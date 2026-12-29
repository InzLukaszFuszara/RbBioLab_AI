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
        target_context: ["a target cell type", "rbbiolab strategy --gene HBB --context hspc"],
        mechanism: ["a gene and a variant", "rbbiolab strategy --gene HBB --variant E6V"],
        strategy: ["a gene and a target cell type", "rbbiolab strategy --gene HBB --context hspc"],
        wizard: ["a strategy to walk through", "rbbiolab strategy --gene HBB --context hspc"],
        find_guides: ["a target sequence", "rbbiolab guides --fasta target.fa --gene HBB"],
        scan_offtargets: ["a guide and a reference genome",
                          "rbbiolab offtargets --spacer GTTGCCCCACAGGGCAGTAA --reference genome.fa"],
        apply_variants: ["a patient VCF and a guide set", "rbbiolab guides --vcf patient.vcf"],
        repair_outcomes: ["a cut site", "rbbiolab outcomes --spacer GTTGCCCCACAGGGCAGTAA"],
        base_editor: ["a target base", "rbbiolab editors --gene HBB --variant E6V"],
        prime_editor: ["an intended edit", "rbbiolab pegrna --gene HBB --edit GAG>GTG"],
        modulator: ["a gene to modulate", "rbbiolab modulate --gene HBB --direction up"],
        integrase: ["a cargo to insert", "rbbiolab insert --cargo cassette.fa"],
        donor: ["an edit to repair towards", "rbbiolab donor --gene HBB --edit GAG>GTG"],
        plasmid: ["a construct to map", "rbbiolab plasmid --file construct.gb"],
        digest: ["a construct and an enzyme", "rbbiolab digest --file construct.gb --enzyme EcoRI"],
        assemble: ["the fragments to assemble", "rbbiolab assemble --file construct.gb"],
        primers: ["a region to amplify", "rbbiolab primers --file construct.gb --from 1 --to 500"],
        optimise: ["a coding sequence", "rbbiolab optimise --file cds.fa --host human"],
        export: ["a construct to export", "rbbiolab export --file construct.gb --format sbol"],
        payload: ["a payload to plan", "rbbiolab payload --editor spcas9 --donor ssodn"],
        aav: ["a cargo to fit in a capsid", "rbbiolab aav --serotype AAV9 --cargo 4000"],
        lnp: ["a payload for the particle", "rbbiolab lnp --payload mrna"],
        gold: ["a payload for the particle", "rbbiolab gold --payload rnp"],
        integrating: ["a vector to assess", "rbbiolab vector --kind lentivirus"],
        electroporation: ["a cell type and a payload",
                          "rbbiolab electroporation --cells hspc --payload rnp"],
        animal_dose: ["a species, a route and a weight",
                      "rbbiolab animal --serotype AAV9 --species macaque --weight 4.2"],
        tide: ["a pair of Sanger traces", "rbbiolab tide --control control.ab1 --edited edited.ab1"],
        cleavage: ["a cleavage assay table", "rbbiolab cleavage --file assay.csv"],
        amplicon: ["sequenced reads", "rbbiolab amplicon --file reads.fastq"],
        measured: ["measured outcomes to report", "rbbiolab measured --file outcomes.csv"],
        structural: ["an alignment table", "rbbiolab structural --file alignment.tsv"],
        p53: ["a response readout", "rbbiolab p53 --file readout.csv"],
        readout: ["a readout to interpret", "rbbiolab readout --file readout.csv"],
        fetch_structure: ["a structure to fetch", "rbbiolab structure --id 1A8O"],
        complex: ["a structure and a guide", "rbbiolab complex --file structure.pdb"],
        viewer: ["a structure to draw", "rbbiolab view --file examples/1A8O.pdb"],
        hybridisation: ["two sequences to hybridise", "rbbiolab duplex --rna GUUUU --dna GTTTT"],
        folding: ["an RNA sequence to fold", "rbbiolab folding --spacer GUUUUAGAGCUAGAAAUAGCAAG"],
        mfe: ["an RNA sequence to fold", "rbbiolab mfe --spacer GUUUUAGAGCUAGAAAUAGCAAG"],
        secondary: ["a structure file", "rbbiolab secondary --file examples/1A8O.pdb"],
        dynamics: ["a structure to simulate", "rbbiolab dynamics --file structure.pdb"],
        kinetics: ["an animal species and a dose", "rbbiolab kinetics --species mouse"],
        add_construct: ["a project and a construct", nil],
        add_experiment: ["a project and an experiment", nil],
        register: ["a project to register the work in", nil],
        protocol: ["a protocol to freeze", "rbbiolab protocol --file protocol.md"],
        inventory: ["a project with stock movements", nil],
        passages: ["a project with culture records", nil],
        pipeline: ["a pipeline description", "rbbiolab pipeline --file pipeline.yml"],
        trail: ["a project with an audit trail", nil],
        export_report: ["a project to report on", nil],
        run_gate: ["a design to put through the gate",
                   "rbbiolab legal --gene HBB --context hspc --delivery lnp"],
        show_flags: ["a design with flags to show", nil],
        audit_trail: ["a project with an audit trail", nil],
        committee: ["a project to assemble a submission from", nil],
        packet: ["a project and a verdict", nil],
        privacy: ["a consent record to check", nil],
        gate: ["a programme with recorded evidence", "rbbiolab gate --milestone safety_studies"],
        estimate: ["the stages you want estimated", "rbbiolab estimate --parallel"],
        dossier: ["a design to assemble a dossier for", "rbbiolab dossier --gene HBB"]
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
                choose_nuclease choose_assembly offline_mode].freeze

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

      # The vector, route and species combinations a published study measured.
      def do_biodistribution(window)
        lines = Delivery::Biodistribution.studied.map do |study|
          pattern = Delivery::Biodistribution.report(study[:vector], route: study[:route],
                                                                     species: study[:species])
          "#{study[:vector]} by #{study[:route]} in #{study[:species]}: " \
            "#{pattern.tissues.map(&:name).join(" > ")} (#{pattern.reference})"
        end
        window.show_report("Animal biodistribution — what has been measured", lines)
        Response.new(id: :biodistribution,
                     text: "#{lines.length} published vector, route and species combination(s). " \
                           "No human figure is given, by design.",
                     kind: :shown)
      end

      # The milestones from target selection to a first-in-human application.
      def do_milestones(window)
        lines = Translate::Milestone.path.map do |step|
          needs = step.needs.empty? ? "nothing before it" : step.needs.join(", ")
          "#{step.order}. #{step.label} — after #{needs}"
        end
        window.show_report("Programme milestones", lines)
        Response.new(id: :milestones,
                     text: "#{lines.length} milestone(s). RbBioLab AI does not calculate a human " \
                           "starting dose at the last one.",
                     kind: :shown)
      end

      # The Safety tab's view of the programme: the same milestones the
      # Programme tab shows, because there is one programme.
      def do_programme(window) = do_milestones(window)

      # Each animal model, and what it cannot answer.
      def do_animal_models(window)
        lines = Translate::AnimalModel::MODELS.map do |_name, model|
          "#{model[:label]}: answers #{model[:answers].first}; " \
            "cannot answer #{model[:cannot_answer].first}"
        end
        window.show_report("Animal models", lines)
        Response.new(id: :animal_models,
                     text: "#{lines.length} model(s), each with what it cannot answer.",
                     kind: :shown)
      end

      # The toxicology studies a programme is expected to carry out.
      def do_safety_studies(window)
        lines = Translate::Toxicology::STUDIES.map do |name, study|
          "#{name}: #{study[:label]} — #{study[:question]}"
        end
        window.show_report("Toxicology studies", lines)
        Response.new(id: :safety_studies,
                     text: "#{lines.length} study type(s). RbBioLab AI does not say when enough " \
                           "has been done; the regulator does.",
                     kind: :shown)
      end

      # The statutes a somatic programme in the EU and Poland runs under.
      def do_regulatory_path(window)
        lines = (Safety::Jurisdiction::EU_STEPS + Safety::Jurisdiction::PL_STEPS).map do |step|
          "#{step[:body]}: #{step[:instrument]} — #{step[:what]}"
        end
        window.show_report("Regulatory instruments", lines)
        Response.new(id: :regulatory_path,
                     text: "A map of the statutes, not legal advice. " \
                           "#{Safety::Jurisdiction::DISCLAIMER}",
                     kind: :shown)
      end

      # What a consent record has to contain, element by element.
      def do_consent(window)
        lines = Safety::Consent::ELEMENTS.map { |name, requirement| "#{name}: #{requirement}" }
        window.show_report("Consent — the elements checked", lines)
        Response.new(id: :consent,
                     text: "#{lines.length} element(s) checked one by one, because " \
                           "\"consent on file\" is the sentence under which elements go missing.",
                     kind: :shown)
      end

      # Which deliveries make a modified organism and which do not.
      def do_gmo(window)
        organism = Safety::Gmo::ORGANISM_DELIVERY.keys.join(", ")
        other = Safety::Gmo::NON_ORGANISM_DELIVERY.keys.join(", ")
        window.show_report("Contained use — what counts as a modified organism",
                           ["A modified organism: #{organism}",
                            "Not a modified organism: #{other}",
                            "The clinical-trial regime applies either way."])
        Response.new(id: :gmo,
                     text: "A viral vector is a modified organism; an RNP, an LNP or a gold " \
                           "particle is not. The clinical-trial regime applies either way.",
                     kind: :shown)
      end
    end
  end
end
