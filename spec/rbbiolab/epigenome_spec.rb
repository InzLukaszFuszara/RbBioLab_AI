# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"
require "rbbiolab"

# The chromatin and epigenome reference layer of v2.1.0. The examples that
# matter most here are the refusals: a query without a cell type, a track
# measured in the wrong one, a CTCF site with no strand, and a clock's output
# presented as an age. Each of those is a way of being confidently wrong, and
# none of them is visible in the answer afterwards.
RSpec.describe RbBioLab::Epigenome do
  let(:scratch) { @scratch }

  around do |example|
    Dir.mktmpdir("epigenome") do |dir|
      @scratch = dir
      example.run
    end
  end

  def write(name, content)
    path = File.join(scratch, name)
    File.write(path, content)
    path
  end

  def peaks_file
    write("atac.narrowPeak",
          ["chr11\t5226000\t5227500\tpeak1\t900\t.\t7.5\t20\t15\t700",
           "chr11\t5230000\t5230500\tpeak2\t400\t.\t3.1\t10\t8\t250"].join("\n"))
  end

  describe "evidence levels" do
    it "orders the levels so a chain is no stronger than its weakest link" do
      weakest = RbBioLab::Evidence.weakest(
        [RbBioLab::Evidence.level(:replicated), RbBioLab::Evidence.level(:inferred)]
      )
      expect(weakest.name).to eq(:inferred)
    end

    it "puts a contested claim below one nobody has tested" do
      expect(RbBioLab::Evidence.level(:contested))
        .to be < RbBioLab::Evidence.level(:inferred)
    end

    it "refuses an unknown level instead of assuming the strongest" do
      expect { RbBioLab::Evidence.level(:probably) }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown evidence level/)
    end

    it "prints the level with every claim" do
      claim = RbBioLab::Evidence.claim("the locus is open", :published_once,
                                       source: "ENCODE", biosample: "K562")
      expect(claim.to_s).to include("[published once]", "in K562", "ENCODE")
    end
  end

  describe "the cell-type axis" do
    it "refuses a query with no cell type, by name" do
      expect { described_class::CellType.require!(nil) }
        .to raise_error(RbBioLab::Error, /refused rather than defaulted/)
    end

    it "refuses a track measured in another biosample" do
      expect { described_class::CellType.agree!(:k562, :hspc) }
        .to raise_error(RbBioLab::Error, /different epigenomes/)
    end

    it "carries each biosample's caveat, so a line is not read as a patient's cells" do
      expect(described_class::CellType.find(:hek293).caveat).to match(/transformed/i)
      expect(described_class::CellType.find(:hspc)).to be_primary
    end

    it "accepts the label as well as the key" do
      expect(described_class::CellType.find("K562").name).to eq(:k562)
    end
  end

  describe "tracks" do
    it "reads narrowPeak and keeps the summit offset" do
      track = described_class::Track.read_narrow_peak(peaks_file, cell_type: :hspc, assay: :atac)
      expect(track.count).to eq(2)
      expect(track.intervals.first.name).to eq("summit+700")
      expect(track.intervals.first.value).to be_within(0.01).of(7.5)
    end

    it "refuses a row with too few columns rather than guessing" do
      path = write("short.bed", "chr11\t100")
      expect { described_class::Track.read_bed(path, cell_type: :hspc, assay: :atac) }
        .to raise_error(RbBioLab::FormatError, /expected 3 columns/)
    end

    it "never reports coverage above the whole region" do
      path = write("overlap.bed", %W[chr1\t0\t100 chr1\t50\t150].join("\n"))
      track = described_class::Track.read_bed(path, cell_type: :k562, assay: :atac)
      expect(track.covered_fraction("chr1", 0, 100)).to eq(1.0)
    end
  end

  describe "histone marks" do
    it "names a bivalent promoter rather than calling it active" do
      expect(described_class::Marks.classify(%i[h3k4me3 h3k27me3])).to match(/bivalent/)
    end

    it "says an unmarked region is unmarked in this biosample" do
      expect(described_class::Marks.classify([])).to match(/unmarked in this biosample/)
    end

    it "refuses to read two cell types into one chromatin state" do
      path = write("h3k27ac.bed", "chr11\t5226000\t5227000\tpeak")
      track = described_class::Track.read_bed(path, cell_type: :k562, assay: :h3k27ac)
      expect do
        described_class::Marks.read([track], chromosome: "chr11", start: 5_226_500,
                                             stop: 5_226_600, cell_type: :hspc)
      end.to raise_error(RbBioLab::Error, /different epigenomes/)
    end
  end

  describe "accessibility" do
    it "reports a closed region as a reason no sequence score shows" do
      track = described_class::Track.read_narrow_peak(peaks_file, cell_type: :hspc, assay: :atac)
      finding = described_class::Accessibility.at(track, chromosome: "chr11", start: 6_000_000,
                                                         stop: 6_000_100, cell_type: :hspc)
      expect(finding).not_to be_open
      expect(finding.claims.first.to_s).to match(/no sequence score shows/)
    end

    it "gives the distance from the region to the nearest summit" do
      track = described_class::Track.read_narrow_peak(peaks_file, cell_type: :hspc, assay: :atac)
      finding = described_class::Accessibility.at(track, chromosome: "chr11", start: 5_226_600,
                                                         stop: 5_226_800, cell_type: :hspc)
      expect(finding.summit_distance).to eq(0)
    end
  end

  describe "methylation" do
    let(:cpgs) do
      write("meth.bg", (0..9).map { |i| "chr11\t#{2_000_000 + (i * 100)}\t#{2_000_001 + (i * 100)}\t85\t40" }
                             .join("\n"))
    end

    it "reports a level with the coverage behind it" do
      track = described_class::Methylation.read(cpgs, cell_type: :hspc, coverage_column: 4)
      level = described_class::Methylation.level(track, chromosome: "chr11", start: 1_999_900,
                                                        stop: 2_001_000, cell_type: :hspc)
      expect(level.cpgs).to eq(10)
      expect(level.coverage).to eq(40)
      expect(level.lines.join("\n")).to include("coverage:  40 reads")
    end

    it "says a region was not measured rather than calling it unmethylated" do
      track = described_class::Methylation.read(cpgs, cell_type: :hspc)
      level = described_class::Methylation.level(track, chromosome: "chr3", start: 100,
                                                        stop: 200, cell_type: :hspc)
      expect(level.mean).to be_nil
      expect(level.claims.first.to_s).to include("not the same as unmethylated")
    end

    it "flags an imprinting control region as a reason the germline refusal exists" do
      track = described_class::Methylation.read(cpgs, cell_type: :hspc)
      level = described_class::Methylation.level(track, chromosome: "chr11", start: 1_999_500,
                                                        stop: 2_000_500, cell_type: :hspc)
      expect(level.claims.join(" "))
        .to include("H19/IGF2 ICR1", "refuses in the safety gate")
    end

    it "finds CpG islands by the published criteria" do
      island = "CGCGCGGCGCGCCGCGCGGCGCGCCGCGCGGCGCGC" * 10
      found = described_class::Methylation.islands(island, chromosome: "chr1")
      expect(found.length).to eq(1)
      expect(found.first.ratio).to be > 0.6
      expect(found.first.gc).to be > 0.5
    end

    it "does not call an AT-rich stretch an island" do
      expect(described_class::Methylation.islands("AT" * 500)).to be_empty
    end

    it "reports a difference between two samples as a direction, not a verdict" do
      other = write("meth2.bg", (0..9).map do |i|
        "chr11\t#{2_000_000 + (i * 100)}\t#{2_000_001 + (i * 100)}\t20\t40"
      end.join("\n"))
      first = described_class::Methylation.read(cpgs, cell_type: :hspc)
      second = described_class::Methylation.read(other, cell_type: :hspc)
      regions = described_class::Methylation.differences(first, second)
      expect(regions.length).to eq(1)
      expect(regions.first.direction).to eq("gain")
      expect(regions.first.cpgs).to eq(10)
    end
  end

  describe "genome architecture" do
    let(:domains) do
      write("tads.bed", %W[chr11\t5000000\t6000000\tTAD1 chr11\t6000000\t7000000\tTAD2].join("\n"))
    end

    it "refuses a CTCF site with no motif orientation" do
      path = write("ctcf.bed", "chr11\t5226000\t5226020\tCTCF\t900")
      expect { described_class::Architecture.read_ctcf(path, cell_type: :k562) }
        .to raise_error(RbBioLab::FormatError, /motif orientation/)
    end

    it "tells a convergent pair from a divergent one" do
      path = write("ctcf2.bed", ["chr11\t5226000\t5226020\tCTCF\t900\t+",
                                 "chr11\t5300000\t5300020\tCTCF\t900\t-"].join("\n"))
      sites = described_class::Architecture.read_ctcf(path, cell_type: :k562)
      expect(described_class::Architecture.orientation(*sites)).to eq(:convergent)
      expect(described_class::Architecture.pair(*sites).to_s).to include("convergent CTCF pair")
    end

    it "warns when a boundary lies between two positions" do
      track = described_class::Architecture.read_domains(domains, cell_type: :k562)
      relation = described_class::Architecture.relate(domains: track, first: ["chr11", 5_500_000],
                                                      second: ["chr11", 6_500_000], cell_type: :k562)
      expect(relation).not_to be_same_domain
      expect(relation.claims.join(" ")).to include("contact-domain boundary")
    end
  end

  describe "regulatory elements" do
    it "orders links by the evidence of the method, not by the score" do
      path = write("links.tsv", "chr11:5226000-5227000\tHBB\t0.9")
      abc = described_class::Regulatory.read_links(path, cell_type: :k562, method_name: :abc)
      crispri = described_class::Regulatory.read_links(path, cell_type: :k562, method_name: :crispri)
      ordered = described_class::Regulatory.targets_of(abc + crispri, "chr11:5226000-5227000")
      expect(ordered.first.method_name).to eq(:crispri)
      expect(ordered.first.evidence.name).to eq(:replicated)
      expect(ordered.last.evidence.name).to eq(:inferred)
    end

    it "ships no matrix, only where to fetch one and under what licence" do
      catalogue = described_class::Regulatory.motif_catalogue
      expect(catalogue.map { |source| source[:licence] }).to include("CC BY 4.0")
      expect(catalogue.map { |source| source[:note] }.uniq)
        .to eq(["matrices are fetched into the user's cache and never redistributed " \
                "with the application"])
    end
  end

  describe "repeats" do
    it "says what a repeat means for the off-target scan and for validation" do
      path = write("rmsk.bed", "chr11\t5226000\t5226300\tSINE/Alu")
      track = described_class::Repeats.read(path, cell_type: :k562)
      claims = described_class::Repeats.overlapping(track, chromosome: "chr11", start: 5_226_100,
                                                           stop: 5_226_200, cell_type: :k562)
      expect(claims.first.to_s).to include("Alu element", "move the target window")
    end
  end

  describe "methylation clocks" do
    it "reports the output with what it is not, every time" do
      reading = described_class::Clocks.report(:horvath, 47.2)
      expect(reading.lines.join("\n")).to include("Horvath multi-tissue clock", "353 CpGs")
      expect(reading.claims.join(" ")).to include("not a biological age")
    end

    it "refuses to present the number as a biological age" do
      expect { described_class::Clocks.refuse_age! }
        .to raise_error(RbBioLab::SafetyRefusal, /does not report a methylation clock as a biological age/)
    end

    it "names the training population of every clock it describes" do
      described_class::Clocks.all.each_value do |clock|
        expect(clock[:trained_on]).not_to be_empty
        expect(clock[:citation]).to match(/\d{4}/)
      end
    end
  end

  describe "the sources these modules read" do
    it "registers the portals with their terms, and marks the restricted ones" do
      expect(RbBioLab::Data::Source[:encode].licence).to match(/[Uu]nrestricted/)
      expect(RbBioLab::Data::Source[:jaspar].licence).to eq("CC BY 4.0")
      expect(RbBioLab::Data::Source[:blueprint]).to be_restricted
      expect(RbBioLab::Data::Source[:ihec]).to be_restricted
    end
  end
end
