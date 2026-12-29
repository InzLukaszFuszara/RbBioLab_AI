# frozen_string_literal: true

require "tmpdir"
require "rbbiolab"

RSpec.describe "analysis pipelines" do
  let(:tools) { RbBioLab::Analysis::Tools }
  let(:fasta) { RbBioLab::Analysis::VariantFasta }
  let(:epigenetics) { RbBioLab::Analysis::Epigenetics }
  let(:proteomics) { RbBioLab::Analysis::Proteomics }
  let(:provenance) { RbBioLab::Analysis::Provenance }

  describe RbBioLab::Analysis::Tools do
    it "carries a licence for every program" do
      expect(tools.all).to all(have_attributes(licence: a_string_matching(/\S/)))
    end

    it "says of every program whether a workflow may name it" do
      expect(tools.all.map(&:open?).uniq).to contain_exactly(true, false)
    end

    it "keeps MSFragger off the open route, as academic-use-only" do
      expect(tools[:msfragger]).to have_attributes(redistributable: false,
                                                   licence: "academic use only")
    end

    it "records that DIA-NN has needed a paid licence since 1.9.2" do
      expect(tools[:diann].licence).to include("1.9.2")
    end

    it "keeps modkit off the open route, under Oxford Nanopore's own licence" do
      expect(tools[:modkit]).to have_attributes(redistributable: false)
    end

    it "has Comet and Sage as the open search route" do
      open = tools.stage(:spectrum_search).select(&:open?).map(&:name)
      expect(open).to contain_exactly(:comet, :sage)
    end

    it "says on every answer that nothing is bundled" do
      expect(tools.route(:spectrum_search)[:notes].join(" ")).to include("ships with this")
    end

    it "says that naming a licensed program hands the problem to whoever runs it" do
      expect(tools.route(:spectrum_search)[:notes].join(" ")).to include("hands that problem")
    end

    it "says plainly where a stage has no open route at all" do
      expect(tools.route(:dia_quantification)[:notes].join(" "))
        .to include("no open route to offer")
    end

    it "refuses a stage it has no program for" do
      expect { tools.route(:telepathy) }
        .to raise_error(RbBioLab::UnknownComponentError, /spectrum_search/)
    end

    it "refuses a program it does not know" do
      expect { tools[:nothing] }.to raise_error(RbBioLab::UnknownComponentError, /comet/)
    end
  end

  describe RbBioLab::Analysis::VariantFasta do
    let(:reference) do
      [{ identifier: "sp|P68871|HBB_HUMAN", description: "haemoglobin beta",
         sequence: "MVHLTPEEKSAVTALWGKVNVDEVGGEALGR" }]
    end

    it "translates a coding sequence up to its first stop" do
      entries = fasta.build(reference: reference,
                            alleles: [{ name: "allele 1", cds: "ATGGTGCATCTGTAAGGG" }])
      expect(entries.last.sequence).to eq("MVHL")
    end

    it "takes residues directly where they were given" do
      entries = fasta.build(reference: reference,
                            alleles: [{ name: "allele 1", residues: "MVHLTPEEK" }])
      expect(entries.last.sequence).to eq("MVHLTPEEK")
    end

    it "marks where each sequence came from in its own header" do
      entries = fasta.build(reference: reference,
                            alleles: [{ name: "allele 1", residues: "MVHLTPEEK" }])
      expect(entries.map(&:provenance)).to eq(%i[reference predicted])
      expect(entries.last.header).to include("provenance=predicted")
    end

    it "says on every database that a peptide absent from it cannot be identified" do
      answer = fasta.summary(fasta.build(reference: reference,
                                         alleles: [{ name: "a", residues: "MVHL" }]))
      expect(answer[:notes].join(" ")).to include("cannot be identified")
    end

    it "says that the patient's alleles make the database their own data" do
      answer = fasta.summary(fasta.build(reference: reference,
                                         patient: [{ name: "maternal", residues: "MVHL" }]))
      expect(answer[:notes].join(" ")).to include("local project store")
    end

    it "writes no decoys, because the search engine makes its own" do
      answer = fasta.summary(fasta.build(reference: reference,
                                         alleles: [{ name: "a", residues: "MVHL" }]))
      expect(answer[:notes].join(" ")).to include("Decoy sequences are not written here")
    end

    it "warns where the database holds variants and no reference" do
      answer = fasta.summary(fasta.build(reference: [],
                                         alleles: [{ name: "a", residues: "MVHL" }]))
      expect(answer[:notes].join(" ")).to include("assigns every spectrum to a variant")
    end

    it "warns where the database holds no predicted product at all" do
      answer = fasta.summary(fasta.build(reference: reference))
      expect(answer[:notes].join(" ")).to include("a reference database already answers")
    end

    it "refuses two entries under one identifier, which cannot be read back" do
      expect do
        fasta.build(reference: reference,
                    alleles: [{ name: "a", residues: "MVHL" }, { name: "a", residues: "MVHK" }])
      end.to raise_error(RbBioLab::ValidationError, /more than once/)
    end

    it "refuses an entry with no residues to search against" do
      expect { fasta.build(reference: [{ identifier: "x", sequence: "" }]) }
        .to raise_error(RbBioLab::ValidationError, /no residues/)
    end

    it "refuses a variant with neither residues nor a coding sequence" do
      expect { fasta.build(reference: reference, alleles: [{ name: "a" }]) }
        .to raise_error(RbBioLab::ValidationError, /residues or the coding sequence/)
    end

    it "refuses an empty database" do
      expect { fasta.build(reference: []) }
        .to raise_error(RbBioLab::ValidationError, /at least one sequence/)
    end

    it "writes the file and returns the checksum the record has to name" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "variants.fasta")
        answer = fasta.write(fasta.build(reference: reference,
                                         alleles: [{ name: "a", residues: "MVHLTPEEK" }]), path)
        expect(File.read(path)).to include(">rbb|predicted|a")
        expect(answer[:sha256]).to match(/\A[0-9a-f]{64}\z/)
      end
    end

    it "wraps the sequence rather than writing one long line" do
      long = fasta.build(reference: [{ identifier: "x", sequence: "A" * 200 }])
      expect(long.first.to_fasta.lines.map(&:chomp).drop(1).map(&:length).max).to eq(60)
    end
  end

  describe RbBioLab::Analysis::Epigenetics do
    it "lists the decisions that change a workflow's answer" do
      expect(epigenetics.workflow(:peaks)[:decisions].join(" ")).to include("normalisation")
    end

    it "says on every workflow that nothing here is run" do
      expect(epigenetics.workflow(:peaks)[:notes].join(" ")).to include("not a run")
    end

    it "says that a default left in a workflow becomes a decision" do
      expect(epigenetics.workflow(:states)[:notes].join(" "))
        .to include("becomes a decision nobody remembers")
    end

    it "names the licensed programs of a workflow separately" do
      expect(epigenetics.workflow(:long_read_methylation)[:licensed]).to eq([:modkit])
    end

    it "says a BAM without MM and ML tags cannot be rescued without rebasecalling" do
      expect(epigenetics.workflow(:long_read_methylation)[:needs].join(" "))
        .to include("rebasecalling")
    end

    it "says the ChIP defaults misfit ATAC and CUT&RUN" do
      expect(epigenetics.workflow(:peaks)[:decisions].join(" ")).to include("written for ChIP")
    end

    it "says a chromatin state's name is an interpretation" do
      expect(epigenetics.workflow(:states)[:decisions].join(" ")).to include("interpretation")
    end

    it "refuses a workflow it does not know" do
      expect { epigenetics.workflow(:guessing) }
        .to raise_error(RbBioLab::UnknownComponentError, /methylation/)
    end
  end

  describe RbBioLab::Analysis::Proteomics do
    it "says on every plan that the database is part of the method" do
      expect(proteomics.plan(mode: :dda)[:notes].join(" ")).to include("part of the method")
    end

    it "warns where no variant database was named" do
      expect(proteomics.plan(mode: :dda)[:notes].join(" ")).to include("nothing to match against")
    end

    it "drops that warning once a database is named" do
      expect(proteomics.plan(mode: :dda, database: "variants.fasta")[:notes].join(" "))
        .not_to include("nothing to match against")
    end

    it "offers only the open search programs by default" do
      expect(proteomics.plan(mode: :dda)[:search].map { |tool| tool[:name] })
        .to contain_exactly(:comet, :sage)
    end

    it "names a licensed program only where the user said they licensed it" do
      plan = proteomics.plan(mode: :dda, licensed: %i[msfragger])
      expect(plan[:search].map { |tool| tool[:name] }).to include(:msfragger)
      expect(plan[:notes].join(" ")).to include("because you said you have licensed it")
    end

    it "says DIA has no open analyser in this list" do
      expect(proteomics.plan(mode: :dia)[:notes].join(" ")).to include("no open analyser")
    end

    it "controls the false discovery rate at three levels, not one" do
      expect(proteomics.plan(mode: :dda)[:fdr].keys).to eq(%i[psm peptide protein])
    end

    it "says what each acquisition mode cannot settle" do
      expect(proteomics.mode(:dda)[:cannot]).to include("did not select")
    end

    it "refuses a mode it does not know" do
      expect { proteomics.mode(:guesswork) }
        .to raise_error(RbBioLab::UnknownComponentError, /dda/)
    end
  end

  describe RbBioLab::Analysis::Provenance do
    it "calls a record incomplete while anything it needs is missing" do
      expect(provenance.check({})[:complete]).to be(false)
    end

    it "names what is missing and why it matters" do
      expect(provenance.check({})[:missing][:database]).to include("SHA-256")
    end

    it "treats an image named by tag as not pinned" do
      answer = provenance.check(images: { "comet" => "quay.io/comet:latest" })
      expect(answer[:unpinned]).to eq(["comet"])
      expect(answer[:notes].join(" ")).to include("An image named by tag is not pinned")
    end

    it "accepts an image pinned by digest" do
      answer = provenance.check(images: { "comet" => "quay.io/comet@sha256:#{"a" * 64}" })
      expect(answer[:unpinned]).to be_empty
    end

    it "is complete once everything is recorded and pinned" do
      answer = provenance.check(
        images: { "comet" => "quay.io/comet@sha256:#{"a" * 64}" },
        tool_versions: { comet: "2024.01" }, database: "variants.fasta sha256:abc",
        parameters: "params.yaml", reference: "GRCh38.p14", command: "nextflow run ."
      )
      expect(answer[:complete]).to be(true)
    end

    it "says the run was carried out by somebody else" do
      expect(provenance.check({})[:notes].join(" ")).to include("did not carry out")
    end

    it "refuses to digest something that is not a file" do
      expect { provenance.digest("/no/such/file") }
        .to raise_error(RbBioLab::ValidationError, /not a file/)
    end
  end

  describe "what this version refuses to say" do
    it "never claims to have run a pipeline" do
      text = [epigenetics.workflow(:peaks).to_s, proteomics.plan(mode: :dda).to_s].join(" ")
      expect(text).not_to match(/we ran|has been run|results show/i)
    end

    it "never puts a licensed program on a default path" do
      expect(proteomics.plan(mode: :dda)[:search].map { |tool| tool[:redistributable] })
        .to all(be(true))
    end
  end
end
