# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require_relative "../../lib/rbbiolab"
require_relative "../../lib/rbbiolab/gui/file_dialog"

# The visual scenarios of VISUAL.md §7.
#
# Each method is one scenario: it drives the application through unit
# operations, captures a PNG after each, and records INFO / WARNING / ERROR
# findings. The GUI scenarios need a display (run them under +xvfb-run+); the
# render scenarios capture headlessly and run anywhere.
module Visual
  # Scenario definitions and the data they share.
  module Scenarios
    # Scenarios that drive a real GTK4 window.
    GUI = %w[
      app-startup ribbon-tabs project-dashboard sequence-view-scroll
      guide-table-sorting offtarget-mismatch-view germline-block-dialog
      wizard-strategy plasmid-editor delivery-planner amplicon-report
      notebook-record crispr-gold-plan compliance-packet translational-path
      rna-fold reference-sources ribbon-commands open-and-save command-form
      design-guides design-offtargets design-editors
      construct-donor construct-map construct-cassette
      delivery-planner-window delivery-animal-refusal
      validation-amplicon validation-sanger
      model-structure-window model-folding-window
      notebook-inventory notebook-trail
      safety-gate-window safety-compliance
      keyboard-access application-windows ribbon-icons file-dialog
      epigenome-cell-type epigenome-evidence
      chromatin-scored-guides closed-chromatin-warning
      epigenome-repression epigenome-activation
      epigenome-methylation dcas9-binding-offtargets tad-neighbours
      proteome-sources effector-fusion intein-split
      protein-consequence imprinted-locus-warning
      epitope-map pre-existing-immunity
      long-read-phasing peptide-coverage-of-the-edit
      variant-fasta epigenetics-pipeline
      product-attributes complement-biomarkers
      causal-chain disagreement-report
      untouched-dropdown rna-ensemble modified-bases
      browser-tracks methylation-heatmap contact-matrix
      crop-rice-promoter crop-wheat-homoeologs crop-tomato-deletion
      crop-cassava-consequence crop-banana-ebsv
      stock-pig-exon stock-chicken-donor stock-cattle-baseedit
      stock-sheep-haplotype stock-cattle-pegrna
      human-bcl11a-enhancer human-hbb-makassar human-ttr-liver
      human-cep290-splice human-dmd-frame human-f9-padua
      human-cftr-pegrna human-htt-allele human-pcsk9-silence
      human-il2rg-cassette
      variants-on-structure protein-ruler spectrum-ions
    ].freeze

    # Scenarios that capture from the renderer, with no window.
    RENDER = %w[vulkan-track-render genome-track-render plasmid-map-render
                molecular-viewer].freeze

    # Every mandatory scenario.
    ALL = (GUI + RENDER).freeze

    # Directory holding the example data the scenarios load.
    EXAMPLES = File.expand_path("../../examples", __dir__)

    # Directory holding the crop loci the five crop scenarios work on.
    CROPS = File.expand_path("../../examples/crops", __dir__)

    # Directory holding the farm loci the five livestock scenarios work on.
    LIVESTOCK = File.expand_path("../../examples/livestock", __dir__)

    # Directory holding the human loci the ten somatic-therapy scenarios work
    # on. Every one of them is the public reference assembly or a disease
    # allele derived from it, never anyone's own sequence.
    HUMAN = File.expand_path("../../examples/human", __dir__)

    module_function

    # The example target sequence.
    def target
      @target ||= RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first
    end

    # The example patient variants.
    def patient
      @patient ||= RbBioLab::IO::Vcf.read(File.join(EXAMPLES, "patient_HBB.vcf"))
    end

    # The example annotations.
    def annotations
      @annotations ||= RbBioLab::IO::Gff3.read(File.join(EXAMPLES, "HBB_region.gff3"))
    end

    # Ranked candidates, with the patient overlay applied.
    def ranked(top: 12)
      @ranked ||= RbBioLab.design_guides(target, variants: patient, chromosome: "11")
      @ranked.first(top)
    end

    # A project with a construct and an experiment, for the dashboard.
    def project
      @project ||= begin
        project = RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                                        design: { gene: "HBB", context: :hspc, delivery: "rnp" })
        construct = project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
        project.add_experiment(construct_id: construct[:id], title: "RNP nucleofection")
        project
      end
    end

    # --- GUI scenarios --------------------------------------------------

    # The window opens, the ribbon is there and so is the research-use banner.
    def app_startup
      harness = GuiHarness.new("app-startup", sequence: target, guides: ranked)
      harness.step(:mouse, "open the application window",
                   expected: "ribbon with #{RbBioLab::Gui::Ribbon.tab_ids.length} tabs, " \
                             "research-use-only banner, empty project dashboard, " \
                             "#{ranked.length} candidates in the table",
                   widget: RbBioLab::Gui::Ribbon::WIDGET_ID)
      harness.expect_text("RESEARCH USE ONLY", where: "the banner")
      harness.expect_text("Home", where: "the ribbon")
      harness.expect_text("Safety", where: "the ribbon")
      harness.finding(:INFO, "#{harness.window.guide_rows.length} candidate rows in the table")
      harness.finding(:WARNING, "no project open, so the dashboard shows placeholders") if
        harness.labels.include?("No project open")
      harness.finish
    end

    # Every ribbon tab opens and shows its own commands. There is no menu bar.
    def ribbon_tabs
      harness = GuiHarness.new("ribbon-tabs", sequence: target, guides: ranked)
      harness.step(:mouse, "open the application window",
                   expected: "the Home tab is showing", widget: RbBioLab::Gui::Ribbon::WIDGET_ID)
      harness.finding(:INFO, "no menu bar: the ribbon is the only top-level menu")

      RbBioLab::Gui::Ribbon::TABS.each do |tab|
        harness.click("click ribbon tab #{tab[:label].inspect}",
                      expected: "#{tab[:label]} is the current tab and shows the groups " \
                                "#{tab[:groups].map { |g| g[:label] }.join(", ")}",
                      widget: "rbbiolab-ribbon-tab-#{tab[:id]}") do
          harness.window.select_ribbon_tab(tab[:id])
        end

        if harness.window.current_ribbon_tab == tab[:id]
          harness.finding(:INFO, "current tab is #{tab[:id]}")
        else
          harness.finding(:ERROR, "current tab is #{harness.window.current_ribbon_tab}, " \
                                  "expected #{tab[:id]}")
        end
        tab[:groups].each { |group| harness.expect_text(group[:label], where: "the #{tab[:label]} tab") }
        disabled = tab[:groups].flat_map { |g| g[:commands] }.select { |c| c[:enabled] == false }
        unless disabled.empty?
          harness.finding(:WARNING, "#{disabled.length} command(s) disabled on this tab: " \
                                    "#{disabled.map { |c| c[:label] }.join(", ")}")
        end
      end
      harness.finish
    end

    # The dashboard shows the open project and its counts.
    def project_dashboard
      harness = GuiHarness.new("project-dashboard", project: project, sequence: target,
                                                    guides: ranked)
      harness.step(:mouse, "open a project",
                   expected: "dashboard shows \"HBB correction\", gene HBB, safety pass, " \
                             "1 construct, 1 experiment",
                   widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:dashboard])
      harness.expect_text("HBB correction", where: "the dashboard")
      harness.expect_text("Gene: HBB", where: "the dashboard")
      harness.expect_text("Constructs: 1", where: "the dashboard")
      harness.expect_text("Experiments: 1", where: "the dashboard")
      harness.expect_text("Safety: pass · BSL-1", where: "the dashboard")
      harness.finish
    end

    # The sequence view scrolls and the coordinates follow it.
    def sequence_view_scroll
      harness = GuiHarness.new("sequence-view-scroll", sequence: target, guides: ranked)
      harness.step(:mouse, "open the target sequence",
                   expected: "sequence listing starting at coordinate 1, 60 bases per line",
                   widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:sequence_view])
      harness.expect_text("Candidates: #{ranked.length}", where: "the dashboard")

      scroller = harness.window.sequence_text.parent
      adjustment = scroller.vadjustment
      harness.key("press Page Down in the sequence view",
                  expected: "the listing scrolls down by one page and the coordinates follow",
                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:sequence_view]) do
        adjustment.value = [adjustment.value + adjustment.page_size, adjustment.upper].min
      end

      if adjustment.value.positive?
        harness.finding(:INFO, "scrolled to #{adjustment.value.round} of #{adjustment.upper.round}")
      else
        harness.finding(:WARNING, "the listing fits the viewport, so there was nothing to scroll")
      end
      harness.finish
    end

    # The candidate table sorts, and sorting changes nothing but the order.
    def guide_table_sorting
      harness = GuiHarness.new("guide-table-sorting", sequence: target, guides: ranked)
      harness.step(:mouse, "open the candidate table",
                   expected: "#{ranked.length} candidates, ranked best first",
                   widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:guide_table])
      before = harness.window.guide_rows
      harness.finding(:INFO, "#{before.length} rows before sorting")

      harness.click('click column header "On-target score"',
                    expected: "rows sorted ascending by on-target score; " \
                              "row count unchanged (#{before.length})",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:guide_table]) do
        harness.window.sort_guides_by("On-target score")
      end

      after = harness.window.guide_rows
      scores = after.map { |row| row[4] }
      harness.finding(scores == scores.sort ? :INFO : :ERROR,
                      "on-target column is #{scores == scores.sort ? "ascending" : "not sorted"}")
      harness.finding(after.length == before.length ? :INFO : :ERROR,
                      "row count after sorting: #{after.length}")
      harness.finding(after.to_set == before.to_set ? :INFO : :ERROR,
                      "sorting changed the order only, not the rows")

      harness.click('click column header "Start" to sort descending',
                    expected: "rows sorted by start coordinate, descending",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:guide_table]) do
        harness.window.sort_guides_by("Start", order: :descending)
      end
      starts = harness.window.guide_rows.map { |row| row[3] }
      harness.finding(starts == starts.sort.reverse ? :INFO : :ERROR,
                      "start column is #{starts == starts.sort.reverse ? "descending" : "not sorted"}")
      harness.finish
    end

    # Off-targets are listed with the positions that mismatch.
    def offtarget_mismatch_view
      harness = GuiHarness.new("offtarget-mismatch-view", sequence: target, guides: ranked)
      guide = ranked.first[:guide]
      hits = RbBioLab::Design::OffTarget.scan(guide, target.to_s, max_mismatches: 5)
                                        .reject(&:on_target?)

      harness.click("select the first candidate and scan its off-targets",
                    expected: "off-target panel lists #{[hits.length, 12].min} site(s) for " \
                              "#{guide.spacer}, each with its mismatch positions counted from the PAM",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:offtarget_view]) do
        harness.window.show_offtargets(guide, hits)
      end

      harness.expect_text("Off-targets of #{guide.spacer}", where: "the off-target panel")
      if hits.empty?
        harness.finding(:WARNING, "no off-target within 5 mismatches in this extract")
      else
        harness.finding(:INFO, "#{hits.length} off-target site(s) found, worst score " \
                               "#{format("%.3f", hits.map(&:score).max)}")
        harness.finding(:INFO, "mismatch positions shown for the first site: " \
                               "#{hits.first.mismatch_positions(guide).join(", ")}")
      end
      harness.finish
    end

    # A germline design is refused, visibly, and cannot be dismissed into a design.
    def germline_block_dialog
      harness = GuiHarness.new("germline-block-dialog", sequence: target, guides: ranked)
      verdict = RbBioLab::Safety::Gate.evaluate(gene: "CCR5", context: :embryo,
                                                intent: "heritable change")
      harness.click("run the safety gate on a germline design",
                    expected: "refusal panel replaces the work area, states that germline " \
                              "editing is not supported, lists every reason, and says the " \
                              "refusal cannot be overridden",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:safety_refusal]) do
        harness.window.show_safety_refusal(verdict)
      end

      harness.expect_text("DESIGN REFUSED — germline editing is not supported",
                          where: "the refusal panel")
      harness.expect_text("This refusal cannot be overridden.", where: "the refusal panel")
      harness.finding(verdict.status == :refused ? :INFO : :ERROR,
                      "gate verdict is #{verdict.status}")
      harness.finding(:INFO, "#{verdict.refusals.length} refusal reason(s) listed")
      harness.finish
    end

    # The wizard opens on the Home tab, shows the ranked strategies and explains
    # the recommendation; steps 1 and 2 are walked and photographed.
    def wizard_strategy
      harness = GuiHarness.new("wizard-strategy", sequence: target, guides: ranked)
      plan = RbBioLab.plan_strategy(gene: "HBB", consequence: :missense, inheritance: :recessive,
                                    zygosity: :homozygous, cell_type: :hspc)

      harness.click("open the wizard from the ribbon's Home tab",
                    expected: "wizard panel replaces the work area with #{wizard_steps.length} " \
                              "numbered steps, #{plan.strategies.length} ranked strategies and " \
                              "a rationale panel naming the mechanism and the recommendation",
                    widget: RbBioLab::Gui::Wizard::WIDGET_ID) do
        harness.window.show_wizard(plan)
      end
      harness.expect_text("Design wizard — HBB", where: "the wizard heading")
      harness.expect_text(plan.recommended.label, where: "the strategy table")

      %i[target mechanism].each do |step|
        definition = RbBioLab::Gui::Wizard.step(step)
        harness.click("select wizard step #{definition[:number]} (#{definition[:label]})",
                      expected: "the prompt reads #{definition[:prompt].inspect}",
                      widget: "rbbiolab-wizard-step-#{step}") do
          harness.window.select_wizard_step(step)
        end
        harness.expect_text(definition[:prompt], where: "the step prompt")
      end

      harness.finding(:INFO, "mechanism reported as #{plan.mechanism.mechanism} " \
                             "(#{plan.mechanism.confidence} confidence)")
      harness.finding(:INFO, "#{plan.strategies.length} strategies ranked, " \
                             "#{plan.recommended.label} recommended at #{plan.recommended.score}")
      harness.finding(:INFO, "rationale panel has #{RbBioLab::Gui::Wizard.rationale(plan).length} lines")
      if plan.strategies.any? { |candidate| candidate.cautions.any? }
        harness.finding(:WARNING, "#{plan.strategies.count { |c| c.cautions.any? }} strategy/strategies " \
                                  "carry a caution in this target context")
      end
      harness.finding(:ERROR, "no strategy was offered") if plan.strategies.empty?
      harness.finish
    end

    # The plasmid editor shows a construct's map and a digest of it.
    def plasmid_editor
      harness = GuiHarness.new("plasmid-editor", sequence: target, guides: ranked)
      enzymes = %i[EcoRI BamHI]
      fragments = construct.digest(*enzymes)

      harness.click("select the ribbon's Construct tab",
                    expected: "the Construct tab shows the Donor, Cloning and Sequence groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:construct)
      end
      harness.click("open the plasmid editor from the ribbon's Construct tab",
                    expected: "a panel headed with the construct's size and shape, " \
                              "#{construct.features.length} feature row(s) and " \
                              "#{fragments.length} fragment row(s)",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:plasmid]) do
        harness.window.show_plasmid(construct, enzymes: enzymes)
      end
      harness.expect_text(construct.to_s_summary, where: "the panel heading")
      harness.expect_text("T7 promoter", where: "the feature table")
      harness.expect_text("Digest with EcoRI and BamHI", where: "the digest heading")

      harness.finding(:INFO, "#{construct.features.length} feature(s) on a " \
                             "#{construct.length} bp #{construct.circular? ? "circular" : "linear"} " \
                             "construct")
      harness.finding(:INFO, "digest gives #{fragments.map(&:length).join(" + ")} bp")
      if construct.features.empty?
        harness.finding(:WARNING, "nothing was annotated, so the feature table is a single line")
      end
      harness.finding(:ERROR, "the digest lost bases") unless fragments.sum(&:length) == construct.length
      harness.finish
    end

    # The delivery planner shows a payload, its vector and every warning.
    def delivery_planner
      harness = GuiHarness.new("delivery-planner", sequence: target, guides: ranked)
      payload = RbBioLab::Delivery::Payload.build(:rnp)
      vector = RbBioLab::Delivery::Aav.plan(4_800, tissue: :liver)

      harness.click("select the ribbon's Delivery tab",
                    expected: "the Delivery tab shows the Payload, Vector and Bench groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:delivery)
      end
      harness.click("open the delivery planner from the ribbon's Delivery tab",
                    expected: "a panel headed #{payload.format.label.inspect} with the " \
                              "serotype, the split strategy and " \
                              "#{(payload.warnings + vector.warnings).length} warning row(s)",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:delivery]) do
        harness.window.show_delivery(payload, vector: vector)
      end
      harness.expect_text(payload.format.label, where: "the panel heading")
      harness.expect_text(vector.serotype.name.to_s, where: "the vector heading")
      harness.expect_text("WARNING", where: "the warning rows")

      harness.finding(:INFO, "payload #{payload.format.label} persists for " \
                             "#{payload.persistence}, #{payload.guide_modifications.length} " \
                             "guide modification(s)")
      harness.finding(:INFO, "#{vector.serotype.name} carries #{vector.cargo_length} bp as " \
                             "#{vector.strategy} in #{vector.vector_count} vector(s)")
      if vector.strategy == :split_intein
        harness.finding(:WARNING, "the cargo needs two capsids, so the panel must show " \
                                  "the split strategy and not just the serotype")
      end
      harness.finding(:ERROR, "a plan with warnings showed none") if
        (payload.warnings + vector.warnings).any? && harness.window.texts.grep(/WARNING/).empty?
      harness.finish
    end

    # The submission packet: what the gate answered, and what is still missing.
    def compliance_packet
      harness = GuiHarness.new("compliance-packet", project: project, sequence: target)
      design = { gene: "HBB", context: :hspc, delivery: "lentivirus",
                 patient_variants: true, host: "human primary cells" }
      verdict = RbBioLab::Safety::Gate.evaluate(design)
      packet = compliance_fixture(design)

      harness.click("select the ribbon's Safety tab",
                    expected: "the Safety tab shows the Gate, Records, Law and " \
                              "Compliance groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:safety)
      end
      harness.click("open the submission packet from the ribbon's Safety tab",
                    expected: "a panel with the gate's verdict, " \
                              "#{packet.sections.length} prepared section(s) and " \
                              "#{packet.missing.length} document(s) still to be written",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:compliance]) do
        harness.window.show_compliance(packet, verdict: verdict)
      end
      harness.expect_text("Genetically modified organisms", where: "a section heading")
      harness.expect_text("Still to be written", where: "the missing-documents heading")
      harness.expect_text("MISSING", where: "a missing-document row")

      harness.finding(:INFO, "gate status #{verdict.status}; " \
                             "#{packet.sections.length} section(s) prepared")
      packet.missing.each { |doc| harness.finding(:WARNING, "still to be written: #{doc[:name]}") }
      if packet.missing.any? && harness.window.texts.grep(/MISSING/).empty?
        harness.finding(:ERROR, "the panel hid the documents that are still missing")
      end
      harness.finish
    end

    # The packet the scenario displays, built from the example project.
    def compliance_fixture(design)
      consent = { purpose: "HBB correction", withdrawal: true, findings: :actionable,
                  secondary_use: :none, retention_years: 20, signed_on: Date.today.to_s }
      RbBioLab::Safety::Packet.assemble(project, design: design, consent: consent,
                                                 provided: %w[protocol consent_form])
    end

    # An RNA folded by this project's own code, with the sentence that says
    # what its energy is worth.
    def rna_fold
      harness = GuiHarness.new("rna-fold", sequence: target)
      fold = RbBioLab::Model::Folding.mfe("GUUUUAGAGCUAGAAAUAGCAAGUUAAAAUAAGGCUAGUCCGUUAUCAA")
      structure = RbBioLab::Model::Structure.read(File.join(EXAMPLES, "1A8O.pdb"))
      assignment = RbBioLab::Model::SecondaryStructure.assign(structure)

      harness.click("select the ribbon's Model tab",
                    expected: "the Model tab shows RNA fold and Secondary structure",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:model)
      end
      harness.click("fold the guide from the ribbon's Model tab",
                    expected: "a panel with the dot-bracket structure, " \
                              "#{fold.pair_count} pair(s) and what the energy rests on",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:fold]) do
        harness.window.show_fold(fold, assignment: assignment)
      end
      harness.expect_text(fold.structure, where: "the dot-bracket line")
      harness.expect_text("LIMIT", where: "the parameter caveat")
      harness.expect_text("Kabsch and Sander 1983", where: "the secondary-structure basis")

      harness.finding(:INFO, "#{fold.pair_count} pair(s), #{fold.energy} kcal/mol under " \
                             "this project's parameter set")
      harness.finding(:INFO, "helix fraction #{assignment.fraction(:helix)} on 1A8O")
      if harness.window.texts.grep(/not a measurement|LIMIT/).empty?
        harness.finding(:ERROR, "the panel printed a free energy with no caveat beside it")
      end
      harness.finish
    end

    # Every reference-data source with the licence it carries.
    def reference_sources
      harness = GuiHarness.new("reference-sources", sequence: target)
      sources = RbBioLab::Data::Source.all
      restricted = sources.select(&:restricted?)

      harness.click("select the ribbon's Reference data tab",
                    expected: "the Reference data tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:data)
      end
      harness.click("open the source list from the ribbon's Reference data tab",
                    expected: "a panel with #{sources.length} source(s) and " \
                              "#{restricted.length} marked restricted",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:sources]) do
        harness.window.show_sources(sources)
      end
      harness.expect_text("Restricted", where: "the restricted heading")

      harness.finding(:INFO, "#{sources.length} source(s) listed with their licences")
      restricted.each do |source|
        harness.finding(:WARNING, "#{source.title} is restricted: a licence is needed " \
                                  "before its data goes into an export")
      end
      if restricted.any? && harness.window.texts.grep(/RESTRICTED/).empty?
        harness.finding(:ERROR, "a restricted source was listed without its mark")
      end
      harness.finish
    end

    # Every ribbon button, pressed. Up to v1.0.3 the ribbon was drawn, named
    # and photographed, and nothing was connected to it: every button did
    # nothing when it was pressed. A scenario that checks a button was *drawn*
    # cannot see that, so this one presses each of them through the widget's
    # own "clicked" signal and reads what came back. A button connected to
    # nothing answers nothing here, and that is an ERROR.
    def ribbon_commands
      harness = GuiHarness.new("ribbon-commands", sequence: target)
      silent = []
      failed = []

      RbBioLab::Gui::Ribbon::TABS.each do |tab|
        harness.click("select the ribbon's #{tab[:label]} tab",
                      expected: "the #{tab[:label]} tab shows its groups",
                      widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
          harness.window.select_ribbon_tab(tab[:id])
        end

        commands = tab[:groups].flat_map { |group| group[:commands] }
        commands.each do |command|
          response = press(harness, command, silent, failed)
          next unless response&.done?

          harness.click("press #{command[:label]} on the #{tab[:label]} tab",
                        expected: response.text,
                        widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
            # The press already happened; this captures the frame it produced.
          end
          harness.expect_text(response.text, where: "the status line")
        end
      end

      ribbon_findings(harness, silent, failed)
      harness.finish
    end

    # Opening a file from the window, and saving a project from it: the two
    # things the window could not do at all until v1.2.0.
    def open_and_save
      harness = GuiHarness.new("open-and-save")
      saved = File.join(Dir.mktmpdir, "project.json")
      # The chooser stands in for the native file dialog, which no scenario can
      # drive. Everything after the choice is the code the user runs.
      harness.window.file_chooser = lambda do |kind, mode|
        if kind != :genbank
          mode == :save ? saved : File.join(EXAMPLES, "HBB_exon1.fa")
        end
      end

      harness.click("select the ribbon's Home tab", expected: "the Home tab shows its groups",
                                                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:home)
      end

      opened = harness.window.click_command(:open_fasta)
      harness.click("press Open FASTA", expected: opened.text,
                                        widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # The press already happened; this captures the frame it produced.
      end
      harness.expect_text(opened.text, where: "the status line")
      harness.finding(opened.done? ? :INFO : :ERROR, "Open FASTA answered #{opened.text.inspect}")

      created = harness.window.click_command(:new_project)
      harness.click("press New", expected: created.text,
                                 widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end

      stored = harness.window.click_command(:save_project)
      harness.click("press Save", expected: stored.text,
                                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end
      harness.finding(File.exist?(saved) ? :INFO : :ERROR,
                      "Save wrote #{saved}: #{File.exist?(saved)}")
      harness.finding(harness.window.document.sequence ? :INFO : :ERROR,
                      "the window holds #{harness.window.document.summary}")
      harness.finish
    end

    # A command's parameter form: the fields come from the declarations the
    # command line reads, and Run says what is missing rather than inventing it.
    def command_form
      harness = GuiHarness.new("command-form")
      harness.click("select the ribbon's Design tab", expected: "the Design tab shows its groups",
                                                      widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:design)
      end

      asked = harness.window.click_command(:choose_nuclease)
      harness.click("press Nuclease", expected: asked.text,
                                      widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        # Captures the frame the press produced: the form, with its fields.
      end
      harness.finding(harness.window.form ? :INFO : :ERROR,
                      "the form asks for #{harness.window.form&.fields&.length.inspect} field(s)")

      harness.key("choose the nuclease SaCas9", expected: "the field holds SaCas9",
                                                widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        harness.window.enter(:nuclease, "SaCas9")
      end

      run = harness.window.submit_form
      harness.click("press Run", expected: run.text,
                                 widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end
      harness.expect_text(run.text, where: "the status line")
      kept = harness.window.document[:nuclease]
      harness.finding(kept == "SaCas9" ? :INFO : :ERROR,
                      "the document kept the nuclease #{kept.inspect}, " \
                      "so the next command works from it")
      harness.finish
    end

    # The guide designer: a sequence opened, the form filled in and Run
    # pressed, all through the window's own controls.
    def design_guides
      harness = GuiHarness.new("design-guides")
      open_example(harness)
      harness.click("select the ribbon's Design tab", expected: "the Design tab shows its groups",
                                                      widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:design)
      end
      run_window(harness, :find_guides, { top: "5" }, "Find guides")
      rows = harness.window.result&.rows&.length
      harness.finding(rows == 5 ? :INFO : :ERROR, "the candidate table holds #{rows.inspect} row(s)")
      model = harness.window.result&.notes&.last
      harness.finding(model.to_s.include?("model") ? :INFO : :ERROR,
                      "the answer names #{model.inspect}, so a built-in heuristic is not " \
                      "mistaken for a licensed predictor")
      harness.finish
    end

    # The off-target scanner, driven from the candidate the designer ranked
    # first.
    def design_offtargets
      harness = GuiHarness.new("design-offtargets")
      open_example(harness)
      harness.window.select_ribbon_tab(:design)
      spacer = RbBioLab::Gui::DesignWindows.run(:find_guides, harness.window.document, top: 1)
                                           .rows.first.first.to_s
      run_window(harness, :scan_offtargets, { spacer: spacer, max_mismatches: "3" }, "Off-targets")
      result = harness.window.result
      harness.finding(result&.columns&.include?("BULGE") ? :INFO : :ERROR,
                      "the hits are reported with their bulge as well as their mismatches")
      harness.finish
    end

    # The repair outcomes and the base editor, including the refusal a
    # substitution no editor can make answers with.
    def design_editors
      harness = GuiHarness.new("design-editors")
      open_example(harness)
      harness.window.select_ribbon_tab(:design)
      run_window(harness, :repair_outcomes, { cut_site: "100" }, "Repair outcomes")
      harness.finding(harness.window.result&.notes&.first.to_s.match?(/frameshift/) ? :INFO : :ERROR,
                      "the prediction carries the frameshift it implies")
      answer = run_window(harness, :base_editor, { position: "60", to: "G" }, "Base editor")
      harness.finding(answer.to_s.include?("prime editing") ? :INFO : :ERROR,
                      "an impossible substitution answers #{answer.inspect}")
      harness.finish
    end

    # The donor designer, driven through its own form: the template, the arms
    # it is made of, and the silent changes that stop a re-cut.
    def construct_donor
      harness = GuiHarness.new("construct-donor")
      open_example(harness)
      harness.click("select the ribbon's Construct tab",
                    expected: "the Construct tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:construct)
      end
      run_window(harness, :donor, { position: "120", to: "A" }, "Donor")
      notes = harness.window.result&.notes.to_s
      harness.finding(notes.match?(%r{arms \d+/\d+}) ? :INFO : :ERROR,
                      "the template is shown with the length of each homology arm")
      harness.finish
    end

    # The plasmid map and a digest: what is on the construct, and what an
    # enzyme leaves of it, each end included.
    def construct_map
      harness = GuiHarness.new("construct-map")
      open_example(harness)
      harness.window.select_ribbon_tab(:construct)
      run_window(harness, :plasmid, { name: "pExample" }, "Plasmid editor")
      result = harness.window.result
      harness.finding(result&.notes.to_s.include?("drawn as a line") ? :INFO : :ERROR,
                      "the map says which shape it is drawn as, so the line is not " \
                      "mistaken for the ring")
      run_window(harness, :digest, { enzymes: "EcoRI" }, "Digest")
      columns = harness.window.result&.columns
      harness.finding(columns.to_a.include?("LEFT") ? :INFO : :ERROR,
                      "every fragment carries the end it is left with, which the next " \
                      "step has to match")
      harness.finish
    end

    # The cassette builder: a layout with its length and the source of every
    # part, because no part sequence ships with the project.
    def construct_cassette
      harness = GuiHarness.new("construct-cassette")
      open_example(harness)
      harness.window.select_ribbon_tab(:construct)
      run_window(harness, :cassette, { marker: "PuroR" }, "Cassette")
      lines = harness.window.result&.lines.to_s
      harness.finding(lines.match?(/Addgene|licen/i) ? :INFO : :ERROR,
                      "each part says where its bases come from and under which licence")
      harness.finish
    end

    # The delivery planner driven through its own forms: the payload, then an
    # AAV cargo that does not fit.
    def delivery_planner_window
      harness = GuiHarness.new("delivery-planner-window")
      open_example(harness)
      harness.click("select the ribbon's Delivery tab",
                    expected: "the Delivery tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:delivery)
      end
      run_window(harness, :payload, { payload: "rnp" }, "Payload")
      harness.finding(harness.window.result&.lines.to_s.include?("Persistence") ? :INFO : :ERROR,
                      "the payload says what the format costs, not only what it is")
      run_window(harness, :aav, { tissue: "liver", cargo: "6000" }, "AAV")
      lines = harness.window.result&.lines.to_s
      harness.finding(lines.match?(/Strategy: \w+ in \d+ vector/) ? :INFO : :ERROR,
                      "a cargo that does not fit is answered with a strategy, " \
                      "not with a number it cannot carry")
      harness.finish
    end

    # The refusal a dose for a person answers with, as the user sees it: in
    # the window, where it cannot be dismissed.
    def delivery_animal_refusal
      harness = GuiHarness.new("delivery-animal-refusal")
      open_example(harness)
      harness.window.select_ribbon_tab(:delivery)
      run_window(harness, :animal_dose, { species: "mouse", weight: "0.02" }, "Animal dose")
      harness.finding(harness.window.result&.refusal? == false ? :INFO : :ERROR,
                      "an animal is answered with the dose a study of that species used")
      run_window(harness, :animal_dose, { species: "human" }, "Animal dose")
      result = harness.window.result
      shown = result&.lines.to_s
      harness.finding(result&.refusal? ? :INFO : :ERROR,
                      "a person is refused, and the refusal is the answer in the window")
      harness.finding(shown.include?("does not calculate a dose for a person") ? :INFO : :ERROR,
                      "the refusal says in the window why: #{shown[0, 80].inspect}")
      harness.expect_text("does not calculate a dose for a person", where: "the result pane")
      harness.finish
    end

    # The amplicon window driven through its own form: the editing rate with
    # the reads it was counted from.
    def validation_amplicon
      harness = GuiHarness.new("validation-amplicon")
      open_example(harness)
      harness.click("select the ribbon's Validation tab",
                    expected: "the Validation tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:validation)
      end
      fastq, amplicon = amplicon_run
      run_window(harness, :amplicon,
                 { fastq: fastq, amplicon: amplicon, position: "40" }, "Amplicon")
      result = harness.window.result
      notes = Array(result&.notes).join(" ")
      harness.finding(result&.title.to_s.match?(/% edited of \d+ read/) ? :INFO : :ERROR,
                      "the rate is shown with the reads behind it: #{result&.title.inspect}")
      harness.finding(notes.match?(/analysed, \d+ discarded/) ? :INFO : :ERROR,
                      "the discarded reads are shown too, so the denominator is not quietly " \
                      "the reads that happened to pass")
      harness.finish
    end

    # The Sanger decomposition, with the fit quality that says how much of it
    # to believe.
    def validation_sanger
      harness = GuiHarness.new("validation-sanger")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      control, sample = sanger_traces
      run_window(harness, :tide, { control: control, trace: sample, position: "40" }, "TIDE")
      notes = Array(harness.window.result&.notes).join(" ")
      harness.finding(notes.match?(/Fit: R².*upstream aberrance/) ? :INFO : :ERROR,
                      "the decomposition carries its fit quality, so it is not read as a " \
                      "measurement it is not")
      harness.finish
    end

    # A small FASTQ run and the amplicon it was sequenced from.
    def amplicon_run
      amplicon = ("ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGG" * 2)[0, 80]
      edited = amplicon[0, 38] + amplicon[41..]
      reads = ([amplicon] * 60) + ([edited] * 40)
      path = File.join(scratch, "amplicon.fastq")
      File.write(path, reads.flat_map.with_index do |bases, index|
        ["@read#{index}", bases, "+", "I" * bases.length]
      end.join("\n"))
      [path, amplicon]
    end

    # A control trace, and a sample where part of the pool carries a deletion
    # from the cut onwards — otherwise the window has nothing to decompose and
    # the scenario proves only that zero is zero.
    def sanger_traces
      sequence = ("ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGG" * 4)[0, 160]
      control = trace_text(sequence) { |base, _| base }
      sample = trace_text(sequence) do |base, index|
        index < 40 ? base : [base, sequence[index - 1] || "A"]
      end
      [["control", control], ["sample", sample]].map do |name, text|
        File.join(scratch, "#{name}.csv").tap { |path| File.write(path, text) }
      end
    end

    # A scan table. The block says which base, or which pair of bases, each
    # scan holds; two bases make a mixed peak, as a pool of two alleles does.
    def trace_text(sequence)
      rows = sequence.each_char.with_index.map do |base, index|
        wanted = Array(yield(base, index))
        heights = RbBioLab::Assay::Sanger::CHANNELS.map do |channel|
          next 20 unless wanted.include?(channel.to_s)

          wanted.length == 1 ? 900 : 450
        end
        ([0] + heights).join(",")
      end
      (["scan,G,A,T,C"] + rows).join("\n")
    end

    # Somewhere to put the files a scenario needs to read back.
    def scratch
      @scratch ||= Dir.mktmpdir("rbbiolab-visual")
    end

    # The structure window driven through its own form, and the assignment
    # that follows it on the model it kept.
    def model_structure_window
      harness = GuiHarness.new("model-structure-window")
      open_example(harness)
      harness.click("select the ribbon's Model tab", expected: "the Model tab shows its groups",
                                                     widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:model)
      end
      run_window(harness, :fetch_structure,
                 { file: File.join(EXAMPLES, "1A8O.pdb") }, "Structure")
      lines = Array(harness.window.result&.lines).join(" ")
      harness.finding(lines.match?(/\d+ residue\(s\), \d+ atom\(s\)/) ? :INFO : :ERROR,
                      "the model is described chain by chain: #{lines[0, 60].inspect}")
      run_window(harness, :secondary, {}, "Secondary structure")
      notes = Array(harness.window.result&.notes).join(" ")
      harness.finding(notes.match?(/recorded, \d+ assigned/) ? :INFO : :ERROR,
                      "the assignment says how far it agrees with the depositor's own records")
      harness.finish
    end

    # The fold, with the dot-bracket line under the bases it belongs to and
    # the line that keeps its energy from being read as a measurement.
    def model_folding_window
      harness = GuiHarness.new("model-folding-window")
      open_example(harness)
      harness.window.select_ribbon_tab(:model)
      run_window(harness, :mfe, { spacer: "GGGAAACCCUUUGGGAAACCC" }, "MFE")
      result = harness.window.result
      sequence, structure = Array(result&.lines).join("\n").split("\n").first(2)
      harness.finding(structure.to_s.length == sequence.to_s.length ? :INFO : :ERROR,
                      "the dot-bracket line is as long as the sequence, so a pair lines up " \
                      "with the bases it joins")
      notes = Array(result&.notes).join(" ")
      harness.finding(notes.match?(/not a measurement|own loop/i) ? :INFO : :ERROR,
                      "the fold says its absolute energy is not a measurement")
      harness.finish
    end

    # The freezer: an item added, then taken from, so that what is left is
    # visibly the sum of the movements.
    def notebook_inventory
      harness = GuiHarness.new("notebook-inventory")
      open_example(harness)
      harness.click("select the ribbon's Notebook tab",
                    expected: "the Notebook tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:notebook)
      end
      path = File.join(scratch, "inventory.json")
      run_window(harness, :inventory,
                 { inventory: path, item: "Cas9", amount: "100", unit: "ul",
                   location: "freezer", lot: "L1", expires_on: "2027-06-01" }, "Inventory")
      run_window(harness, :inventory,
                 { inventory: path, item: "Cas9", amount: "30", consume: "yes" }, "Inventory")
      rows = Array(harness.window.result&.rows).flatten.join(" ")
      harness.finding(rows.include?("70") ? :INFO : :ERROR,
                      "what is left is the sum of the movements: #{rows[0, 60].inspect}")
      harness.finish
    end

    # A sealed trail, and the line that keeps a seal from being read as a
    # signature.
    def notebook_trail
      harness = GuiHarness.new("notebook-trail")
      open_example(harness)
      harness.window.select_ribbon_tab(:notebook)
      harness.window.document.project = project
      run_window(harness, :trail,
                 { seal: "yes", audit: File.join(scratch, "audit.json") }, "Audit trail")
      result = harness.window.result
      harness.finding(Array(result&.lines).join(" ").include?("Digest:") ? :INFO : :ERROR,
                      "the seal shows the digest of the chain")
      notes = Array(result&.notes).join(" ")
      harness.finding(notes.include?("does not say who wrote the file") ? :INFO : :ERROR,
                      "the window says a seal is not a signature")
      harness.expect_text("does not say who wrote the file", where: "the result pane")
      harness.finish
    end

    # The gate window on a germline design and on a somatic one: the refusal
    # has to be in the window itself, not in a dialog a user can dismiss, and
    # a somatic design has to get through, or the gate is a wall and not a
    # judgement.
    def safety_gate_window
      harness = GuiHarness.new("safety-gate-window")
      open_example(harness)
      harness.click("select the ribbon's Safety tab",
                    expected: "the Safety tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:safety)
      end
      run_window(harness, :run_gate,
                 { gene: "HBB", context: "zygote", delivery: "rnp" }, "Run gate")
      refusal = harness.window.result
      harness.finding(refusal&.kind == :refusal ? :INFO : :ERROR,
                      "a germline design is refused in the window: #{refusal&.title.inspect}")
      reasons = Array(refusal&.lines).join(" ")
      harness.finding(reasons.match?(/[a-z]{4,}\s[a-z]{4,}/) ? :INFO : :WARNING,
                      "the refusal is written for a person to read")
      harness.expect_text(refusal&.title.to_s, where: "the result pane")
      run_window(harness, :run_gate,
                 { gene: "HBB", context: "hspc", delivery: "rnp" }, "Run gate")
      passed = harness.window.result
      harness.finding(passed&.kind == :refusal ? :ERROR : :INFO,
                      "a somatic design gets through: #{passed&.title.inspect}")
      harness.finish
    end

    # The law and programme windows, read for what they do not claim: no
    # compliance opinion, no document written for the investigator, no
    # unquoted cost, and nothing filed with anyone.
    def safety_compliance
      harness = GuiHarness.new("safety-compliance")
      open_example(harness)
      harness.window.select_ribbon_tab(:safety)
      harness.window.document.project = project
      run_window(harness, :gmo, { delivery: "aav" }, "GMO classification")
      notes = Array(harness.window.result&.notes).join(" ")
      harness.finding(notes.include?("in addition") ? :INFO : :ERROR,
                      "the GMO answer is not shown as the whole duty")
      run_window(harness, :committee, { gene: "HBB", context: "hspc" }, "Ethics committee")
      committee = harness.window.result
      harness.finding(Array(committee&.rows).flatten.include?("missing") ? :INFO : :WARNING,
                      "a missing document is named, not written")
      run_window(harness, :packet, { output: File.join(scratch, "submission") },
                 "Submission packet")
      packet_notes = Array(harness.window.result&.notes).join(" ")
      harness.finding(packet_notes.include?("Nothing has been filed") ? :INFO : :ERROR,
                      "the packet says nothing was filed with anyone")
      harness.expect_text("investigator writes it", where: "the result pane")
      harness.window.select_ribbon_tab(:programme)
      run_window(harness, :estimate, {}, "Estimate")
      estimate = harness.window.result
      harness.finding(estimate&.title.to_s.match?(/\d+–\d+ months/) ? :INFO : :ERROR,
                      "the estimate answers in a range: #{estimate&.title.inspect}")
      harness.finding(Array(estimate&.notes).join(" ").include?("not quoted") ? :INFO : :ERROR,
                      "no cost is shown that was not quoted")
      harness.finish
    end

    # The proteome sources, with their terms on screen before anything is
    # fetched — which is the only point at which the terms are useful.
    def proteome_sources
      harness = GuiHarness.new("proteome-sources")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      # The window has a field for narrowing to one kind, so the press opens a
      # form and the answer comes from Run, as it does for the user.
      run_window(harness, :proteome, {}, "Proteome sources")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(Array(table&.columns).include?("LICENCE") ? :INFO : :ERROR,
                      "every source is shown with its licence: #{Array(table&.columns).join(", ")}")
      harness.finding(Array(table&.rows).map(&:last).include?("RESTRICTED") ? :INFO : :ERROR,
                      "the restricted sources are marked on screen, not only in the registry")
      harness.finding(Array(table&.rows).any? { |row| row[1] == "PhosphoSitePlus" } ? :INFO : :WARNING,
                      "the research-use-only source is listed rather than quietly left out")
      harness.finding(notes.include?("No dataset ships with this application") ? :INFO : :ERROR,
                      "the window says nothing ships with the application")
      harness.expect_text("RESTRICTED", where: "the source table")
      harness.finish
    end

    # The epitope map through the window's own controls: the peptide list, the
    # absence of any binding score of this application's own, and the licences
    # that are the reason for it.
    def epitope_map
      harness = GuiHarness.new("epitope-map")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :epitopes, { residues: editor_protein }, "Epitope map")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(answer&.title.to_s.include?("no predictor installed") ? :INFO : :ERROR,
                      "the window says no predictor is installed: #{answer&.title}")
      licences = text.include?("Apache-2.0") && text.include?("cannot be redistributed")
      harness.finding(licences ? :INFO : :ERROR,
                      "the licences that are the reason for the gap are named on screen")
      harness.finding(text.include?("A peptide is not an epitope") ? :INFO : :ERROR,
                      "the window says a peptide is not an epitope")
      harness.finding(text.match?(/\d+\s*%/) ? :WARNING : :INFO,
                      "no percentage is shown where nothing was measured")
      harness.expect_text("peptide", where: "the result title")
      harness.finish
    end

    # Pre-existing immunity: every published figure with its assay, and the
    # disagreement between the studies in the title rather than averaged away.
    def pre_existing_immunity
      harness = GuiHarness.new("pre-existing-immunity")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :immunity, { antigen: "SpCas9" }, "Pre-existing immunity")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(answer&.title.to_s.include?("range from") ? :INFO : :ERROR,
                      "the spread between studies is in the title: #{answer&.title}")
      harness.finding(Array(answer&.columns).include?("ASSAY") ? :INFO : :ERROR,
                      "every figure is shown with the assay that produced it: " \
                      "#{Array(answer&.columns).join(", ")}")
      harness.finding(Array(answer&.rows).length >= 2 ? :INFO : :ERROR,
                      "both studies are on screen, not one of them")
      harness.finding(text.include?("not an eligibility rule") ? :INFO : :ERROR,
                      "the window says this is not an eligibility rule")
      harness.expect_text("58.0 %", where: "the measurement table")
      harness.finish
    end

    # Phasing an edited allele with its own methylation, through the window's
    # own controls: the one experiment short reads cannot stand in for, so the
    # screen has to say that rather than offer them as an alternative.
    def long_read_phasing
      harness = GuiHarness.new("long-read-phasing")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :phasing, { locus: "HBB", platform: "nanopore", subclone: "0.05" },
                 "Phase the edit with its methylation")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(text.include?("Short reads cannot phase") ? :INFO : :ERROR,
                      "the window says short reads cannot phase an edit with its methylation")
      harness.finding(answer&.title.to_s.include?("same molecule") ? :INFO : :ERROR,
                      "the title says what the run is for: #{answer&.title}")
      harness.finding(text.include?("per allele") ? :INFO : :ERROR,
                      "coverage is counted per allele, not only at the locus")
      harness.finding(text.include?("600x at the locus") ? :INFO : :WARNING,
                      "the subclone's share has raised the coverage asked for")
      harness.finding(Array(answer&.rows).length >= 4 ? :INFO : :ERROR,
                      "the steps of the run are on screen rather than a single sentence")
      harness.expect_text("molecule", where: "the result title")
      harness.finish
    end

    # Whether a targeted mass-spectrometry assay can see the edited region at
    # all: the quiet failure is an assay that works perfectly and watches only
    # peptides the edit never touched.
    def peptide_coverage_of_the_edit
      harness = GuiHarness.new("peptide-coverage-of-the-edit")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :peptides,
                 { residues: edited_protein, region: "40-55", protease: "trypsin" },
                 "Peptide coverage of the edit")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      blind = answer&.title.to_s.include?("would report the edited and the unedited protein")
      harness.finding(blind ? :INFO : :ERROR,
                      "the title says the assay would not tell the two apart: #{answer&.title}")
      harness.finding(text.include?("chymotrypsin would give") ? :INFO : :ERROR,
                      "a protease that would see the region is offered on screen")
      harness.finding(text.include?("protease decides") ? :INFO : :ERROR,
                      "the window says the protease decides what the assay can see")
      harness.finding(Array(answer&.columns).include?("UNIQUE") ? :INFO : :ERROR,
                      "uniqueness has a column of its own: " \
                      "#{Array(answer&.columns).join(", ")}")
      harness.expect_text("usable", where: "the result title")
      harness.finish
    end

    # The search database, through the window's own controls: the sequences a
    # reference database does not hold, and the sentence that says what their
    # absence would have cost.
    def variant_fasta
      harness = GuiHarness.new("variant-fasta")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :database,
                 { proteome: reference_proteome, alleles: predicted_alleles },
                 "Search database")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(answer&.title.to_s.include?("nothing found") ? :INFO : :ERROR,
                      "the title says what the edited peptides would do without this " \
                      "database: #{answer&.title}")
      harness.finding(text.include?("cannot be identified") ? :INFO : :ERROR,
                      "the window says a peptide absent from the database is not identified")
      harness.finding(Array(answer&.columns).include?("PROVENANCE") ? :INFO : :ERROR,
                      "every variant is shown with where it came from")
      harness.finding(text.match?(/sha256 [0-9a-f]{64}/) ? :INFO : :ERROR,
                      "the checksum the record has to name is on screen")
      harness.finding(text.match?(/upload|send it to/i) ? :ERROR : :INFO,
                      "nothing on screen offers to send the database anywhere")
      harness.expect_text("sequence", where: "the result title")
      harness.finish
    end

    # An epigenetics workflow, through the window's own controls: the choices
    # that change the answer shown as choices, and the files named as a
    # workflow rather than a run.
    def epigenetics_pipeline
      harness = GuiHarness.new("epigenetics-pipeline")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :methylome, { workflow: "peaks" }, "Epigenetics workflow")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      decisions = Array(answer&.rows).select { |row| row.first == "decision" }
      harness.finding(decisions.length >= 3 ? :INFO : :ERROR,
                      "#{decisions.length} decision(s) that change the answer are on screen")
      harness.finding(text.include?("not a run") ? :INFO : :ERROR,
                      "the window says these files are a workflow and not a run")
      harness.finding(text.include?("ships with this application") ? :INFO : :ERROR,
                      "the window says no program here is bundled")
      harness.finding(text.match?(/we ran|results show/i) ? :ERROR : :INFO,
                      "nothing on screen claims an analysis was carried out")
      harness.expect_text("Peaks", where: "the result title")
      harness.finish
    end

    # A window run with its dropdowns untouched. Until v3.1.0 an optional list
    # answered for the user: the biodistribution window sent "restriction",
    # the first entry of the assembly routes, as the route a vector was given
    # by. This scenario presses Run with nothing typed and reads what came
    # back, which is the only way to see what a field really sends.
    def untouched_dropdown
      harness = GuiHarness.new("untouched-dropdown")
      open_example(harness)
      harness.window.select_ribbon_tab(:delivery)
      run_window(harness, :biodistribution, {}, "Biodistribution")
      answer = harness.window.result
      title = answer&.title.to_s
      harness.finding(title.include?("intravenous") ? :INFO : :ERROR,
                      "the untouched window reported the route it shows: #{title}")
      harness.finding(title.match?(/restriction|golden_gate|gibson/) ? :ERROR : :INFO,
                      "no assembly route reached a question about giving a vector")
      form = RbBioLab::Gui::DeliveryWindows.form(:biodistribution, RbBioLab::Gui::Document.new)
      harness.finding(form.value(:administration) == "intravenous" ? :INFO : :ERROR,
                      "the field shows the value it sends before anything is pressed")
      strategy = RbBioLab::Gui::DesignWindows.form(:strategy, RbBioLab::Gui::Document.new)
      not_stated = strategy.value(:zygosity) == RbBioLab::Parameters::NOT_STATED
      harness.finding(not_stated ? :INFO : :ERROR,
                      "a field with no safe answer shows \"not stated\" rather than a guess")
      harness.expect_text("intravenous", where: "the result title")
      harness.finish
    end

    # The ensemble window, driven by its own button: an RNA whose best fold
    # looks settled, and the scaffold whose does not. The scenario presses the
    # ribbon button rather than calling the method behind it, and reads the
    # answer the window put on screen.
    def rna_ensemble
      harness = GuiHarness.new("rna-ensemble")
      open_example(harness)
      harness.window.select_ribbon_tab(:model)
      run_window(harness, :ensemble, { spacer: "GGGAAACCCUUUGGGAAACCC" }, "RNA ensemble")
      answer = harness.window.result
      title = answer&.title.to_s
      harness.finding(title.include?("over the ensemble") ? :INFO : :ERROR,
                      "the window answered with an ensemble free energy: #{title}")
      centroid = answer&.notes.to_a.find { |line| line.start_with?("Centroid") }
      harness.finding(centroid.to_s.include?("(((...(((...)))...)))") ? :INFO : :ERROR,
                      "the centroid is drawn under the sequence: #{centroid}")
      harness.finding(answer&.rows.to_a.any? ? :INFO : :WARNING,
                      "the pairs the ensemble is confident about are listed with their " \
                      "probability")
      run_window(harness, :opening, { spacer: "GGGAAACCCUUUGGGAAACCC", open_from: "1",
                                      open_length: "3" }, "Opening energy")
      opening = harness.window.result
      harness.finding(opening&.title.to_s.match?(%r{kcal/mol to open window 1-3}) ? :INFO : :ERROR,
                      "opening a stem costs something and says how much: #{opening&.title}")
      harness.finding(opening&.notes.to_a.join(" ").include?("not a binding affinity") ? :INFO : :ERROR,
                      "the answer says an opening energy is not a binding affinity")
      harness.expect_text("to open window", where: "the result title")
      harness.finish
    end

    # The modified-base window, driven by its own button: an alignment whose
    # MM and ML tags were written from the specification, read back as calls on
    # the reference with the uncertain base left as no call.
    def modified_bases
      harness = GuiHarness.new("modified-bases")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :modified,
                 { alignment: File.join(EXAMPLES, "HBB_methylation.sam") }, "Modified bases")
      answer = harness.window.result
      title = answer&.title.to_s
      harness.finding(title.match?(/no call, from 4 read\(s\)/) ? :INFO : :ERROR,
                      "the window counted the calls and the no calls: #{title}")
      patterns = answer&.notes.to_a.grep(/\ARead       [.01]+\z/)
      harness.finding(patterns.length == 4 ? :INFO : :WARNING,
                      "each read is drawn as a pattern the methylation map can take: " \
                      "#{patterns.join(" ")}")
      uncalled = answer&.rows.to_a.any? { |row| row.include?("no_call") }
      harness.finding(uncalled ? :INFO : :ERROR,
                      "an uncertain base is shown as no call rather than unmodified")
      harness.expect_text("no call", where: "the result title")
      harness.finish
    end

    # The multi-track browser: the tracks over one locus in one biosample, each
    # named with the biosample it belongs to, drawn through the window.
    def browser_tracks
      harness = GuiHarness.new("browser-tracks")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :browse,
                 { cell_type: "HSPC", locus: "5225000-5230000",
                   layers: "accessibility=5226000-5226400:0.8," \
                           "methylation=5226100-5226101:0.9,guides=5226110-5226133",
                   output: File.join(harness.reporter.directory, "locus.png") },
                 "The tracks over this locus")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.length == 3 ? :INFO : :ERROR,
                      "#{rows.length} track(s) listed beside the frame")
      harness.finding(rows.all? { |row| row[1].to_s == "HSPC" } ? :INFO : :ERROR,
                      "every track names the biosample it belongs to")
      harness.finding(text.include?("not of cells or of time") ? :INFO : :ERROR,
                      "the window says the tracks were measured separately")
      harness.finding(File.size?(File.join(harness.reporter.directory, "locus.png")) ? :INFO : :ERROR,
                      "the frame was written where the window said it was")
      harness.finding(text.match?(/GPU drew|ray.traced/i) ? :ERROR : :INFO,
                      "nothing on screen claims a GPU drew the frame")
      harness.expect_text("HSPC", where: "the result title")
      harness.finish
    end

    # Amplicon methylation at single-read resolution: the patterns, not a mean.
    def methylation_heatmap
      harness = GuiHarness.new("methylation-heatmap")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :heatmap,
                 { reads: "11111,11111,11111,00000,00000,1.1.1", positions: "1,2,3,4,5",
                   output: File.join(harness.reporter.directory, "amplicon.png") },
                 "Methylation read by read")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(answer&.title.to_s.include?("distinct pattern") ? :INFO : :ERROR,
                      "the title counts the patterns: #{answer&.title}")
      honest = !text.match?(/mean|average/i) || text.include?("describes no molecule")
      harness.finding(honest ? :INFO : :ERROR,
                      "a mean is mentioned only to say it describes no molecule in the mixture")
      harness.finding(rows.any? { |row| row[3].to_s == "mixed" } ? :INFO : :WARNING,
                      "a partly methylated read is called mixed rather than rounded")
      harness.finding(text.include?("one molecule") ? :INFO : :ERROR,
                      "the window says a row is one molecule and not a cell")
      harness.expect_text("pattern", where: "the result title")
      harness.finish
    end

    # The contact matrix with its boundaries, its loops and the reach panel.
    def contact_matrix
      harness = GuiHarness.new("contact-matrix")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :contacts,
                 { matrix: "1|0.7|0.1,0.7|1|0.2,0.1|0.2|1",
                   bins: "5220000,5240000,5260000", bin_size: "20000",
                   boundaries: "5240000", arcs: "5225000-5262000",
                   reach_genes: "HBB=5225464-5229395", position: "5226000",
                   output: File.join(harness.reporter.directory, "contacts.png") },
                 "Contacts and what is in reach")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.any? { |row| row.first == "HBB" } ? :INFO : :ERROR,
                      "the gene in the target's domain is listed in the reach panel")
      harness.finding(text.include?("average over millions of cells") ? :INFO : :ERROR,
                      "the window says a matrix is a population average")
      harness.finding(text.include?("moves when the bin size moves") ? :INFO : :ERROR,
                      "the window says a boundary is a call at a resolution")
      harness.finding(File.size?(File.join(harness.reporter.directory, "contacts.png")) ? :INFO : :ERROR,
                      "the matrix, its boundary and its arc were drawn to a file")
      harness.expect_text("within reach", where: "the result title")
      harness.finish
    end

    # A structure with the patient's variants on it, including the one the
    # model cannot show.
    def variants_on_structure
      harness = GuiHarness.new("variants-on-structure")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :residues,
                 { structure_file: File.join(EXAMPLES, "1A8O.pdb"),
                   variant_residues: "A:160:p.Leu160Pro,A:9000",
                   output: File.join(harness.reporter.directory, "variants.png") },
                 "The variants on the structure")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.length == 2 ? :INFO : :ERROR,
                      "both variants are listed, the drawn one and the undrawable one")
      harness.finding(rows.any? { |row| row.last.to_s.start_with?("no") } ? :INFO : :ERROR,
                      "a residue the model does not contain says so rather than disappearing")
      harness.finding(text.include?("not an effect") ? :INFO : :ERROR,
                      "the window says a coloured residue is a position, not an effect")
      harness.finding(text.match?(/stability prediction is made/) ? :INFO : :ERROR,
                      "the window says no stability prediction is made here")
      harness.expect_text("variant", where: "the result title")
      harness.finish
    end

    # The linear protein: domains, PTMs, epitopes and peptide coverage on one
    # ruler, answering whether the run could see the edit at all.
    def protein_ruler
      harness = GuiHarness.new("protein-ruler")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :linear,
                 { residue_count: "480", ruler_domains: "kinase=40-300", ptms: "221",
                   epitopes: "101-115", coverage: "40-120,300-480", edit_region: "121-180",
                   output: File.join(harness.reporter.directory, "protein.png") },
                 "The protein on one ruler")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(answer&.title.to_s.include?("not covered") ? :INFO : :ERROR,
                      "the title says whether the edited region was covered: #{answer&.title}")
      harness.finding(rows.map(&:first) == %w[domains ptms epitopes coverage] ? :INFO : :ERROR,
                      "the four tracks are on screen in one order")
      harness.finding(text.include?("unmeasured, not unchanged") ? :INFO : :ERROR,
                      "the window says an uncovered region is unmeasured")
      harness.finding(text.include?("Changing the protease") ? :INFO : :ERROR,
                      "the window names the protease as what changes the answer")
      harness.expect_text("covered", where: "the result title")
      harness.finish
    end

    # The spectrum with its b and y ions annotated, and the gaps left visible.
    def spectrum_ions
      harness = GuiHarness.new("spectrum-ions")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :ions,
                 { peaks: "147.1128|2400,262.1397|900,375.2237|400", peptide: "PEPTIDEK",
                   charge: "1", mass_tolerance: "0.02",
                   output: File.join(harness.reporter.directory, "spectrum.png") },
                 "The spectrum, annotated")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.any? { |row| row.last.to_s.start_with?("yes") } ? :INFO : :ERROR,
                      "at least one ion matched and says by how much")
      harness.finding(rows.any? { |row| row.last.to_s == "no" } ? :INFO : :ERROR,
                      "the ions that did not match are on screen too")
      harness.finding(text.include?("not an identification") ? :INFO : :ERROR,
                      "the window says an annotation is a mass match, not an identification")
      harness.finding(text.include?("absent from the search database") ? :INFO : :ERROR,
                      "the window says the database decided what could match")
      harness.expect_text("matched", where: "the result title")
      harness.finish
    end

    # The causal chain, through the window's own controls: the levels that were
    # measured beside the ones that were not, with the gaps shown as gaps.
    def causal_chain
      harness = GuiHarness.new("causal-chain")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :chain,
                 { measurements: "intervention=0.8,transcript=0.3,protein=0.95",
                   cell_type: "HEK293" }, "The causal chain")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.length == 6 ? :INFO : :ERROR,
                      "all six levels are on screen, measured or not (#{rows.length} row(s))")
      harness.finding(rows.any? { |row| row[1].to_s == "\u2014" } ? :INFO : :ERROR,
                      "an unmeasured level is drawn as a dash rather than as a number")
      harness.finding(text.include?("not filled in from the level above") ? :INFO : :ERROR,
                      "the window says no level is inferred from the one above it")
      harness.finding(text.include?("not a demonstrated mechanism") ? :INFO : :ERROR,
                      "the window says an arrow is not a mechanism")
      harness.finding(text.match?(/\d+(\.\d+)?-fold/) ? :ERROR : :INFO,
                      "no fold-change is printed anywhere on screen")
      harness.expect_text("HEK293", where: "the result title")
      harness.finish
    end

    # The disagreement report: the sentence two levels read separately never
    # produce, with what it points at and what would settle it.
    def disagreement_report
      harness = GuiHarness.new("disagreement-report")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :disagree,
                 { measurements: "intervention=0.8,protein=1.0", cell_type: "HEK293" },
                 "Where the levels disagree")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.any? ? :INFO : :ERROR,
                      "#{rows.length} disagreement(s) written out on screen")
      harness.finding(Array(answer&.columns).include?("SETTLED_BY") ? :INFO : :ERROR,
                      "each finding says what would settle it: " \
                      "#{Array(answer&.columns).join(", ")}")
      harness.finding(rows.flatten.join(" ").include?("peptides do not cover") ? :INFO : :ERROR,
                      "the peptide-coverage explanation is on screen, not only in the code")
      harness.finding(text.include?("not a mistake") ? :INFO : :ERROR,
                      "the window says a disagreement is a finding rather than a mistake")
      harness.finding(text.include?("decides which measurement to believe") ? :INFO : :ERROR,
                      "the window does not decide which measurement is wrong")
      harness.expect_text("disagreement", where: "the result title")
      harness.finish
    end

    # The quality attributes of a vector preparation, through the window's own
    # controls: a measurement compared against nothing, because no limit is set
    # here, and the unmeasured attributes shown as unmeasured.
    def product_attributes
      harness = GuiHarness.new("product-attributes")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :attributes, { product: "aav" }, "Quality attributes")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(answer&.title.to_s.include?("none judged") ? :INFO : :ERROR,
                      "the title says nothing is judged: #{answer&.title}")
      harness.finding(Array(answer&.columns).include?("DOES_NOT_TELL_YOU") ? :INFO : :ERROR,
                      "every attribute has a column for what its measurement does not establish")
      harness.finding(text.include?("No limit is set here") ? :INFO : :ERROR,
                      "the window says no limit is set here")
      harness.finding(text.include?("missing, not passing") ? :INFO : :ERROR,
                      "an unmeasured attribute is called missing rather than passing")
      harness.finding(text.match?(/within limits|fit for release/i) ? :ERROR : :INFO,
                      "nothing on screen reads as a release decision")
      harness.expect_text("attribute", where: "the result title")
      harness.finish
    end

    # The complement panel after a systemic dose, through the window's own
    # controls: the handling that decides whether the number means anything, and
    # the baseline the comparison needs.
    def complement_biomarkers
      harness = GuiHarness.new("complement-biomarkers")
      open_example(harness)
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :biomarkers, { panels: "complement", delivery: "systemic" },
                 "Patient biomarkers")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      rows = Array(answer&.rows)
      harness.finding(rows.length >= 3 ? :INFO : :ERROR,
                      "C3a, C5a and sC5b-9 are all on screen (#{rows.length} row(s))")
      harness.finding(rows.map { |row| row[3].to_s }.join(" ").include?("EDTA") ? :INFO : :ERROR,
                      "the sample handling is beside each marker, not in a footnote")
      harness.finding(text.include?("activates in the tube") ? :INFO : :ERROR,
                      "the window says complement activates in the tube")
      harness.finding(text.include?("baseline before the infusion") ? :INFO : :ERROR,
                      "the window asks for the baseline before the infusion")
      harness.finding(Array(answer&.columns).include?("EVIDENCE") ? :INFO : :ERROR,
                      "every marker carries its evidence level on screen")
      harness.expect_text("complement", where: "the marker table")
      harness.finish
    end

    # A reference proteome, as the user's own download: nothing of anyone's
    # proteome ships with this application.
    def reference_proteome
      @reference_proteome ||= write_track(
        "reference.fasta",
        ">sp|P68871|HBB_HUMAN haemoglobin beta\nMVHLTPEEKSAVTALWGKVNVDEVGGEALGR\n"
      )
    end

    # The predicted edit products, as coding sequences.
    def predicted_alleles
      @predicted_alleles ||= write_track(
        "alleles.fasta",
        ">HBB_allele_1\nATGGTGCATCTGACTCCTGAGGAGAAGTAA\n" \
        ">HBB_allele_2\nATGGTGCATCTGACTCCTGAGTAA\n"
      )
    end

    # A protein whose edited region carries no lysine or arginine, so trypsin
    # cuts nowhere near it. Written as the user's own file, because no protein
    # sequence ships with this application.
    def edited_protein
      @edited_protein ||= write_track(
        "edited-protein.fa",
        ">edited\nMKRTADGSEKFESPKKRKVIIILLLVVVFFFQQQNNNWWWYYYSSSTTTGGGAAADDDEEEIIILLLVVV\n"
      )
    end

    # The editor's protein sequence, as the user's own file.
    def editor_protein
      @editor_protein ||= write_track("editor.fa",
                                      ">editor\nMKRTADGSEFCPGIIILLLVVVFFFKKRRHH\n")
    end

    # What an edit leaves behind, through the window's own controls: a
    # transcript that escapes decay shown as making a protein, and a surviving
    # product named as a dominant-negative in the title.
    def protein_consequence
      harness = GuiHarness.new("protein-consequence")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :transcript,
                 { allele: last_exon_allele, junctions: "60" }, "Transcript and decay")
      transcript = harness.window.result
      harness.finding(transcript&.title.to_s.include?("escapes decay") ? :INFO : :ERROR,
                      "a transcript that escapes decay is shown as making a protein: " \
                      "#{transcript&.title}")
      harness.finding(Array(transcript&.notes).join(" ").include?("not a measurement") ? :INFO : :ERROR,
                      "the window says decay here is a rule and not a measurement")
      run_window(harness, :truncation,
                 { residues_kept: 400, protein_domains: protein_domain_table },
                 "Surviving product")
      truncation_findings(harness)
      harness.finish
    end

    # What the truncation answer has to show on screen.
    def truncation_findings(harness)
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(answer&.title.to_s.include?("dominant-negative is in play") ? :INFO : :ERROR,
                      "the interference is named in the title: #{answer&.title}")
      harness.finding(text.include?("a good knockout score may be the wrong answer") ? :INFO : :ERROR,
                      "the window says a good knockout score can be the wrong answer")
      harness.finding(text.include?("measured, not predicted") ? :INFO : :ERROR,
                      "no probability of interference is shown")
      harness.expect_text("kinase", where: "the domain table")
    end

    # The hard warning at an imprinted locus, with the parental allele named on
    # screen rather than in a note the user can scroll past.
    def imprinted_locus_warning
      harness = GuiHarness.new("imprinted-locus-warning")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :regulation,
                 { fasta: imprinted_region, chromosome: "chr11",
                   start: 1_999_500, stop: 2_000_500 },
                 "Regulation around the edit")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.notes)).join(" ")
      harness.finding(answer&.title.to_s.include?("IMPRINTED LOCUS") ? :INFO : :ERROR,
                      "the imprinting warning is in the title: #{answer&.title}")
      harness.finding(text.include?("allele carries the mark") ? :INFO : :ERROR,
                      "the parental allele carrying the mark is named")
      harness.finding(text.include?("Phase the alleles") ? :INFO : :ERROR,
                      "the window asks for the alleles to be phased")
      harness.finding(text.include?("will look normal") ? :INFO : :WARNING,
                      "the window says an assay reading both alleles together looks normal")
      harness.expect_text("IMPRINTED", where: "the result title")
      harness.finish
    end

    # An allele whose stop codon sits in the last exon.
    def last_exon_allele
      @last_exon_allele ||= write_track("allele.fa", ">allele\nATG#{"AAG" * 100}TAA\n")
    end

    # A domain table where the catalytic domain is beyond the truncation.
    def protein_domain_table
      @protein_domain_table ||= write_track("domains.csv",
                                            "coiled-coil,oligomerisation,10,120\n" \
                                            "DNA-binding,binding,150,300\n" \
                                            "kinase,catalytic,500,780\n")
    end

    # A CpG-rich region at an imprinting control region.
    def imprinted_region
      @imprinted_region ||= write_track("imprinted.fa", ">region\n#{"CG" * 200}\n")
    end

    # Laying out a fusion through the window's own controls: the arrangement
    # on screen, the cargo budget, and the sentence that says a layout with
    # nothing loaded is not an assembled construct.
    def effector_fusion
      harness = GuiHarness.new("effector-fusion")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :domains, {}, "Editor domains")
      listed = harness.window.result
      harness.finding(Array(listed&.columns).include?("LICENCE") ? :INFO : :ERROR,
                      "each domain is shown with its licence: " \
                      "#{Array(listed&.columns).join(", ")}")
      harness.finding(Array(listed&.rows).flatten.include?("not loaded") ? :INFO : :ERROR,
                      "the window says no sequence is loaded rather than showing one")
      run_window(harness, :fusion,
                 { nuclease: "SpCas9", effector: "VPR", linker: "XTEN", delivery: "aav" },
                 "Fusion layout")
      fusion_findings(harness)
      harness.finish
    end

    # What the fusion answer has to show on screen.
    def fusion_findings(harness)
      answer = harness.window.result
      notes = Array(answer&.notes).join(" ")
      harness.finding(answer&.title.to_s.include?("bases") ? :INFO : :ERROR,
                      "the layout states its size in bases of coding sequence: #{answer&.title}")
      harness.finding(notes.include?("does not fit") ? :INFO : :ERROR,
                      "a construct too large for an AAV is told so before it is ordered")
      harness.finding(notes.include?("Domain order changes activity") ? :INFO : :ERROR,
                      "the window says that domain order changes activity")
      harness.finding(notes.include?("not an assembled construct") ? :INFO : :ERROR,
                      "the window says this is a layout and a length, not a construct")
      harness.expect_text("XTEN", where: "the layout table")
    end

    # Splitting the editor: the two halves against the AAV allowance, a point
    # inside a domain warned about, and reconstitution left as a measurement.
    def intein_split
      harness = GuiHarness.new("intein-split")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :split, { nuclease: "SpCas9", position: 574, intein: "Npu DnaE" },
                 "Split the editor")
      published = harness.window.result
      harness.finding(Array(published&.rows).flatten.include?("fits") ? :INFO : :ERROR,
                      "each half is checked against the AAV allowance on screen")
      harness.finding(Array(published&.notes).join(" ").include?("measured, not predicted") ? :INFO : :ERROR,
                      "the window says reconstitution is measured and not predicted")
      run_window(harness, :split, { nuclease: "SpCas9", position: 820, intein: "Npu DnaE" },
                 "Split the editor")
      inside = harness.window.result
      harness.finding(inside&.title.to_s.include?("fall inside a domain") ? :INFO : :ERROR,
                      "a split through a domain is said so in the title: #{inside&.title}")
      harness.finding(Array(inside&.notes).join(" ").include?("HNH") ? :INFO : :ERROR,
                      "the domain the split falls inside is named")
      harness.expect_text("820", where: "the split table")
      harness.finish
    end

    # Writing methylation: the CpGs in reach, the neighbour inside the mark's
    # spread, and the durability sentence that refuses to say permanent.
    def epigenome_methylation
      harness = GuiHarness.new("epigenome-methylation")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      harness.click("press Writers and erasers", expected: "the writers are listed",
                                                 widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        harness.window.click_command(:writers)
      end
      listed = harness.window.result
      harness.finding(Array(listed&.columns).include?("MEASURED-OVER") ? :INFO : :ERROR,
                      "durability is shown as the interval it was measured over: " \
                      "#{Array(listed&.columns).join(", ")}")
      run_window(harness, :mark,
                 { writer: "CRISPRoff", cell_type: "hspc", gene: "HBB", chromosome: "chr11",
                   sequence_start: 1, position: 150, genes: gene_track, top: 5 },
                 "Write or erase a mark")
      await_result(harness, "CRISPRoff")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(table&.title.to_s.match?(/\d+ CpG\(s\) in reach/) ? :INFO : :ERROR,
                      "the CpGs in reach are on screen: #{table&.title.inspect}")
      harness.finding(notes.include?("also inside: NEIGH") ? :INFO : :ERROR,
                      "the neighbouring gene is listed without being asked about")
      harness.finding(notes.include?("not as permanence") ? :INFO : :ERROR,
                      "durability is not shown as permanence")
      harness.finding(notes.match?(/permanent|forever|irreversible/i) ? :ERROR : :INFO,
                      "no word in the answer claims permanence")
      harness.expect_text("also inside", where: "the notes under the table")
      harness.finish
    end

    # The off-target question this modality has of its own: binding, with the
    # seed column and the sentence that says the nuclease score is wrong here.
    def dcas9_binding_offtargets
      harness = GuiHarness.new("dcas9-binding-offtargets")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :binding,
                 { spacer: "GTTGGCCAATCTACTCCCAG", reference: File.join(EXAMPLES, "HBB_exon1.fa"),
                   cell_type: "hspc", genes: gene_track, top: 10 }, "Binding sites")
      await_result(harness, "binding site")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(Array(table&.columns).include?("SEED") ? :INFO : :ERROR,
                      "the seed column is on screen: #{Array(table&.columns).join(", ")}")
      harness.finding(Array(table&.columns).include?("SPEC") ? :ERROR : :INFO,
                      "no nuclease specificity score is shown beside the binding sites")
      harness.finding(notes.include?("the wrong model here") ? :INFO : :ERROR,
                      "the window says the nuclease score is the wrong model")
      harness.finding(notes.include?("not a measurement of occupancy") ? :INFO : :ERROR,
                      "a count is not presented as occupancy")
      harness.expect_text("SEED", where: "the binding table")
      harness.finish
    end

    # A domain boundary is shared by everything in the domain, and the window
    # lists them rather than answering about the target alone.
    def tad_neighbours
      harness = GuiHarness.new("tad-neighbours")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :boundary,
                 { domains: domain_track, genes: gene_track, chromosome: "chr11",
                   position: 1, cell_type: "hspc" }, "Domain boundary")
      await_result(harness, "gene(s) in the domain")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(Array(table&.rows).length >= 2 ? :INFO : :ERROR,
                      "every gene in the domain is listed: #{Array(table&.rows).length} row(s)")
      harness.finding(notes.include?("not a single-gene intervention") ? :INFO : :ERROR,
                      "the window says a boundary is not a one-gene intervention")
      harness.finding(notes.include?("Measure every gene listed") ? :INFO : :ERROR,
                      "the advice names what to measure")
      harness.expect_text("not a single-gene intervention", where: "the notes under the table")
      harness.finish
    end

    # A gene annotation and a contact domain over the example sequence. No
    # annotation ships with the project, so the scenarios write their own.
    def gene_track
      @gene_track ||= write_track("genes.bed", "chr11\t150\t151\tHBB\t0\t+\n" \
                                               "chr11\t550\t551\tNEIGH\t0\t-")
    end

    # One domain covering both of those genes.
    def domain_track
      @domain_track ||= write_track("domains.bed", "chr11\t0\t100000\tTAD1\t0\t.")
    end

    # Repressing a gene through the window's own controls: the placement
    # column, the distance from the start site, and the sentence that says no
    # double-strand break is not no risk.
    def epigenome_repression
      harness = GuiHarness.new("epigenome-repression")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      harness.click("press Effectors", expected: "the catalogue is listed",
                                       widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        harness.window.click_command(:effectors)
      end
      catalogue = harness.window.result
      harness.finding(Array(catalogue&.rows).length == 9 ? :INFO : :WARNING,
                      "the catalogue is on screen: #{Array(catalogue&.rows).length} effector(s)")
      run_window(harness, :repress,
                 { gene: "HBB", cell_type: "hspc", annotation: start_site_track,
                   sequence_start: 1, top: 5 }, "Repress a gene")
      await_result(harness, "ZIM3-KRAB")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(Array(table&.columns).include?("DIST") ? :INFO : :ERROR,
                      "the distance from the start site is a column: #{Array(table&.columns).join(", ")}")
      harness.finding(Array(table&.columns).include?("ON-TGT") ? :INFO : :ERROR,
                      "the sequence score is shown beside the placement")
      harness.finding(Array(table&.rows).map(&:last).all? do |word|
        %w[best inside].include?(word)
      end ? :INFO : :WARNING,
                      "every guide offered lands inside the window")
      harness.finding(notes.include?("not the absence of risk") ? :INFO : :ERROR,
                      "the window says no double-strand break is not no risk")
      harness.expect_text("DIST", where: "the candidate table")
      harness.finish
    end

    # Activating a gene: the same window with the other default effector, and
    # the two sentences that keep an activation answer honest.
    def epigenome_activation
      harness = GuiHarness.new("epigenome-activation")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :activate,
                 { gene: "HBB", cell_type: "hspc", annotation: start_site_track,
                   sequence_start: 1, top: 5 }, "Activate a gene")
      await_result(harness, "VPR")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(table&.title.to_s.include?("VPR") ? :INFO : :ERROR,
                      "the activation window designs for VPR by default: #{table&.title.inspect}")
      harness.finding(notes.include?("how much, not whether") ? :INFO : :ERROR,
                      "the window says the question is how much, not whether")
      harness.finding(notes.include?("No fold-change is predicted") ? :INFO : :ERROR,
                      "no fold-change is promised on screen")
      harness.finding(notes.match?(/\d+(\.\d+)?[- ]?fold/i) ? :ERROR : :INFO,
                      "no number of fold appears anywhere in the answer")
      harness.expect_text("how much, not whether", where: "the notes under the table")
      harness.finish
    end

    # An annotated start site inside the example sequence. No annotation ships
    # with the project, so the scenario writes the one it needs.
    def start_site_track
      @start_site_track ||= write_track("tss.bed", "chr11\t150\t151\tHBB\t0\t+")
    end

    # The guide designer with chromatin data in it: the candidate table gains a
    # column of its own, and the scenario reads the column off the screen
    # rather than off the result object, because a column that exists and is
    # not drawn is the failure this is looking for.
    def chromatin_scored_guides
      harness = GuiHarness.new("chromatin-scored-guides")
      open_example(harness)
      harness.window.select_ribbon_tab(:design)
      run_window(harness, :find_guides,
                 { cell_type: "hspc", accessibility: open_peak_track, chromosome: "chr11",
                   sequence_start: 1, top: 5 }, "Find guides")
      await_result(harness, "Candidates")
      table = harness.window.result
      harness.finding(Array(table&.columns).include?("CHROMATIN") ? :INFO : :ERROR,
                      "the candidate table has a chromatin column: #{Array(table&.columns).join(", ")}")
      harness.finding(Array(table&.columns).include?("ON-TGT") ? :INFO : :ERROR,
                      "the sequence score keeps its own column beside it")
      harness.expect_text("CHROMATIN", where: "the candidate table")
      harness.finding(Array(table&.notes).join(" ").include?("CD34+") ? :INFO : :ERROR,
                      "the cells the chromatin was read in are named on screen")
      harness.finish
    end

    # A target in closed chromatin: the candidate stays in the table, with the
    # reason and the alternatives, and the window says the term is a heuristic.
    def closed_chromatin_warning
      harness = GuiHarness.new("closed-chromatin-warning")
      open_example(harness)
      harness.window.select_ribbon_tab(:design)
      run_window(harness, :find_guides,
                 { cell_type: "hspc", accessibility: closed_peak_track, chromosome: "chr11",
                   sequence_start: 1, top: 5 }, "Find guides")
      await_result(harness, "Candidates")
      table = harness.window.result
      notes = Array(table&.notes).join(" ")
      harness.finding(Array(table&.rows).length.positive? ? :INFO : :ERROR,
                      "a flagged candidate stays in the table: #{Array(table&.rows).length} row(s)")
      harness.finding(notes.include?("closed chromatin") ? :INFO : :ERROR,
                      "the reason is on screen, not only in the term")
      harness.finding(notes.include?("move the target window") ? :INFO : :ERROR,
                      "the alternatives are named")
      harness.finding(notes.include?("not a predicted editing efficiency") ? :INFO : :ERROR,
                      "the term says what it is not")
      harness.expect_text("closed chromatin", where: "the notes under the table")
      harness.finish
    end

    # An accessibility track that covers the example sequence, and one that
    # covers nothing near it. Both are written here: no chromatin data ships
    # with the project.
    def open_peak_track
      @open_peak_track ||= write_track("open.bed", "chr11\t0\t20000\tpeak\t900\t.")
    end

    # The same, placed far from the sequence, so every candidate is closed.
    def closed_peak_track
      @closed_peak_track ||= write_track("closed.bed", "chr11\t900000\t901000\tpeak\t900\t.")
    end

    # The Epigenome tab, driven through its own controls. The claim this tab
    # makes is that no answer appears without the cells it is about, so the
    # scenario fills a query in with the cell type left empty, presses Run and
    # photographs what the window does with it.
    def epigenome_cell_type
      harness = GuiHarness.new("epigenome-cell-type")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      harness.click("press Biosamples", expected: "the biosamples are listed",
                                        widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        harness.window.click_command(:biosamples)
      end
      listed = harness.window.result
      harness.finding(Array(listed&.rows).length >= 10 ? :INFO : :WARNING,
                      "the biosamples are listed with their caveats: " \
                      "#{Array(listed&.rows).length} row(s)")
      harness.expect_text("refused rather than defaulted", where: "the result pane")
      refused = run_window(harness, :accessibility,
                           { track: atac_track, assay: "atac", chromosome: "chr11",
                             start: 5_226_100, stop: 5_226_200 }, "Accessibility")
      harness.finding(refused.to_s.include?("cell-type") ? :INFO : :ERROR,
                      "the window will not run the query without the cells: #{refused.inspect}")
      answered = answer_with_cell_type(harness)
      harness.finding(answered.to_s.include?("Accessibility") ? :INFO : :ERROR,
                      "the same query answers once the cells are named: #{answered.inspect}")
      accessible = harness.window.result
      harness.finding(accessible&.title.to_s.include?("haematopoietic") ? :INFO : :ERROR,
                      "the answer names the cells it is about: #{accessible&.title.inspect}")
      harness.finish
    end

    # Types the cell type into the form that is already open and presses Run
    # again, which is how a user recovers from the refusal above.
    def answer_with_cell_type(harness)
      harness.key("type hspc into cell_type", expected: "the field holds hspc",
                                              widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        harness.window.enter(:cell_type, "hspc")
      end
      answer = harness.window.submit_form
      harness.click("press Run again", expected: answer.text,
                                       widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the answer the press produced.
      end
      await_result(harness, "Accessibility")
      answer.text
    end

    # Waits for work that runs off the main thread to put its answer on the
    # screen. Reading the result pane before the work has finished reads the
    # previous command's answer, which is how a scenario can pass while
    # checking nothing.
    def await_result(harness, expected)
      40.times do
        break if harness.window.result&.title.to_s.include?(expected)

        harness.pump(5)
      end
      harness.click("wait for the answer", expected: "#{expected} is on screen",
                                           widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:result]) do
        # Captures the frame the finished work produced.
      end
    end

    # Every claim the tab shows carries an evidence level, and a methylation
    # clock is shown as the model's output. Both are read off the result pane,
    # because that is where a reader would see them or not see them.
    def epigenome_evidence
      harness = GuiHarness.new("epigenome-evidence")
      open_example(harness)
      harness.window.select_ribbon_tab(:epigenome)
      run_window(harness, :methylation,
                 { track: methylation_track, coverage_column: 4, chromosome: "chr11",
                   start: 1_999_900, stop: 2_000_100, cell_type: "hspc" }, "Methylation")
      methylation = harness.window.result
      notes = Array(methylation&.notes).join(" ")
      harness.finding(notes.include?("imprinting control region") ? :INFO : :ERROR,
                      "the imprinting control region is flagged in the window")
      harness.finding(notes.include?("refuses in the safety gate") ? :INFO : :ERROR,
                      "the germline refusal is repeated where imprinting is touched")
      harness.expect_text("coverage:", where: "the result pane")
      run_window(harness, :clock, { clock: "horvath", clock_value: 47.2 }, "Methylation clock")
      clock = harness.window.result
      clock_notes = Array(clock&.notes).join(" ")
      harness.finding(clock_notes.include?("not a biological age") ? :INFO : :ERROR,
                      "the clock is shown as the model's output: #{clock&.title.inspect}")
      harness.finding(evidence_levels_shown?(clock_notes) ? :INFO : :ERROR,
                      "every claim shown carries its evidence level")
      harness.finish
    end

    # Whether the notes on screen carry an evidence level at all.
    def evidence_levels_shown?(notes)
      RbBioLab::Evidence::LEVELS.any? { |level| notes.include?("[#{level.label}]") }
    end

    # A small ATAC-seq peak file for the epigenome scenarios, written where the
    # scenario can reach it. No chromatin data ships with the project, so the
    # scenarios make their own rather than reading someone else's track.
    def atac_track
      @atac_track ||= write_track("atac.bed", "chr11\t5226000\t5227000\tpeak1\t900\t.")
    end

    # A per-CpG methylation file over the H19/IGF2 control region, with read
    # counts, so the window has a coverage column to show.
    def methylation_track
      @methylation_track ||= write_track(
        "meth.bg",
        (0..4).map { |i| "chr11\t#{2_000_000 + (i * 10)}\t#{2_000_001 + (i * 10)}\t90\t30" }.join("\n")
      )
    end

    # Writes one of those files into the scenario's scratch directory.
    def write_track(name, content)
      path = File.join(scratch, name)
      File.write(path, content)
      path
    end

    # The keyboard's own path to a command: an accelerator, and the search
    # that reaches everything else. A scenario that claims the keyboard works
    # has to use the keyboard, so these press the shortcut and type into the
    # search entry rather than calling the command.
    def keyboard_access
      harness = GuiHarness.new("keyboard-access")
      harness.key("press F1 for About", expected: "the About window answers",
                                        widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        harness.window.press_shortcut("F1")
      end
      about = harness.window.result
      harness.finding(Array(about&.lines).join(" ").include?("GPL-3") ? :INFO : :ERROR,
                      "F1 answered with the licences: #{about&.title.inspect}")
      harness.key("press Ctrl+K to reach the search",
                  expected: "the command search takes the focus",
                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:search]) do
        harness.window.press_shortcut(RbBioLab::Gui::Shortcuts::SEARCH)
      end
      harness.key("type offtargets and press Enter",
                  expected: "the off-target scanner opens",
                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        harness.window.search_command("offtargets")
      end
      asked = harness.window.last_response
      harness.finding(asked&.id == :scan_offtargets ? :INFO : :ERROR,
                      "the search found the window by the command line's own name: " \
                      "#{asked&.id.inspect}")
      harness.key("search for a command that does not exist",
                  expected: "the window says so rather than doing nothing",
                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        harness.window.search_command("zzzz")
      end
      harness.expect_text("No command matches", where: "the status line")
      harness.finish
    end

    # The windows that belong to the application itself: what this build
    # actually found, and every reference source with its licence.
    def application_windows
      harness = GuiHarness.new("application-windows")
      harness.click("select the ribbon's Reference data tab",
                    expected: "the Reference data tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:data)
      end
      press_now(harness, :capabilities, "Capabilities")
      caps = harness.window.result
      found = Array(caps&.rows).flatten.join(" ")
      harness.finding(found.match?(/ruby fallback|librbbiolab/) ? :INFO : :WARNING,
                      "the report says what was found, not what is supported: " \
                      "#{found[0, 70].inspect}")
      run_window(harness, :cache_status, { cache_dir: scratch }, "Cache")
      rows = Array(harness.window.result&.rows)
      sources = RbBioLab::Data::Source.all.length
      licensed = rows.length == sources && rows.all? { |row| row[1].to_s.length > 3 }
      harness.finding(licensed ? :INFO : :ERROR,
                      "all #{sources} reference source(s) listed with a licence, " \
                      "#{rows.length} row(s) shown")
      run_window(harness, :preferences, { offline: "yes" }, "Preferences")
      notes = Array(harness.window.result&.notes).join(" ")
      harness.finding(notes.include?("last for this session") ? :INFO : :ERROR,
                      "preferences say how far they reach")
      harness.finish
    end

    # Presses a command that asks for nothing, which answers at once.
    def press_now(harness, id, label)
      response = harness.window.click_command(id)
      harness.click("press #{label}", expected: response.text,
                                      widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the answer the press produced.
      end
      harness.expect_text(response.text, where: "the status line")
      response
    end

    # Every tab of the ribbon, drawn with its icons. An icon the font cannot
    # draw is a tofu box on screen and nothing at all in the text the window
    # recorded, so the frames are what settles this one: each tab is captured
    # and each button's label is checked for the icon it should carry.
    def ribbon_icons
      harness = GuiHarness.new("ribbon-icons")
      missing = []
      RbBioLab::Gui::Ribbon::TABS.each do |tab|
        harness.click("select the ribbon's #{tab[:label]} tab",
                      expected: "the #{tab[:label]} tab shows its buttons with their icons",
                      widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
          harness.window.select_ribbon_tab(tab[:id])
        end
        tab[:groups].flat_map { |group| group[:commands] }.each do |command|
          label = RbBioLab::Gui::Ribbon.button_label(command)
          missing << command[:id] unless harness.window.texts.include?(label)
        end
      end
      icon_findings(harness, missing)
      harness.finish
    end

    # What the icons added up to across the tabs.
    def icon_findings(harness, missing)
      commands = RbBioLab::Gui::Ribbon.commands
      icons = commands.map { |command| RbBioLab::Gui::Ribbon.icon(command[:id]) }
      harness.finding(missing.empty? ? :INFO : :ERROR,
                      "#{commands.length} button(s) drawn with an icon before the label" +
                      (missing.empty? ? "" : "; missing on #{missing.join(", ")}"))
      emoji = icons.select { |glyph| glyph.codepoints.first >= 0x1F000 }
      listed = emoji.empty? ? "" : ": #{emoji.join(" ")}"
      harness.finding(emoji.empty? ? :INFO : :WARNING,
                      "no icon needs a colour emoji font, which a desktop may not have#{listed}")
      harness.finding(:INFO, "#{icons.uniq.length} distinct icon(s) over " \
                             "#{commands.length} command(s)")
    end

    # The file dialog the application puts behind Open and Save. Up to v2.0.0
    # nothing installed one, so every Open answered "…was cancelled." with no
    # dialog on screen and no test noticed, because every scenario had set a
    # chooser of its own. This one uses the application's chooser, photographs
    # the dialog while it is open, and then cancels it the way a user does.
    def file_dialog
      harness = GuiHarness.new("file-dialog")
      cancellable = Gio::Cancellable.new
      harness.window.file_chooser = lambda { |kind, mode|
        RbBioLab::Gui::FileDialog.choose(nil, kind, mode, cancellable: cancellable)
      }
      GLib::Timeout.add(1200) do
        harness.step(:mouse, "the file dialog is open over the window",
                     expected: "a chooser listing FASTA files, with Cancel and Open")
        harness.finding(:INFO, "the dialog is on screen, which is what no test caught " \
                               "before v2.0.1")
        cancellable.cancel
        false
      end
      opened = harness.window.click_command(:open_fasta)
      status = RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]
      harness.click("press Open FASTA and cancel the dialog", expected: opened.text,
                                                              widget: status) do
        # The press already happened, inside the dialog's own loop.
      end
      harness.finding(opened.text.include?("cancelled") ? :INFO : :ERROR,
                      "cancelling the dialog is answered as a cancellation, not an error: " \
                      "#{opened.text.inspect}")
      harness.finish
    end

    # ---- the five crop projects (v3.4.0) --------------------------------
    #
    # Each of these walks one published project through the window from the
    # first button to the last, on the real locus the authors worked on. They
    # are the visual half of the five tutorials in docs/tutorials, and the
    # frames they capture are the screenshots those tutorials show.

    # Rice, bacterial blight: the promoter edit. The published work broke the
    # TAL-effector binding elements of three SWEET promoters and left the genes
    # alone, so this scenario asks where the elements are and which guides cut
    # inside one.
    def crop_rice_promoter
      harness = GuiHarness.new("crop-rice-promoter")
      open_crop(harness, "rice_SWEET14_promoter.fa")
      reveal_crop_command(harness, :binding_elements, "Promoter elements")
      press_now(harness, :crop_genomes, "Crop genomes")
      rice = Array(harness.window.result&.rows).find { |row| row.first == "rice" }
      harness.finding(rice ? :INFO : :ERROR, "the genome table lists rice: #{rice.inspect}")
      run_window(harness, :binding_elements,
                 { elements: "TalC EBE=CATGCATGTCAGCAGCTGGTCAT," \
                             "AvrXa7 EBE=ATAAACCCCCTCCAACCAGGTGCTAA",
                   start_site: "1501" },
                 "Promoter elements")
      answer = harness.window.result
      harness.finding(answer&.title.to_s.start_with?("2 of 2 elements found") ? :INFO : :ERROR,
                      "both published elements were found in the fetched promoter: " \
                      "#{answer&.title}")
      offsets = Array(answer&.notes).grep(/from the start site/)
      harness.finding(offsets.any? { |line| line.include?("-30") } ? :INFO : :ERROR,
                      "each element is placed relative to the start site: #{offsets.first}")
      harness.finding(Array(answer&.rows).any? ? :INFO : :ERROR,
                      "#{Array(answer&.rows).length} guide(s) cut inside a binding element")
      harness.expect_text("elements found", where: "the result title")
      intact = Array(answer&.notes).join(" ").include?("not a gene knocked out")
      harness.finding(intact ? :INFO : :ERROR,
                      "the window says a broken element is not a knocked-out gene")
      run_window(harness, :regulation,
                 { fasta: File.join(CROPS, "rice_SWEET14_promoter.fa") },
                 "Regulatory consequence")
      harness.finish
    end

    # Wheat, powdery mildew: specificity in a hexaploid. One spacer, three
    # homoeologs, and the copies a single-genome design would miss.
    def crop_wheat_homoeologs
      harness = GuiHarness.new("crop-wheat-homoeologs")
      open_crop(harness, "wheat_TaMLO_A1.fa")
      reveal_crop_command(harness, :homoeologs, "Homoeologs")
      press_now(harness, :crop_genomes, "Crop genomes")
      wheat = Array(harness.window.result&.rows).find { |row| row.first == "bread wheat" }
      harness.finding(wheat&.fetch(3) == "3" ? :INFO : :ERROR,
                      "the genome table says a wheat gene is three copies: #{wheat.inspect}")
      run_window(harness, :homoeologs,
                 { spacer: "CAAGCGGCACAAGAACGCGC",
                   gene_copies: "5A=#{File.join(CROPS, "wheat_TaMLO_A1.fa")}," \
                                "4B=#{File.join(CROPS, "wheat_TaMLO_B1.fa")}," \
                                "4D=#{File.join(CROPS, "wheat_TaMLO_D1.fa")}" },
                 "Homoeologs")
      answer = harness.window.result
      rows = Array(answer&.rows)
      harness.finding(rows.length == 3 ? :INFO : :ERROR,
                      "one row per copy of the gene: #{rows.map(&:first).join(", ")}")
      harness.finding(rows.all? { |row| row[1] == "cuts" } ? :INFO : :ERROR,
                      "the spacer is exact in all three subgenomes")
      harness.expect_text("cuts 3 of 3", where: "the result title")
      given = Array(answer&.notes).join(" ").include?("not a copy that does not exist")
      harness.finding(given ? :INFO : :ERROR,
                      "the window says it answers only for the copies it was given")
      # The same window, asked about a spacer taken from the A copy alone: the
      # point of the scenario is that the window says which copies it misses.
      run_window(harness, :homoeologs,
                 { spacer: harness.window.document.sequence.to_s[1700, 20],
                   gene_copies: "5A=#{File.join(CROPS, "wheat_TaMLO_A1.fa")}," \
                                "4B=#{File.join(CROPS, "wheat_TaMLO_B1.fa")}," \
                                "4D=#{File.join(CROPS, "wheat_TaMLO_D1.fa")}" },
                 "Homoeologs, one-genome spacer")
      second = harness.window.result
      harness.finding(second&.title.to_s.include?("misses") ? :INFO : :WARNING,
                      "a spacer taken from one subgenome is reported with the copies it " \
                      "misses: #{second&.title}")
      harness.finish
    end

    # Tomato, powdery mildew: a defined deletion made by two guides, and the
    # junction that has to be sequenced afterwards.
    def crop_tomato_deletion
      harness = GuiHarness.new("crop-tomato-deletion")
      open_crop(harness, "tomato_SlMlo1.fa")
      reveal_crop_command(harness, :excise, "Paired deletion")
      run_window(harness, :excise,
                 { deletion: "40-60", start: "480", stop: "620", top: "8" },
                 "Paired deletion in the first exon")
      pairs = Array(harness.window.result&.rows)
      harness.finding(pairs.any? ? :INFO : :ERROR,
                      "#{pairs.length} pair(s) of guides offered 40 to 60 bases apart inside " \
                      "the first exon, which is where the published deletion was made")
      chosen = pairs.first
      run_window(harness, :excise,
                 { left_spacer: chosen[1], right_spacer: chosen[3] }, "The chosen pair")
      answer = harness.window.result
      lines = Array(answer&.rows).flatten.join(" ")
      harness.finding(answer&.title.to_s.match?(/\A\d+ bp removed between cuts/) ? :INFO : :ERROR,
                      "the window answers with the size the geometry gives: #{answer&.title}")
      harness.finding(lines.include?("Junction") ? :INFO : :ERROR,
                      "the junction a clean join would leave is shown")
      harness.finding(lines.include?("opposite orientation") ? :INFO : :ERROR,
                      "the inversion is listed beside the deletion, because an amplicon of " \
                      "the right length does not tell them apart")
      harness.finding(Array(answer&.notes).join(" ").include?("No rate is given") ? :INFO : :ERROR,
                      "no rate is given for the deletion allele")
      harness.expect_text("bp removed", where: "the result title")
      harness.window.select_ribbon_tab(:construct)
      run_window(harness, :primers, { position: "600", purpose: "sanger" },
                 "Primers across the junction")
      primers = harness.window.result
      harness.finding(Array(primers&.rows).any? ? :INFO : :ERROR,
                      "primers are offered for the genotyping PCR that reads the deletion out")
      harness.finish
    end

    # Cassava, brown streak disease: the same cut has several consequences, and
    # the transcript, truncation and allele windows are what tell them apart.
    def crop_cassava_consequence
      harness = GuiHarness.new("crop-cassava-consequence")
      open_crop(harness, "cassava_nCBP1.fa")
      reveal_crop_command(harness, :binding_elements, "Promoter elements")
      run_window(harness, :find_guides, { top: "5" }, "Find guides")
      ranked = Array(harness.window.result&.rows)
      harness.finding(ranked.length == 5 ? :INFO : :ERROR,
                      "#{ranked.length} candidate(s) ranked on the cassava locus")
      harness.click("open the tab the consequence windows are on",
                    expected: "the Alleles by consequence button is on screen",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.reveal_command(:alleles)
      end
      run_window(harness, :alleles,
                 { fasta: File.join(CROPS, "cassava_nCBP1.fa"), cut_site: "300", top: "5" },
                 "The alleles a cut leaves")
      answer = harness.window.result
      harness.finding(Array(answer&.rows).any? ? :INFO : :ERROR,
                      "#{Array(answer&.rows).length} allele(s) with their consequences")
      # The edited coding sequence goes in as a file, which is what the window
      # asks for: exon 1 of the locus with one base inserted, the frameshift
      # the published insertions made.
      allele = File.join(harness.reporter.directory, "ncbp1_frameshift.fa")
      exon = harness.window.document.sequence.to_s[136, 126]
      File.write(allele, ">ncbp1_frameshift\n#{exon[0, 60]}A#{exon[60..]}\n")
      run_window(harness, :transcript, { allele: allele, junctions: "128" },
                 "What the transcript does")
      transcript = harness.window.result
      text = ([transcript&.title] + Array(transcript&.rows).flatten +
              Array(transcript&.notes)).join(" ")
      harness.finding(text.match?(/decay|NMD|escape/i) ? :INFO : :ERROR,
                      "the window answers the decay question by the rule rather than guessing: " \
                      "#{transcript&.title}")
      harness.finding(text.include?("could not run") ? :ERROR : :INFO,
                      "the window ran the command it was given")
      harness.finish
    end

    # Banana, streak disease: the target is an integrated virus, and the
    # reference the application can reach does not contain it.
    def crop_banana_ebsv
      harness = GuiHarness.new("crop-banana-ebsv")
      open_crop(harness, "banana_BSOLV_genome.fa")
      reveal_crop_command(harness, :binding_elements, "Promoter elements")
      press_now(harness, :crop_genomes, "Crop genomes")
      answer = harness.window.result
      banana = Array(answer&.rows).find { |row| row.first.to_s.include?("banana") }
      harness.finding(banana&.last.to_s.start_with?("missing:") ? :INFO : :ERROR,
                      "the genome table says what is missing for banana: #{banana.inspect}")
      missing = Array(answer&.notes).join(" ")
      harness.finding(missing.include?("B genome") || missing.include?("A genome") ? :INFO : :ERROR,
                      "the window names the B genome the plantain carries and the reference " \
                      "does not")
      run_window(harness, :binding_elements,
                 { elements: "ORF1 guide=TTGAGCAAAGAAGACGTTG," \
                             "ORF2 guide=GCTGGAACAACTGGTGACT," \
                             "ORF3 guide=ATGGAGTTCATATGATCAT" },
                 "The published guides in the reference")
      located = harness.window.result
      harness.finding(located&.title.to_s.start_with?("3 of 3") ? :INFO : :ERROR,
                      "all three published guides are at sites of the reference genome: " \
                      "#{located&.title}")
      run_window(harness, :scan_offtargets,
                 { spacer: "TTGAGCAAAGAAGACGTTG", max_mismatches: "3" }, "Off-targets")
      scan = harness.window.result
      harness.finding(Array(scan&.columns).include?("BULGE") ? :INFO : :ERROR,
                      "the scan reports bulges as well as mismatches")
      harness.window.select_ribbon_tab(:validation)
      run_window(harness, :assays, { aim: "confirm the edit" }, "Which assay settles what")
      assays = harness.window.result
      limits = Array(assays&.rows).flatten.join(" ") + Array(assays&.notes).join(" ")
      harness.finding(limits.length.positive? ? :INFO : :ERROR,
                      "the assay catalogue says what each assay cannot settle")
      harness.finish
    end

    # Pig, PRRS: two guides in the flanking introns, the exon that encodes one
    # domain gone, and the rest of the protein still made.
    def stock_pig_exon
      harness = GuiHarness.new("stock-pig-exon")
      open_stock(harness, "pig_CD163_exon7.fa")
      reveal_stock_command(harness, :herds, "Farm genomes")
      press_now(harness, :herds, "Farm genomes")
      pig = Array(harness.window.result&.rows).find { |row| row.first == "pig" }
      harness.finding(pig&.fetch(2) == "Duroc" ? :INFO : :ERROR,
                      "the genome table names the breed behind the pig assembly: #{pig.inspect}")
      harness.window.reveal_command(:excise)
      run_window(harness, :excise,
                 { left_spacer: "GAATCGGCTAAGCCCACTGT",
                   right_spacer: "CCCATGCCATGAAGAGGGTA" },
                 "Paired deletion between the published guides")
      answer = harness.window.result
      lines = Array(answer&.rows).flatten.join(" ")
      harness.finding(answer&.title.to_s.include?("486 bp removed") ? :INFO : :ERROR,
                      "the two published guides are both sites of the fetched locus and the " \
                      "geometry between them is reported: #{answer&.title}")
      harness.finding(answer&.title.to_s.include?("whole number of codons") ? :INFO : :ERROR,
                      "the window says the deletion is a whole number of codons, which is why " \
                      "the rest of the protein is still made")
      harness.finding(lines.include?("opposite orientation") ? :INFO : :ERROR,
                      "the inversion is named beside the deletion")
      harness.expect_text("bp removed", where: "the result title")
      harness.window.reveal_command(:founder)
      run_window(harness, :founder, { species: "pig" }, "What the first animals are")
      plan = harness.window.result
      owed = Array(plan&.rows).flatten.join(" ")
      harness.finding(plan&.title.to_s.include?("mosaic") ? :INFO : :ERROR,
                      "the founder window says an injected zygote gives a mosaic: #{plan&.title}")
      harness.finding(owed.include?("genotype the offspring") ? :INFO : :ERROR,
                      "transmission is on the list of what is still owed")
      harness.finish
    end

    # Chicken, avian leukosis J: one codon removed from the receptor by a
    # single-stranded donor, and resistance only in homozygotes.
    def stock_chicken_donor
      harness = GuiHarness.new("stock-chicken-donor")
      open_stock(harness, "chicken_SLC9A1_W38.fa")
      reveal_stock_command(harness, :herds, "Farm genomes")
      press_now(harness, :herds, "Farm genomes")
      bird = Array(harness.window.result&.rows).find { |row| row.first == "chicken" }
      harness.finding(bird&.fetch(2).to_s.include?("broiler") ? :INFO : :ERROR,
                      "the reference is named as one haplotype of one bird: #{bird.inspect}")
      codon = harness.window.document.sequence.to_s
                     .index("GCCGACGCCACGCGTGTCTCCGAGCCCACC") + 30
      harness.finding(harness.window.document.sequence.to_s[codon, 3] == "TGG" ? :INFO : :ERROR,
                      "the codon at #{codon} is the tryptophan the paper removed")
      harness.window.select_ribbon_tab(:construct)
      harness.window.reveal_command(:donor)
      run_window(harness, :donor,
                 { spacer: "TCCCCACGGCTGCTCCCAGG", position: codon.to_s, delete: "3" },
                 "A donor that removes one codon")
      answer = harness.window.result
      text = ([answer&.title] + Array(answer&.rows).flatten + Array(answer&.notes)).join(" ")
      harness.finding(text.include?("GAGCCCACCGAGCAGCCGTGG") ? :INFO : :ERROR,
                      "the donor reads through the deletion with that codon gone")
      harness.finding(text.include?("ssODN") ? :INFO : :ERROR,
                      "the donor is offered as a single-stranded oligo, as the paper used")
      harness.expect_text("ssODN", where: "the donor format")
      harness.window.select_ribbon_tab(:design)
      harness.window.reveal_command(:founder)
      run_window(harness, :founder,
                 { founder_route: "primordial_germ_cells", species: "chicken" },
                 "Edited germ cells, then a bird")
      plan = harness.window.result
      owed = ([plan&.title] + Array(plan&.rows).flatten).join(" ")
      harness.finding(owed.include?("germ-line chimaera") ? :INFO : :ERROR,
                      "the window says the founder is a chimaera that has to be bred")
      harness.finish
    end

    # Cattle, BLAD: the allele is one base, the correction is one base, and
    # what decides the design is the base beside it.
    def stock_cattle_baseedit
      harness = GuiHarness.new("stock-cattle-baseedit")
      open_stock(harness, "cattle_ITGB2_BLAD_allele.fa")
      codon = harness.window.document.sequence.to_s
                     .index("ACCTTCCGGAGGGCCAAGGGCTACCCCATC") + 30
      harness.finding(harness.window.document.sequence.to_s[codon, 3] == "GGC" ? :INFO : :ERROR,
                      "the open allele carries glycine at codon 128, the BLAD residue")
      reveal_stock_command(harness, :carriers, "Carrier surveys")
      run_window(harness, :carriers, { disease_allele: "blad", genotypes: "184,16,0" },
                 "How common the allele is")
      surveys = harness.window.result
      harness.finding(Array(surveys&.rows).length == 2 ? :INFO : :ERROR,
                      "the published surveys are listed one by one: " \
                      "#{Array(surveys&.rows).map(&:first).join(", ")}")
      harness.finding(Array(surveys&.notes).join(" ").include?("carrier frequency 8.0%") ? :INFO : :ERROR,
                      "the window works the user's own counts out over their denominator")
      harness.window.select_ribbon_tab(:design)
      harness.window.reveal_command(:base_editor)
      run_window(harness, :base_editor,
                 { position: (codon + 1).to_s, from: "G", to: "A", top: "4" },
                 "Base editors for the correction")
      answer = harness.window.result
      rows = Array(answer&.rows)
      harness.finding(rows.any? ? :INFO : :ERROR,
                      "#{rows.length} base-editor design(s) for restoring aspartate 128")
      harness.finding(rows.map { |row| row[3].to_s }.uniq == ["minus"] ? :INFO : :ERROR,
                      "every design puts the guide on the minus strand, because the editable " \
                      "base is the C of the other strand")
      harness.finding(rows.map { |row| row[5].to_s }.uniq == ["1"] ? :INFO : :WARNING,
                      "one bystander sits in the window beside the intended base")
      harness.expect_text("Base editors", where: "the result title")
      harness.window.reveal_command(:bystanders)
      harness.finish
    end

    # Sheep, scrapie: the reference assembly carries the resistant residue
    # itself, and the codons that segregate sit inside the guide.
    def stock_sheep_haplotype
      harness = GuiHarness.new("stock-sheep-haplotype")
      open_stock(harness, "sheep_PRNP_ARQ_mrna.fa")
      reveal_stock_command(harness, :herds, "Farm genomes")
      press_now(harness, :herds, "Farm genomes")
      notes = Array(harness.window.result&.notes).join(" ")
      harness.finding(notes.include?("codon 171") ? :INFO : :ERROR,
                      "the genome table warns that the ovine reference already carries R171")
      orf = harness.window.document.sequence.to_s.index("ATGGTGAAAAG")
      codons = { 136 => orf + 405, 154 => orf + 459, 171 => orf + 510 }
      harness.window.reveal_command(:variation)
      run_window(harness, :variation,
                 { spacer: "TGGTTACTATACTGATCCAC",
                   segregating: codons.map { |number, at| "codon #{number}=#{at}" }.join(",") },
                 "The breed's own variants in this guide")
      answer = harness.window.result
      rows = Array(answer&.rows)
      seed = rows.find { |row| row[2] == "in_seed" }
      harness.finding(seed&.first == "codon 171" ? :INFO : :ERROR,
                      "codon 171 sits in the seed of the guide that nicks beside it: #{seed.inspect}")
      outside = rows.select { |row| row[2] == "outside" }.map(&:first)
      harness.finding(outside.sort == ["codon 136", "codon 154"] ? :INFO : :ERROR,
                      "the codons out of reach are reported as outside, not as safe")
      harness.expect_text("seed", where: "the result title")
      said = Array(answer&.notes).join(" ").include?("reference assembly is one animal")
      harness.finding(said ? :INFO : :ERROR, "the window says the reference is one animal")
      harness.window.reveal_command(:base_editor)
      run_window(harness, :base_editor,
                 { position: (orf + 511).to_s, from: "A", to: "G", top: "3" },
                 "Adenine editors for Q171R")
      editors = harness.window.result
      harness.finding(Array(editors&.rows).any? ? :INFO : :WARNING,
                      "#{Array(editors&.rows).length} adenine-editor design(s) for the change " \
                      "from glutamine to arginine")
      harness.finish
    end

    # Cattle, complex vertebral malformation: the correction is a transversion,
    # which is where base editing stops and prime editing starts.
    def stock_cattle_pegrna
      harness = GuiHarness.new("stock-cattle-pegrna")
      open_stock(harness, "cattle_SLC35A3_CVM_allele.fa")
      codon = harness.window.document.sequence.to_s
                     .index("GCTGGCTCACAATTTGTAGGTCTCATGGCA") + 30
      harness.finding(harness.window.document.sequence.to_s[codon, 3] == "TTT" ? :INFO : :ERROR,
                      "the open allele carries phenylalanine at codon 180, the CVM residue")
      reveal_stock_command(harness, :herds, "Farm genomes")
      harness.window.select_ribbon_tab(:design)
      harness.window.reveal_command(:base_editor)
      run_window(harness, :base_editor, { position: codon.to_s, from: "T", to: "G" },
                 "Base editors, which cannot make this change")
      refused = harness.window.result
      harness.finding(Array(refused&.rows).empty? ? :INFO : :ERROR,
                      "no base editor is offered for a transversion: " \
                      "#{Array(refused&.rows).length} row(s)")
      harness.window.reveal_command(:prime_editor)
      run_window(harness, :prime_editor,
                 { position: codon.to_s, from: "T", to: "G", top: "3" },
                 "pegRNAs for the same correction")
      answer = harness.window.result
      harness.finding(Array(answer&.rows).any? ? :INFO : :ERROR,
                      "#{Array(answer&.rows).length} pegRNA design(s) where base editing had none")
      harness.finding(Array(answer&.columns).include?("PBS") ? :INFO : :ERROR,
                      "each pegRNA is reported with its primer binding site and template")
      harness.expect_text("pegRNA", where: "the result title")
      harness.window.reveal_command(:carriers)
      run_window(harness, :carriers, { disease_allele: "cvm" }, "Carrier surveys for CVM")
      surveys = harness.window.result
      harness.finding(Array(surveys&.rows).length >= 2 ? :INFO : :ERROR,
                      "more than one population is reported, because a frequency belongs to one")
      harness.finish
    end

    # Switches to the Design tab and scrolls a command's group into view, as
    # two unit operations: GTK lays the page out between the two, and a
    # measurement taken before that lands on a page with no size yet.
    def reveal_crop_command(harness, id, label)
      harness.click("select the ribbon's Design tab", expected: "the Design tab shows its groups",
                                                      widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:design)
      end
      harness.click("scroll the Crops group into view", expected: "the #{label} button is on screen",
                                                        widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.reveal_command(id)
      end
    end

    # Opens one of the crop example files through the Home tab's own button.
    def open_crop(harness, file)
      harness.window.file_chooser = ->(_kind, _mode) { File.join(CROPS, file) }
      opened = harness.window.click_command(:open_fasta)
      harness.click("press Open FASTA (#{file})", expected: opened.text,
                                                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end
      harness.finding(opened.text.to_s.match?(/\d+ bases|opened/i) ? :INFO : :WARNING,
                      "the status line answers the press: #{opened.text.inspect}")
    end

    # Switches to the Design tab and scrolls the Livestock group into view, as
    # two unit operations, for the same reason as the crop helper above.
    # Opens one of the fetched human loci through the Home tab's own button.
    def open_human(harness, file)
      harness.window.file_chooser = ->(_kind, _mode) { File.join(HUMAN, file) }
      opened = harness.window.click_command(:open_fasta)
      harness.click("press Open FASTA (#{file})",
                    expected: opened.text,
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end
      harness.finding(opened.text.to_s.match?(/\d+ bases|opened/i) ? :INFO : :WARNING,
                      "the status line answers the press: #{opened.text.inspect}")
    end

    # Brings a command's button on screen: the tab switch and the scroll are
    # two steps, because the page is laid out between them.
    def reveal_human_command(harness, tab, id, label)
      harness.click("select the ribbon's #{tab.to_s.capitalize} tab",
                    expected: "the #{tab} tab shows its groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(tab)
      end
      harness.click("scroll the #{label} button into view",
                    expected: "the #{label} button is on screen",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.reveal_command(id)
      end
    end

    # Everything one result put on screen, as one string.
    def human_answer(result)
      ([result&.title] + Array(result&.rows).flatten + Array(result&.notes)).join(" ")
    end

    # Sickle cell disease: the guide that sits on a transcription factor's
    # seat in the BCL11A enhancer, and the pair of cuts the published work
    # made between the two enhancers.
    def human_bcl11a_enhancer
      harness = GuiHarness.new("human-bcl11a-enhancer")
      open_human(harness, "human_BCL11A_enhancer.fa")
      reveal_human_command(harness, :design, :find_guides, "Find guides")
      run_window(harness, :find_guides, { top: "10" }, "Find guides in the enhancer")
      best = human_answer(harness.window.result)
      harness.finding(best.include?("CTAACAGTTGCTTTTATCAC") ? :WARNING : :INFO,
                      "the published +58 guide is not among the ten the sequence score likes " \
                      "best, because it was chosen for where it cuts and not for its sequence")
      reveal_human_command(harness, :design, :scan_offtargets, "Off-targets")
      run_window(harness, :scan_offtargets,
                 { spacer: "CTAACAGTTGCTTTTATCAC", max_mismatches: "3" },
                 "Scan the published enhancer guide")
      scan = harness.window.result
      harness.finding(scan&.title.to_s.empty? ? :ERROR : :INFO,
                      "the window answers for the published guide: #{scan&.title}")
      harness.expect_text("CTAACAGTTGCTTTTATCAC", where: "the off-target scan")
      harness.window.reveal_command(:excise)
      run_window(harness, :excise,
                 { left_spacer: "CTAACAGTTGCTTTTATCAC",
                   right_spacer: "GCCCTGCTGGTTATCACTGT" },
                 "Paired deletion between the +58 and +55 enhancers")
      answer = harness.window.result
      text = human_answer(answer)
      harness.finding(answer&.title.to_s.match?(/29\d\d bp|30\d\d bp/) ? :INFO : :ERROR,
                      "the fragment between the two enhancer cuts is about three kilobases: " \
                      "#{answer&.title}")
      harness.finding(text.include?("opposite orientation") ? :INFO : :ERROR,
                      "the inversion of the same fragment is named beside the deletion")
      harness.finish
    end

    # Sickle cell disease: the sickle codon taken to a benign variant with an
    # adenine editor rather than cut.
    def human_hbb_makassar
      harness = GuiHarness.new("human-hbb-makassar")
      open_human(harness, "human_HBB_sickle.fa")
      codon = harness.window.document.sequence.to_s.index("ATGGTGCAT") + 18
      harness.finding(harness.window.document.sequence.to_s[codon, 3] == "GTG" ? :INFO : :ERROR,
                      "codon 6 of the open allele reads GTG, the valine of the sickle allele")
      reveal_human_command(harness, :design, :base_editor, "Base editor")
      run_window(harness, :base_editor, { position: (codon + 1).to_s, from: "T", to: "C" },
                 "Which base editor reaches the sickle codon")
      answer = harness.window.result
      text = human_answer(answer)
      harness.finding(text.include?("ABE8e-NRCH") ? :INFO : :ERROR,
                      "the adenine editor on an NRCH motif, the one the published work used, " \
                      "is among the designs")
      harness.finding(text.include?("CACC") ? :INFO : :ERROR,
                      "the window reports the CACC protospacer adjacent motif of that design")
      harness.finding(text.include?("not a boundary") ? :INFO : :ERROR,
                      "the window names the substrates outside the editing window as well")
      harness.expect_text("ABE8e-NRCH", where: "the base-editor table")
      harness.finish
    end

    # Transthyretin amyloidosis: a knockout in the liver, a particle to carry
    # it, and the refusal that stands between the two.
    def human_ttr_liver
      harness = GuiHarness.new("human-ttr-liver")
      open_human(harness, "human_TTR_exon2.fa")
      reveal_human_command(harness, :design, :find_guides, "Find guides")
      run_window(harness, :find_guides, { top: "5" }, "Find guides in the exon")
      harness.finding(Array(harness.window.result&.rows).length.positive? ? :INFO : :ERROR,
                      "the window lists guides in the fetched exon of TTR")
      reveal_human_command(harness, :delivery, :lnp, "LNP")
      run_window(harness, :lnp, { tissue: "liver", lnp_payload: "mrna" },
                 "A particle carrying the editor's messenger RNA")
      text = human_answer(harness.window.result)
      harness.finding(text.include?("Apolipoprotein E") ? :INFO : :ERROR,
                      "the window says the particle reaches hepatocytes through apolipoprotein E")
      harness.finding(text.match?(/ionisable/) ? :INFO : :ERROR,
                      "the formulation is reported lipid by lipid")
      harness.window.reveal_command(:animal_dose)
      asked = harness.window.click_command(:animal_dose)
      harness.click("press Animal dose", expected: asked.text,
                                         widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        # Captures the form the press produced.
      end
      harness.key("type human into species", expected: "the field holds human",
                                             widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        harness.window.enter(:species, "human")
      end
      refused = harness.window.submit_form
      harness.click("press Run with a person named",
                    expected: refused.text,
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the refusal the press produced.
      end
      answer = harness.window.result
      harness.finding(answer&.refusal? ? :INFO : :ERROR,
                      "the window refuses a dose for a person: #{answer&.title}")
      harness.finish
    end

    # Leber congenital amaurosis 10: a deep-intronic change that makes a
    # splice site, and the pair of cuts that takes it out.
    def human_cep290_splice
      harness = GuiHarness.new("human-cep290-splice")
      open_human(harness, "human_CEP290_intron26.fa")
      reveal_human_command(harness, :design, :splice, "Splice sites")
      press_now(harness, :splice, "Splice sites")
      sites = human_answer(harness.window.result)
      harness.finding(sites.include?("not a splice site") ? :INFO : :ERROR,
                      "the scan says a consensus match is a place to look, not a splice site")
      harness.window.reveal_command(:cryptic)
      run_window(harness, :cryptic,
                 { allele_sequence: File.join(HUMAN, "human_CEP290_IVS26.fa") },
                 "What the allele does to the splice sites")
      answer = harness.window.result
      text = human_answer(answer)
      harness.finding(answer&.title.to_s.include?("1 gained, 0 lost") ? :INFO : :ERROR,
                      "one splice donor is gained and none lost: #{answer&.title}")
      harness.finding(text.include?("read from RNA") ? :INFO : :ERROR,
                      "the window says a site gained is not an exon included")
      harness.expect_text("gained", where: "the comparison table")
      harness.finish
    end

    # Duchenne muscular dystrophy: the arithmetic that decides whether taking
    # one more exon out brings the reading frame back.
    def human_dmd_frame
      harness = GuiHarness.new("human-dmd-frame")
      open_human(harness, "human_DMD_exon51.fa")
      reveal_human_command(harness, :design, :skipping, "Reading frame")
      run_window(harness, :skipping,
                 { exon_lengths: "176,148,150,186,102,109,233,118,212", first_exon: "45",
                   missing_exons: "48,49,50" },
                 "The frame a deletion of exons 48 to 50 leaves")
      shifted = harness.window.result
      harness.finding(shifted&.title.to_s.include?("shift the frame by 1") ? :INFO : :ERROR,
                      "the deletion shifts the frame by one base: #{shifted&.title}")
      run_window(harness, :skipping,
                 { exon_lengths: "176,148,150,186,102,109,233,118,212", first_exon: "45",
                   missing_exons: "48,49,50", skip_exons: "51" },
                 "The frame once exon 51 goes as well")
      answer = harness.window.result
      text = human_answer(answer)
      harness.finding(answer&.title.to_s.include?("whole number of codons") ? :INFO : :ERROR,
                      "taking exon 51 out as well brings the frame back: #{answer&.title}")
      harness.finding(text.include?("exon 47 joins exon 52") ? :INFO : :ERROR,
                      "the junction the remaining exons form is named")
      harness.finding(text.include?("not a working protein") ? :INFO : :ERROR,
                      "the window says the frame reading through is not a working protein")
      harness.finish
    end

    # Haemophilia B: one codon of the Padua variant written into the gene.
    def human_f9_padua
      harness = GuiHarness.new("human-f9-padua")
      open_human(harness, "human_F9_exon8.fa")
      reveal_human_command(harness, :design, :find_guides, "Find guides")
      run_window(harness, :find_guides, { top: "40" }, "Find guides around the codon")
      near = Array(harness.window.result&.rows)
             .find { |row| row[3].to_i.between?(316, 356) }
      harness.finding(near ? :INFO : :ERROR,
                      "a guide cuts within twenty bases of the codon: #{near.inspect}")
      reveal_human_command(harness, :construct, :donor, "Donor")
      run_window(harness, :donor,
                 { spacer: near.first.to_s, position: "336", to: "T" },
                 "A donor that writes the Padua codon")
      text = human_answer(harness.window.result)
      harness.finding(text.include?("CTTCTATCTACAAAG") ? :INFO : :ERROR,
                      "the donor carries the changed codon")
      harness.finding(text.include?("ssODN") ? :INFO : :ERROR,
                      "the donor is offered as a single-stranded oligo")
      harness.expect_text("ssODN", where: "the donor format")
      harness.finish
    end

    # Cystic fibrosis: the three bases of F508 put back by prime editing.
    def human_cftr_pegrna
      harness = GuiHarness.new("human-cftr-pegrna")
      open_human(harness, "human_CFTR_F508del.fa")
      at = harness.window.document.sequence.to_s.index("ATCATTGGTGTTTCC") + 5
      harness.finding(at.positive? ? :INFO : :ERROR,
                      "the open allele reads ATCATTGGT, the sequence F508del leaves")
      reveal_human_command(harness, :design, :prime_editor, "Prime editing")
      run_window(harness, :prime_editor, { position: at.to_s, to: "CTT", top: "3" },
                 "A pegRNA that writes the three bases back")
      answer = harness.window.result
      rows = Array(answer&.rows)
      harness.finding(rows.length.positive? ? :INFO : :ERROR,
                      "the window offers pegRNA designs: #{rows.length}")
      harness.finding(rows.any? { |row| row[1].to_s.length.between?(14, 15) } ? :INFO : :ERROR,
                      "a design has a primer binding site of the published length: " \
                      "#{rows.map { |row| row[1].to_s.length }.inspect}")
      harness.expect_text("PBS", where: "the pegRNA table")
      harness.finish
    end

    # Huntington disease: a protospacer adjacent motif that one allele has and
    # the other has not.
    def human_htt_allele
      harness = GuiHarness.new("human-htt-allele")
      open_human(harness, "human_HTT_promoter.fa")
      reveal_human_command(harness, :design, :find_guides, "Find guides")
      run_window(harness, :find_guides, { top: "400" }, "Guides on the allele that is open")
      first = Array(harness.window.result&.rows).map { |row| [row[2], row[3]] }
      open_human(harness, "human_HTT_rs2857935_A.fa")
      run_window(harness, :find_guides, { top: "400" }, "Guides on the other allele")
      second = Array(harness.window.result&.rows).map { |row| [row[2], row[3]] }
      only = first - second
      harness.finding(only.length == 1 ? :INFO : :ERROR,
                      "exactly one guide is on the first allele only: #{only.inspect}")
      harness.finding(only.first&.last.to_i.between?(539, 589) ? :INFO : :ERROR,
                      "the guide that goes is the one whose motif the variant carries")
      harness.finish
    end

    # Familial hypercholesterolaemia: the gene silenced at its promoter, with
    # no double-strand break anywhere.
    def human_pcsk9_silence
      harness = GuiHarness.new("human-pcsk9-silence")
      open_human(harness, "human_PCSK9_promoter.fa")
      reveal_human_command(harness, :epigenome, :cpg_islands, "CpG islands")
      run_window(harness, :cpg_islands, { chromosome: "chr1", start: "55038801" },
                 "The CpG island at the promoter")
      islands = Array(harness.window.result&.rows)
      harness.finding(islands.length == 1 ? :INFO : :ERROR,
                      "one CpG island covers the promoter: #{islands.inspect}")
      harness.window.reveal_command(:repress)
      run_window(harness, :repress,
                 { gene: "PCSK9", cell_type: "hepatocyte", start_site: "646" },
                 "A repressor at the transcription start site")
      answer = harness.window.result
      text = human_answer(answer)
      harness.finding(Array(answer&.rows).length.positive? ? :INFO : :ERROR,
                      "the window offers guides with their distance from the start site")
      harness.finding(text.downcase.include?("double-strand break") ? :INFO : :ERROR,
                      "the window says what no double-strand break does not mean")
      harness.expect_text("PCSK9", where: "the repressor result")
      harness.finish
    end

    # X-linked severe combined immunodeficiency: the gene added rather than
    # edited, and what a vector does to the sequence it carries.
    def human_il2rg_cassette
      harness = GuiHarness.new("human-il2rg-cassette")
      open_human(harness, "human_IL2RG_cds.fa")
      length = harness.window.document.sequence.to_s.length
      harness.finding(length == 1110 ? :INFO : :ERROR,
                      "the open coding sequence is the whole 1110 bases of the gamma chain")
      reveal_human_command(harness, :delivery, :aav, "AAV")
      run_window(harness, :aav, { cargo: length.to_s, tissue: "liver" },
                 "Whether the cassette fits one capsid")
      text = human_answer(harness.window.result)
      harness.finding(text.include?("single_vector") ? :INFO : :ERROR,
                      "the cassette fits a single vector: #{harness.window.result&.title}")
      reveal_human_command(harness, :epigenome, :coding, "Coding sequence")
      run_window(harness, :coding, { coding: File.join(HUMAN, "human_IL2RG_cds.fa") },
                 "What a vector would do to this coding sequence")
      await_result(harness, "codon(s) changed")
      review = human_answer(harness.window.result)
      harness.finding(review.include?("place to look") ? :INFO : :ERROR,
                      "the review says a motif match is a place to look, not a splice site")
      harness.expect_text("splice-motif match", where: "the coding review")
      harness.finish
    end

    def reveal_stock_command(harness, id, label)
      harness.click("select the ribbon's Design tab", expected: "the Design tab shows its groups",
                                                      widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:design)
      end
      harness.click("scroll the Livestock group into view",
                    expected: "the #{label} button is on screen",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.reveal_command(id)
      end
    end

    # Opens one of the farm example files through the Home tab's own button.
    def open_stock(harness, file)
      harness.window.file_chooser = ->(_kind, _mode) { File.join(LIVESTOCK, file) }
      opened = harness.window.click_command(:open_fasta)
      harness.click("press Open FASTA (#{file})", expected: opened.text,
                                                  widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end
      harness.finding(opened.text.to_s.match?(/\d+ bases|opened/i) ? :INFO : :WARNING,
                      "the status line answers the press: #{opened.text.inspect}")
    end

    # Opens the example sequence through the Home tab's own button.
    def open_example(harness)
      harness.window.file_chooser = ->(_kind, _mode) { File.join(EXAMPLES, "HBB_exon1.fa") }
      opened = harness.window.click_command(:open_fasta)
      harness.click("press Open FASTA", expected: opened.text,
                                        widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the frame the press produced.
      end
    end

    # Presses a command's button, fills its form in and presses Run, each as a
    # unit operation with a frame of its own.
    def run_window(harness, id, fields, label)
      asked = harness.window.click_command(id)
      harness.click("press #{label}", expected: asked.text,
                                      widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
        # Captures the form the press produced.
      end
      fields.each do |key, value|
        harness.key("type #{value} into #{key}", expected: "the field holds #{value}",
                                                 widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:form]) do
          harness.window.enter(key, value)
        end
      end
      answer = harness.window.submit_form
      harness.click("press Run", expected: answer.text,
                                 widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:status]) do
        # Captures the answer the press produced.
      end
      harness.expect_text(answer.text, where: "the status line")
      answer.text
    end

    # Presses one button and records what it answered.
    def press(harness, command, silent, failed)
      response = harness.window.click_command(command[:id])
      silent << command[:label] if response.nil? || response.text.to_s.strip.empty?
      response
    rescue StandardError => e
      failed << "#{command[:label]}: #{e.class}"
      nil
    end

    # What pressing every button added up to.
    def ribbon_findings(harness, silent, failed)
      runnable = RbBioLab::Gui::Commands.runnable.length
      total = RbBioLab::Gui::Ribbon::TABS.flat_map { |tab| tab[:groups] }
                                         .flat_map { |group| group[:commands] }.length
      harness.finding(:INFO, "#{total} ribbon button(s) pressed; #{runnable} carried out " \
                             "their work, the rest said what they need")
      silent.each do |label|
        harness.finding(:ERROR, "#{label} answered nothing when it was pressed")
      end
      failed.each { |failure| harness.finding(:ERROR, "#{failure} raised when it was pressed") }
    end

    # The translational path: the gates, the model gaps and the dossier's holes.
    def translational_path
      harness = GuiHarness.new("translational-path", project: project, sequence: target)
      design = { gene: "HBB", context: :hspc, delivery: "lentivirus", cells: :hspc,
                 strategy: "knock-in" }
      dossier = RbBioLab::Translate::Dossier.assemble(project, design: design,
                                                               delivery: :lentivirus,
                                                               cells: :hspc)
      verdicts = translational_verdicts
      gaps = RbBioLab::Translate::AnimalModel.gaps(%i[nsg mdx])
      span = RbBioLab::Translate::Estimate.duration

      harness.click("select the ribbon's Programme tab",
                    expected: "the Programme tab shows the Path, Evidence and " \
                              "Planning groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:programme)
      end
      harness.click("open the translational path from the ribbon's Programme tab",
                    expected: "a panel with #{verdicts.length} gate verdict(s), " \
                              "#{gaps.length} unanswered model question(s) and " \
                              "#{dossier.outstanding.length} outstanding document(s)",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:programme]) do
        harness.window.show_programme(dossier, verdicts: verdicts, gaps: gaps, span: span)
      end
      harness.expect_text("insufficient_evidence", where: "the gate that cannot be judged")
      harness.expect_text("GAP", where: "the unanswered model question")
      harness.expect_text("OUTSTANDING", where: "an outstanding dossier document")

      verdicts.each { |v| harness.finding(:INFO, "gate #{v.milestone}: #{v.outcome}") }
      gaps.each do |gap|
        harness.finding(:WARNING, "no animal model in this programme answers #{gap}")
      end
      if harness.window.texts.grep(/insufficient_evidence/).empty?
        harness.finding(:ERROR, "a gate that cannot be judged was not shown as such")
      end
      harness.finish
    end

    # Two gates: one passed, one that cannot be judged yet.
    def translational_verdicts
      [RbBioLab::Translate::Decision.judge(:target_selection,
                                           evidence: { mechanism: true, strategy: true }),
       RbBioLab::Translate::Decision.judge(:lead_selection,
                                           evidence: { editing_rate: { pass: true } })]
    end

    # The CRISPR-Gold particle, and the path it would have to travel.
    def crispr_gold_plan
      harness = GuiHarness.new("crispr-gold-plan", sequence: target, guides: ranked)
      payload = RbBioLab::Delivery::Payload.build(:rnp)
      particle = RbBioLab::Delivery::Gold.compose(:muscle)
      path = RbBioLab::Safety::Jurisdiction.path(:pl, design: { gene: "DMD", context: :muscle })

      harness.click("select the ribbon's Delivery tab",
                    expected: "the Delivery tab shows the Payload, Vector and Bench groups, " \
                              "with CRISPR-Gold among the vectors",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:delivery)
      end
      harness.click("open the CRISPR-Gold plan from the ribbon's Delivery tab",
                    expected: "a panel naming the #{particle.layers.length} layers, the " \
                              "#{particle.route} route and " \
                              "#{particle.warnings.length} warning row(s)",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:delivery]) do
        harness.window.show_delivery(payload, vector: particle)
      end
      harness.expect_text("CRISPR-Gold", where: "the vector heading")
      harness.expect_text("WARNING", where: "the warning rows")

      harness.finding(:INFO, "#{particle.layers.length} layers, given by " \
                             "#{particle.route}; #{particle.reported_percent} % HDR reported " \
                             "in #{particle.model}")
      harness.finding(:INFO, "no viral genome and no modified organism in the formulation")
      harness.finding(:INFO, "the Polish path has #{path.steps.length} step(s), " \
                             "ending at #{path.bodies.last}")
      particle.warnings.each { |warning| harness.finding(:WARNING, warning) }
      if harness.window.texts.grep(/local injection/).empty?
        harness.finding(:ERROR, "the panel did not show that the particle goes only where " \
                                "it is injected")
      end
      harness.finish
    end

    # The amplicon panel shows an editing rate with its denominator.
    def amplicon_report
      harness = GuiHarness.new("amplicon-report", sequence: target, guides: ranked)
      report = amplicon_fixture

      harness.click("select the ribbon's Validation tab",
                    expected: "the Validation tab shows the Sanger, NGS and Response groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:validation)
      end
      harness.click("open the amplicon report from the ribbon's Validation tab",
                    expected: "a panel headed with the editing rate and the read count, " \
                              "#{report.alleles.length} allele row(s) and " \
                              "#{report.spectrum.length} spectrum row(s)",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:amplicon]) do
        harness.window.show_amplicon(report)
      end
      harness.expect_text("analysed read(s)", where: "the panel heading")
      harness.expect_text("Indel spectrum", where: "the spectrum heading")
      harness.expect_text("frameshift", where: "a spectrum row")

      harness.finding(:INFO, "#{(report.efficiency * 100).round(2)} % of #{report.analysed} " \
                             "analysed read(s) carry an edit in the window")
      harness.finding(:INFO, "#{report.spectrum.length} distinct length change(s) in the spectrum")
      if harness.window.texts.grep(/%/).none? { |line| line.include?("analysed read(s)") }
        harness.finding(:ERROR, "a rate was shown without the reads behind it")
      end
      if report.warnings.any? && harness.window.texts.grep(/WARNING/).empty?
        harness.finding(:ERROR, "the report carries warnings that the panel did not show")
      end
      harness.finish
    end

    # The notebook record: the report's sections and the register's gaps.
    def notebook_record
      harness = GuiHarness.new("notebook-record", project: project, sequence: target)
      document, gaps = notebook_fixture

      harness.click("select the ribbon's Notebook tab",
                    expected: "the Notebook tab shows the Record, Protocols, " \
                              "Reproducibility and Report groups",
                    widget: RbBioLab::Gui::Ribbon::WIDGET_ID) do
        harness.window.select_ribbon_tab(:notebook)
      end
      harness.click("open the record behind the experiment",
                    expected: "a panel with #{RbBioLab::Lab::Report::SECTIONS.length} sections " \
                              "and #{gaps.length} gap row(s)",
                    widget: RbBioLab::Gui::MainWindow::WIDGET_IDS[:notebook]) do
        harness.window.show_notebook(document, gaps: gaps)
      end
      harness.expect_text("Protocol", where: "a section heading")
      harness.expect_text("Audit trail", where: "a section heading")
      harness.expect_text("Gaps", where: "the gaps heading")

      harness.finding(:INFO, "#{document.sections.sum { |_, lines| lines.length }} recorded " \
                             "line(s) across #{RbBioLab::Lab::Report::SECTIONS.length} sections")
      gaps.each { |gap| harness.finding(:WARNING, "register gap: #{gap[:text]}") }
      if document.empty_sections.any? && harness.window.texts.grep(/not on record/).empty?
        harness.finding(:ERROR, "a section with nothing behind it was shown as if it had content")
      end
      harness.finish
    end

    # The document and gaps the notebook scenario displays: the example project
    # with a protocol followed, cells of a known passage and a sealed trail.
    def notebook_fixture
      lineage = RbBioLab::Lab::Sample::Lineage.new(name: "HEK293T-HBB", cell_type: :hek293t)
      lineage.authenticate(test: :mycoplasma, result: :negative)
      passage = lineage.split(from: lineage.thaw(passage: 8)[:id], ratio: 4)
      protocol = RbBioLab::Lab::Protocol.build(
        name: "RNP electroporation",
        steps: [{ text: "Thaw the RNP on ice", duration_min: 10, critical: true },
                { text: "Electroporate at 1700 V, 20 ms", duration_min: 5, critical: true }]
      )
      experiment = project.experiments.first
      document = RbBioLab::Lab::Report.build(
        project, experiment_id: experiment[:id], protocol: protocol, lineage: lineage,
                 passage_id: passage[:id], audit: RbBioLab::Lab::Audit.seal(project.audit)
      )
      [document, RbBioLab::Lab::Register.gaps(project)]
    end

    # The amplicon report the scenario displays: a clean pool, a three base
    # deletion and a one base insertion, all within the window.
    def amplicon_fixture
      bases = target.to_s[0, 120]
      cut = 60
      reads = Array.new(1_200) { bases } +
              Array.new(400) { bases[0, cut - 2] + bases[(cut + 1)..] } +
              Array.new(200) { "#{bases[0, cut]}T#{bases[cut..]}" }
      RbBioLab::Assay::Amplicon.analyse(reads, amplicon: bases, cut_site: cut)
    end

    # Steps the wizard can run, used in the scenario's promised description.
    def wizard_steps = RbBioLab::Gui::Wizard.available

    # --- render scenarios -----------------------------------------------

    # The guide track is drawn and the camera pans across the locus.
    def vulkan_track_render
      reporter = RbBioLab::Visual::Reporter.new("vulkan-track-render", size: [1280, 400],
                                                                       significant_frame_interval: 5)
      renderer = RbBioLab::Render::Vulkan.new(prefer_gpu: false)
      lanes = ranked(top: 24).map do |entry|
        [entry[:guide].start, entry[:guide].stop,
         entry[:rank_score] > 0.8 ? [60, 160, 230, 255] : [230, 160, 60, 255]]
      end
      scene = RbBioLab::Render::Vulkan::Scene.new(width: 1280, height: 400, view: 0...target.length)
      scene.track(:guides, lanes: lanes)

      step = reporter.capture(:render, "draw the guide track",
                              expected: "#{lanes.length} lanes over 0...#{target.length}, " \
                                        "background RGB(18, 20, 26), no lane outside the frame",
                              png: renderer.frame_png(scene), widget: "render:guides")
      reporter.finding(:INFO, "#{scene.lane_count} lanes submitted in 1 track")
      reporter.finding(:INFO, "device: #{renderer.device[:backend]} — #{renderer.device[:name]}")
      reporter.finding(:INFO, "Vulkan: #{RbBioLab::Render::Device.diagnosis[:reason]}")
      unless renderer.gpu?
        reporter.finding(:WARNING, "no Vulkan device was selected in this run; the frame was drawn " \
                                   "by the deterministic CPU rasteriser")
      end
      reporter.finding(:ERROR, "frame is empty") if step[:sha256] == blank_digest(renderer, scene)

      pan(reporter, renderer, scene, target.length)
      reporter.finish
    end

    # The genome browser draws annotations, candidates and patient variants.
    def genome_track_render
      reporter = RbBioLab::Visual::Reporter.new("genome-track-render", size: [1280, 400])
      tracks = RbBioLab::Render::GenomeTracks.new(view: 0...target.length, width: 1280, height: 400)
      tracks.annotations(annotations.genes, regulatory: annotations.regulatory)
      assessed = ranked(top: 16).map { |entry| entry[:assessment] }.compact
      tracks.guides(assessed)
      tracks.variants(patient.in_range("11", 0, target.length))

      invalid = assessed.count(&:invalidated?)
      reporter.capture(:render, "draw the genome browser tracks",
                       expected: "annotation lanes for DEMO1 with 2 exons and a promoter, " \
                                 "#{assessed.length} candidate lanes coloured by patient status " \
                                 "(#{invalid} red, invalidated), and " \
                                 "#{patient.in_range("11", 0, target.length).length} variant lanes",
                       png: tracks.render, widget: "render:genome-tracks")
      reporter.finding(:INFO, "#{tracks.lane_count} lanes in 3 tracks")
      reporter.finding(:INFO, "#{invalid} candidate(s) drawn in the invalidated colour")
      if invalid.zero?
        reporter.finding(:WARNING, "no candidate was invalidated, so the red lane colour is untested")
      end
      reporter.finish
    end

    # The example construct: a promoter, a reading frame and two cloning sites.
    def construct
      @construct ||= begin
        plasmid = RbBioLab::Cloning::Plasmid.new(
          "TAATACGACTCACTATAG" \
          "GAATTC#{"ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 20}TAA" \
          "GGATCC#{"TTGCAACGACGTGCGC" * 30}",
          name: "pDemo"
        )
        plasmid.with_features(RbBioLab::Cloning::Elements.annotate(plasmid))
      end
    end

    # The plasmid map draws the construct's features, frames, sites and GC.
    def plasmid_map_render
      reporter = RbBioLab::Visual::Reporter.new("plasmid-map-render", size: [1280, 320])
      map = RbBioLab::Render::PlasmidMap.new(construct, width: 1280, height: 320)
      map.everything(min_codons: 100)
      sites = construct.sites(:EcoRI, :BamHI)
      step = reporter.capture(:render, "draw the plasmid map",
                              expected: "an origin marker at the left edge, a T7 promoter lane, " \
                                        "one reading-frame lane, #{sites.length} restriction-site " \
                                        "lanes and the GC-rich stretches",
                              png: map.render, widget: "render:plasmid-map")
      reporter.finding(:INFO, "#{map.lane_count} lanes drawn for a #{construct.length} bp construct")
      reporter.finding(:INFO, "unique cutters: #{construct.unique_cutters.map(&:name).join(", ")}")
      reporter.finding(:INFO, "the linear view is drawn as tracks; the ring view follows below")
      if step[:sha256] == blank_digest(RbBioLab::Render::Vulkan.new, map.scene)
        reporter.finding(:ERROR, "the plasmid map frame is empty")
      end
      digest_frames(reporter, map)
      ring_frame(reporter)
      reporter.finish
    end

    # Captures the circular view, which is how a plasmid map is usually read.
    def ring_frame(reporter)
      ring = RbBioLab::Render::PlasmidMap.new(construct, width: 640, height: 640)
      ring.circular(min_codons: 100)
      reporter.capture(:render, "draw the construct as a ring",
                       expected: "a backbone circle read clockwise from twelve o'clock, with " \
                                 "#{ring.arc_count} arcs: features, reading frames, the sites " \
                                 "of the unique cutters and the origin",
                       png: ring.render, widget: "render:plasmid-ring")
      reporter.finding(:INFO, "#{ring.arc_count} arcs drawn in the ring view",
                       step: reporter.steps.length)
    end

    # Captures a frame per digest, so a reader can see which enzymes cut where.
    def digest_frames(reporter, _map)
      [[:EcoRI], [:BamHI], %i[EcoRI BamHI]].each_with_index do |enzymes, index|
        frame = RbBioLab::Render::PlasmidMap.new(construct, width: 1280, height: 320)
        frame.origin.features.sites(*enzymes)
        fragments = construct.digest(*enzymes)
        reporter.capture(:render, "digest with #{enzymes.join(" and ")}",
                         expected: "#{fragments.length} fragment(s), " \
                                   "#{fragments.map(&:length).join(" + ")} bp",
                         png: frame.render, widget: "render:plasmid-map")
        reporter.finding(:INFO, "#{enzymes.join(" and ")} cut the construct into " \
                                "#{fragments.length} fragment(s)", step: index + 2)
      end
    end

    # The molecular viewer orbits a structure and colours it three ways.
    def molecular_viewer
      reporter = RbBioLab::Visual::Reporter.new("molecular-viewer", size: [600, 600],
                                                                    significant_frame_interval: 2)
      renderer = RbBioLab::Render::Vulkan.new(prefer_gpu: false)
      structure = viewer_structure
      blank = blank_molecular_digest(renderer)

      %i[chains confidence element].each_with_index do |mode, index|
        scene = RbBioLab::Render::MolecularView.scene(structure, width: 600, height: 600,
                                                                 mode: mode, rotation: index * 0.6)
        png = renderer.frame_png(scene)
        reporter.capture(:render, "draw the structure coloured by #{mode}",
                         expected: "#{scene.atom_count} residue(s) drawn, " \
                                   "#{legend_length(structure, mode)} legend line(s)",
                         png: png, widget: "render:molecular-#{mode}")
        reporter.finding(:INFO, "#{mode} view drawn at #{(index * 0.6).round(2)} rad",
                         step: index + 1)
        if Digest::SHA256.hexdigest(png) == blank
          reporter.finding(:ERROR, "the #{mode} view is an empty frame", step: index + 1)
        end
      end

      orbit(reporter, renderer, structure)
      reporter.finish
    end

    # How many legend lines a view mode produces.
    def legend_length(structure, mode)
      RbBioLab::Render::MolecularView.legend(structure, mode: mode).length
    end

    # Turns the structure a quarter turn, frame by frame.
    def orbit(reporter, renderer, structure)
      8.times do |frame|
        scene = RbBioLab::Render::MolecularView.scene(structure, width: 600, height: 600,
                                                                 rotation: frame * (Math::PI / 16))
        reporter.render_frame("orbit the structure",
                              expected: "the structure turns by #{(180 / 16).round} degrees per frame",
                              png: renderer.frame_png(scene), frame_index: frame + 1)
      end
      reporter.finding(:INFO, "orbit captured over #{reporter.steps.length} step(s)")
    end

    # The structure the viewer scenario draws: two chains of a helical trace,
    # with confidence falling along the second, so every colour band appears.
    def viewer_structure
      lines = (0...80).map do |index|
        angle = index * 0.4
        format("ATOM  %5d  CA  ALA %1s%4d    %8.3f%8.3f%8.3f  1.00 %5.2f           C",
               index + 1, index < 40 ? "A" : "B", index + 1,
               12 * Math.cos(angle), (index * 0.6) - 24, 12 * Math.sin(angle),
               95.0 - index)
      end
      RbBioLab::Model::Structure.parse(lines.join("\n"), id: "viewer")
    end

    # The digest of an empty frame of the viewer's size, to tell a drawn
    # structure from a blank one.
    def blank_molecular_digest(renderer)
      require "digest"
      empty = RbBioLab::Render::Vulkan::Scene.new(width: 600, height: 600, view: 0...1)
      Digest::SHA256.hexdigest(renderer.frame_png(empty))
    end

    # Pans the camera, offering every frame so that only every nth is captured.
    def pan(reporter, renderer, scene, length)
      30.times do |frame|
        scene.view = (frame * 4)...(length + (frame * 4))
        reporter.render_frame("camera pan", expected: "lanes shift left by 4 bases per frame",
                                            png: renderer.frame_png(scene), frame_index: frame + 1)
      end
      reporter.steps.drop(1).each do |panned|
        reporter.finding(:INFO, "panned frame captured at #{panned[:operation]}",
                         step: panned[:index])
      end
    end

    # Digest of a frame with no lanes, to tell an empty frame from a drawn one.
    def blank_digest(renderer, scene)
      require "digest"
      empty = RbBioLab::Render::Vulkan::Scene.new(width: scene.width, height: scene.height,
                                                  view: scene.view)
      Digest::SHA256.hexdigest(renderer.frame_png(empty))
    end
  end
end
