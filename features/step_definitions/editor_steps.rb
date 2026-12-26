# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Before do
  @sequence = RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first
end

When("I plan base edits for the example locus at position {int} changing {string} to {string}") \
do |position, from, to|
  @position = position
  @base_plans = RbBioLab::Design::BaseEditor.plan(@sequence, position: position, from: from, to: to)
end

Then("every plan puts position {int} inside the editor's window") do |position|
  expect(@base_plans).not_to be_empty
  @base_plans.each do |plan|
    window = RbBioLab::Design::BaseEditor.window_positions(plan.guide, plan.editor)
    expect(window).to include(position)
  end
end

Then("every plan lists the other editable bases in that window") do
  @base_plans.each do |plan|
    expect(plan.bystanders.map(&:position)).not_to include(@position)
    expect(plan.notes.join(" ")).to match(/bystander|clean single edit/)
  end
end

Then("no base editor is offered") do
  expect(@base_plans).to be_empty
end

Then("the command line sends me to prime editing instead") do
  run_cli("editors", "--fasta", File.join(EXAMPLES, "HBB_exon1.fa"),
          "--position", @position.to_s, "--to", "T")
  expect(status).to eq(1)
  expect(cli_errors).to include("rbbiolab pegrna")
end

When("I design pegRNAs that change position {int} of the example locus to {string}") do |position, to|
  @position = position
  @peg_plans = RbBioLab::Design::PrimeEditor.design(
    @sequence, edit: RbBioLab::Design::PrimeEditor.substitution(position: position, to: to), top: 4
  )
end

Then("the reverse transcriptase template spells the edited sequence after the nick") do
  expect(@peg_plans).not_to be_empty
  edited = @sequence.to_s.dup.tap { |text| text[@position] = "T" }

  @peg_plans.each do |plan|
    strand = if plan.guide.strand == :plus
               edited
             else
               RbBioLab::Sequence.new(edited).reverse_complement.to_s
             end
    nick = plan.guide.strand == :plus ? plan.nick : @sequence.length - plan.nick
    templated = RbBioLab::Sequence.new(plan.rt_template).reverse_complement.to_s
    expect(templated).to eq(strand[nick, templated.length])
  end
end

Then("the primer binding site anneals to the bases before the nick") do
  @peg_plans.each do |plan|
    reference = if plan.guide.strand == :plus
                  @sequence.to_s
                else
                  RbBioLab::Sequence.new(@sequence.to_s).reverse_complement.to_s
                end
    nick = plan.guide.strand == :plus ? plan.nick : @sequence.length - plan.nick
    annealed = RbBioLab::Sequence.new(plan.pbs).reverse_complement.to_s
    expect(annealed).to eq(reference[nick - plan.pbs.length, plan.pbs.length])
  end
end

Then("a nicking guide is offered with its distance") do
  nick = @peg_plans.first.pe3
  expect(nick).not_to be_nil
  expect(nick.distance).to be_positive
end

When("I predict the repair outcomes at cut site {int} of the example locus") do |cut|
  @prediction = RbBioLab::Design::RepairOutcome.predict(@sequence, cut_site: cut)
end

Then("the predicted products are ranked by frequency") do
  frequencies = @prediction.outcomes.map(&:frequency)
  expect(frequencies).to eq(frequencies.sort.reverse)
end

Then("the frameshift probability is between {int} and {int}") do |low, high|
  expect(@prediction.frameshift_probability).to be_between(low, high)
end

Then("the prediction says it is a heuristic to be confirmed by sequencing") do
  expect(@prediction.notes.join(" ")).to include("amplicon sequencing")
end

When("I place {string} guides against a TSS at position {int} of the example locus") do |effector, tss|
  @effector = RbBioLab::Design::Modulator[effector]
  @modulation = RbBioLab::Design::Modulator.plan(@sequence, tss: tss, effector: effector)
end

Then("every guide lands inside the effector's window") do
  expect(@modulation).not_to be_empty
  @modulation.each do |plan|
    expect(@effector.window).to cover(plan.distance_to_tss)
    expect(plan).to be_in_window
  end
end

Then("the plan tells me to tile several guides") do
  expect(@modulation.first.notes.join(" ")).to include("Tile several guides")
end

When("I plan a {int} bp insertion at position {int} of the example locus") do |cargo, position|
  @insertion = RbBioLab::Design::Integrase.plan(@sequence, position: position, cargo_length: cargo)
end

Then("the protocol writes a landing site before it inserts the cargo") do
  expect(@insertion.steps.first.description).to include("attB")
  expect(@insertion.steps.first.pegrna).not_to be_nil
  expect(@insertion.steps[1].description).to include("integrase")
end

Then("the plan reports any place the cassette could land instead") do
  expect(@insertion.pseudo_sites).to be_an(Array)
  expect(@insertion.steps.last.description).to include("pseudo-sites")
end

Then("the built-in scoring models are listed with their versions") do
  models = RbBioLab::Design::Scoring::Models.all
  expect(models.map(&:name)).to include(:heuristic, :position_weighted)
  expect(models.map(&:version)).to all(be_a(String))
end

Then("a registered model is used when it is named") do
  guide = RbBioLab::Design::GuideFinder.new.candidates(@sequence).first
  RbBioLab::Design::Scoring::Models.register(:cucumber_model, version: "cuke-1") { 0.42 }
  expect(RbBioLab::Design::Scoring.on_target(guide, model: :cucumber_model)).to eq(0.42)
ensure
  RbBioLab::Design::Scoring::Models.unregister(:cucumber_model)
end

When("I scan a locus carrying a site with one extra base") do
  @guide = RbBioLab::Design::GuideFinder.new.candidates(@sequence).first
  spacer = @guide.spacer.to_s
  @locus = "#{"T" * 50}#{spacer[0, 10]}A#{spacer[10..]}TGG#{"T" * 50}"
end

Then("a mismatch-only scan finds nothing there") do
  expect(RbBioLab::Design::OffTarget.scan(@guide, @locus, max_mismatches: 1)).to be_empty
end

Then("a scan allowing one looped-out base finds it and says which kind of bulge it needs") do
  @bulged = RbBioLab::Design::OffTarget.scan(@guide, @locus, max_mismatches: 1, max_bulge: 1)
  expect(@bulged.first).to be_bulged
  expect(@bulged.first.bulge_label).to include("DNA bulge of 1")
end

Then("the bulged site scores below the same site without the bulge") do
  perfect = RbBioLab::Design::OffTarget.scan(@guide, @sequence.to_s, max_mismatches: 0).first
  expect(@bulged.first.score).to be < perfect.score
end

When("I scan a two-record genome for the guide") do
  @guide ||= RbBioLab::Design::GuideFinder.new.candidates(@sequence).first
  @genome_path = File.join(Dir.mktmpdir, "genome.fa")
  File.write(@genome_path, <<~FASTA)
    >chr1
    #{@sequence.to_s.scan(/.{1,60}/).join("\n")}
    >chr2
    #{RbBioLab::Sequence.new(@sequence.to_s).reverse_complement.to_s.scan(/.{1,60}/).join("\n")}
  FASTA
  @genome_hits = RbBioLab::Design::OffTarget.scan_file(@guide, @genome_path, max_mismatches: 2)
end

Then("each hit says which record it came from and where in that record") do
  expect(@genome_hits).not_to be_empty
  expect(@genome_hits.map { |entry| entry[:record] }.uniq.sort).to eq(%w[chr1 chr2])
  @genome_hits.each { |entry| expect(entry[:position]).to be_between(0, @sequence.length) }
end

Then("the same site is not reported twice") do
  keys = @genome_hits.map { |entry| [entry[:record], entry[:position], entry[:hit].strand] }
  expect(keys).to eq(keys.uniq)
end
