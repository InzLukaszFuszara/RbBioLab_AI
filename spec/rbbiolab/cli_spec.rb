# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "json"
require "stringio"
require "date"
require "tmpdir"
require "rbbiolab/cli"

RSpec.describe RbBioLab::CLI do
  let(:out) { StringIO.new }
  let(:err) { StringIO.new }
  let(:fasta) { File.join(EXAMPLES, "HBB_exon1.fa") }

  def run(*argv)
    status = described_class.new(out: out, err: err).run(argv)
    [status, out.string, err.string]
  end

  it "prints usage for an unknown command" do
    status, = run("frobnicate")
    expect(status).to eq(2)
    expect(err.string).to match(/Usage: rbbiolab/)
  end

  it "folds a sequence read from a file, as well as one typed in" do
    status, output = run("mfe", "--fasta", fasta)
    expect(status).to eq(0)
    expect(output).to match(/STRUCTURE/)
  end

  it "gives the ensemble and the opening energy of a typed sequence" do
    status, output = run("ensemble", "--spacer", "GGGAAACCCUUUGGGAAACCC")
    expect(status).to eq(0)
    expect(output).to match(%r{ENSEMBLE    -\d+\.\d+ kcal/mol})
    status, output = run("opening", "--spacer", "GGGAAACCCUUUGGGAAACCC",
                         "--open-from", "1", "--open-length", "3")
    expect(status).to eq(0)
    expect(output).to match(%r{ENERGY      \d+\.\d+ kcal/mol to open})
  end

  it "prints the version" do
    status, output = run("version")
    expect(status).to eq(0)
    expect(output.strip).to eq(RbBioLab::VERSION)
  end

  it "prints the research-use-only statement on stderr" do
    _, _, errors = run("capabilities")
    expect(errors).to include("RESEARCH USE ONLY")
  end

  it "plans a strategy from the variant and the target cells" do
    status, output = run("strategy", "--gene", "HBB", "--consequence", "missense",
                         "--inheritance", "recessive", "--cell-type", "hspc")

    expect(status).to eq(0)
    expect(output).to include("mechanism: loss_of_function")
    expect(output).to include("Point correction")
    expect(output).to include("Somatic sufficiency:")
  end

  it "emits a plan as JSON" do
    status, output = run("strategy", "--gene", "HTT", "--consequence", "repeat_expansion",
                         "--inheritance", "dominant", "--cell-type", "cns_neuron", "--json")
    plan = JSON.parse(output)

    expect(status).to eq(0)
    expect(plan["mechanism"]["mechanism"]).to eq("gain_of_function")
    expect(plan["strategies"].first["id"]).to eq("silencing")
  end

  it "refuses a germline target and exits non-zero" do
    status, output, errors = run("strategy", "--gene", "HBB", "--consequence", "missense",
                                 "--cell-type", "embryo")

    expect(status).to eq(1)
    expect(errors).to include("REFUSED")
    expect(output).to be_empty
  end

  it "asks for the target cells when none were given" do
    status, _, errors = run("strategy", "--gene", "HBB", "--consequence", "missense")

    expect(status).to eq(1)
    expect(errors).to include("--cell-type")
  end

  it "reports the Vulkan device situation in its capabilities" do
    _, output = run("capabilities")

    expect(output).to match(/^vulkan:/)
  end

  it "designs base edits and names the editor" do
    status, output = run("editors", "--fasta", fasta, "--position", "62", "--to", "G", "--top", "2")

    expect(status).to eq(0)
    expect(output.lines.first).to match(/EDITOR\s+SPACER/)
    expect(output).to match(/ABE/)
  end

  it "sends a change no base editor can make to prime editing" do
    status, _, errors = run("editors", "--fasta", fasta, "--position", "62", "--to", "T")

    expect(status).to eq(1)
    expect(errors).to include("rbbiolab pegrna")
  end

  it "designs pegRNAs with their PBS, template and nicking guide" do
    status, output = run("pegrna", "--fasta", fasta, "--position", "70", "--to", "T", "--top", "2")

    expect(status).to eq(0)
    expect(output).to include("RT TEMPLATE")
    expect(output).to include("3' extension:")
    expect(output).to match(/nicking guide: (pe3|pe3b|none)/)
  end

  it "designs a deletion with a pegRNA" do
    status, output = run("pegrna", "--fasta", fasta, "--position", "75", "--delete", "4",
                         "--top", "1", "--json")
    plan = JSON.parse(output).first

    expect(status).to eq(0)
    expect(plan["edit"]["kind"]).to eq("deletion")
    expect(plan["rt_template"]).not_to be_empty
  end

  it "places effector guides against a TSS" do
    status, output = run("modulate", "--fasta", fasta, "--tss", "150", "--effector", "VPR",
                         "--top", "3")

    expect(status).to eq(0)
    expect(output).to include("TSS DIST")
    expect(output).to include("Tile several guides")
  end

  it "plans a large insertion as a protocol with its risks" do
    status, output = run("insert", "--fasta", fasta, "--position", "60", "--cargo", "60000")

    expect(status).to eq(0)
    expect(output).to include("system: Bxb1")
    expect(output).to include("WARNING")
  end

  it "predicts repair outcomes with a frameshift probability" do
    status, output = run("outcomes", "--fasta", fasta, "--cut-site", "41", "--top", "5")

    expect(status).to eq(0)
    expect(output).to match(/frameshift: \d+\.\d%/)
    expect(output.scan(/frameshift|in frame/).length).to be >= 5
  end

  it "designs guides from a FASTA file" do
    status, output = run("guides", "--fasta", fasta, "--top", "3")
    expect(status).to eq(0)
    expect(output.lines.first).to match(/SPACER/)
    expect(output.lines.length).to eq(4)
  end

  it "emits JSON when asked" do
    _, output = run("guides", "--fasta", fasta, "--top", "2", "--json")
    parsed = JSON.parse(output)
    expect(parsed.length).to eq(2)
    expect(parsed.first).to include("spacer", "pam", "on_target", "rank_score")
  end

  it "scans off-targets for a protospacer" do
    _, output = run("offtargets", "--reference", fasta, "--spacer", "CATGGTGCATCTGACTCCTG",
                    "--max-mismatches", "2")
    expect(output).to match(/POSITION/)
    expect(output).to match(/plus/)
  end

  it "refuses a germline design and exits non-zero" do
    status, output, errors = run("safety", "--gene", "HBB", "--context", "embryo")
    expect(status).to eq(1)
    expect(output).to match(/REFUSED/)
    expect(errors).to match(/REFUSED/)
  end

  it "reports a missing file as an error rather than a backtrace" do
    status, _, errors = run("guides", "--fasta", "/nonexistent.fa")
    expect(status).to eq(1)
    expect(errors).to match(/error:/)
  end

  it "asks for a sequence when none was given" do
    status, _, errors = run("guides")
    expect(status).to eq(1)
    expect(errors).to match(/give --fasta or --genbank/)
  end
  describe "the notebook commands" do
    let(:project_file) do
      path = File.join(@dir, "project.json")
      project = RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                                      design: { target: :somatic, cells: :hspc, purpose: :research })
      construct = project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
      project.add_experiment(construct_id: construct[:id], title: "editing rate")
      project.save(path)
    end

    around do |example|
      Dir.mktmpdir { |dir| @dir = dir and example.run }
    end

    it "prints a protocol with its digest and writes it out" do
      source = File.join(@dir, "protocol.json")
      File.write(source, JSON.generate(name: "RNP electroporation",
                                       steps: [{ text: "Thaw the RNP on ice", duration_min: 10 }]))
      status, output = run("protocol", "--protocol", source, "--output", File.join(@dir, "v1.json"))
      expect(status).to eq(0)
      expect(output).to match(/PROTOCOL\s+RNP electroporation v1/)
      expect(File.exist?(File.join(@dir, "v1.json"))).to be(true)
    end

    it "adds an item to the inventory and then takes some out" do
      inventory = File.join(@dir, "inventory.json")
      run("inventory", "--inventory", inventory, "--item", "Cas9", "--kind", "reagent",
          "--amount", "100", "--unit", "ug", "--location", "-80 A1", "--lot", "l1",
          "--expires", "2030-01-01")
      out.truncate(0)
      out.rewind
      _, output = run("inventory", "--inventory", inventory, "--item", "Cas9",
                      "--amount", "85", "--consume")
      expect(output).to match(/Cas9\s+reagent\s+15 ug/)
      expect(output).to match(/WARNING\s+Cas9 is down to 15 ug of 100/)
    end

    it "reports passages in doublings" do
      _, output = run("passages", "--name", "HEK293T", "--cell-type", "hek293t",
                      "--passage", "8", "--passages", "4,8")
      expect(output).to match(/DOUBLINGS\s+5.0 since the thaw/)
    end

    it "names the register's gaps" do
      _, output = run("register", "--project", project_file)
      expect(output).to match(/GAP\s+editing rate has no conclusion recorded/)
    end

    it "seals an audit trail and verifies it again" do
      audit = File.join(@dir, "audit.json")
      run("trail", "--project", project_file, "--seal", "--audit", audit)
      out.truncate(0)
      out.rewind
      _, output = run("trail", "--audit", audit)
      expect(output).to match(/CHAIN\s+intact/)
    end

    it "refuses a pipeline whose image is pinned by a tag" do
      status, _, errors = run("pipeline", "--kind", "amplicon",
                              "--containers", "cutadapt=cutadapt:latest",
                              "--output", File.join(@dir, "pipe"))
      expect(status).to eq(1)
      expect(errors).to match(/pin it by digest/)
    end

    it "writes a pipeline and says nothing was executed" do
      _, output = run("pipeline", "--kind", "sanger", "--workflow-engine", "snakemake",
                      "--output", File.join(@dir, "pipe"))
      expect(output).to match(/WROTE.*Snakefile/)
      expect(output).to match(/Nothing has been executed/)
    end

    it "writes a report and names the sections with nothing behind them" do
      path = File.join(@dir, "report.html")
      _, output = run("report", "--project", project_file, "--output", path)
      expect(output).to match(/MISSING\s+conclusion is not on record/)
      expect(File.read(path)).to include("Not on record.")
    end
  end
  describe "the compliance commands" do
    around do |example|
      Dir.mktmpdir { |dir| @dir = dir and example.run }
    end

    let(:consent_file) do
      path = File.join(@dir, "consent.json")
      File.write(path, JSON.generate(purpose: "HBB correction", withdrawal: true,
                                     findings: "actionable", secondary_use: "none",
                                     retention_years: 20, signed_on: Date.today.to_s))
      path
    end

    let(:project_file) do
      path = File.join(@dir, "project.json")
      project = RbBioLab::Project.new(name: "HBB correction", gene: "HBB",
                                      design: { target: :somatic, cells: :hspc, purpose: :research })
      construct = project.add_construct(name: "pX458-HBB-g3", kind: :plasmid)
      experiment = project.add_experiment(construct_id: construct[:id], title: "editing rate")
      project.attach_data(experiment_id: experiment[:id], path: "patient.vcf", kind: :vcf)
      project.save(path)
    end

    it "classifies a viral vector as contained use" do
      _, output = run("gmo", "--delivery", "lentivirus")
      expect(output).to match(/REGIME\s+contained_use/)
      expect(output).to match(/STEP\s+notification of category 2/)
    end

    it "raises no GMO obligation for a ribonucleoprotein" do
      _, output = run("gmo", "--delivery", "rnp")
      expect(output).to match(/REGIME\s+none/)
    end

    it "reviews a consent record against the use it is put to" do
      _, output = run("consent", "--consent", consent_file, "--intent", "muscular dystrophy")
      expect(output).to match(/COMPLETE\s+true/)
      expect(output).to match(/WARNING\s+the consented purpose/)
    end

    it "reports the lawful ground for the project's genetic data" do
      _, output = run("privacy", "--project", project_file, "--consent", consent_file)
      expect(output).to match(/SPECIAL\s+true/)
      expect(output).to match(/GROUND\s+Article 9\(2\)\(a\)/)
    end

    it "names the committee and what it is owed" do
      _, output = run("committee", "--study", "clinical_trial", "--documents", "protocol")
      expect(output).to match(/COMMITTEE\s+Naczelna Komisja Bioetyczna/)
      expect(output).to match(/MISSING\s+insurance/)
    end

    it "lays out the development programme" do
      _, output = run("programme", "--jurisdiction", "us")
      expect(output).to match(/ENTRY\s+investigational new drug/)
      expect(output).to match(/STANDARD\s+.*Good Laboratory Practice/)
    end

    it "writes the submission packet and lists what is still missing" do
      _, output = run("packet", "--project", project_file, "--consent", consent_file,
                      "--gene", "HBB", "--context", "hspc", "--delivery", "lentivirus",
                      "--output", File.join(@dir, "submission"))
      expect(output).to match(/WROTE.*README\.md/)
      expect(output).to match(/MISSING\s+investigator_cv/)
      expect(File.read(File.join(@dir, "submission", "03-gmo.md"))).to include("contained_use")
    end

    it "refuses to assemble a packet for a germline design" do
      status, _, errors = run("packet", "--project", project_file, "--context", "embryo",
                              "--output", File.join(@dir, "submission"))
      expect(status).to eq(1)
      expect(errors).to match(/REFUSED/)
    end
  end
  # The packaged Windows build of 1.2.0 answered a failing cairo.so with
  # Found by running the PCSK9 silencing project of v3.6.0 from the command
  # line: a start site named with --start-site reached a helper that only the
  # window had, so every run of repress or activate that named the site by
  # position raised NoMethodError. No suite had executed that path.
  describe "a start site named by position" do
    let(:locus) { "examples/human/human_PCSK9_promoter.fa" }

    it "designs a repressor against it" do
      status, output = run("repress", "--fasta", locus, "--gene", "PCSK9",
                           "--cell-type", "hepatocyte", "--start-site", "646")
      expect(status).to eq(0)
      expect(output).to include("PCSK9 start site")
    end

    it "reads reverse and minus as the same strand" do
      %w[reverse minus].each do |spelling|
        status, = run("activate", "--fasta", locus, "--gene", "PCSK9",
                      "--cell-type", "hepatocyte", "--start-site", "646",
                      "--orientation", spelling)
        expect(status).to eq(0)
      end
    end
  end

  # "install the gem group 'gui'", which sent the user to install something
  # they already had.
  describe "when the window will not start" do
    let(:cli) { described_class.new(out: StringIO.new, err: StringIO.new) }

    it "says a library failed to load, not that the gem is missing" do
      message = cli.send(:gui_load_failure,
                         LoadError.new("127: The specified procedure could not be found. " \
                                       "- C:/…/cairo-1.18.5/lib/cairo.so"))
      expect(message).to include("installed but could not be loaded")
      expect(message).not_to start_with("GTK4 bindings are not installed")
      expect(message).to include("report it with this line")
    end

    it "still says to install the gems when that is what is wrong" do
      message = cli.send(:gui_load_failure, LoadError.new("cannot load such file -- gtk4"))
      expect(message).to include("install the gem group 'gui'")
    end
  end
end
