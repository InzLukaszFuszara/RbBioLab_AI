# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"

RSpec.describe "the genome browser, v3.0.0" do
  def sentences(view) = ([view.title] + view.rows.flatten + view.notes).join(" ")

  describe RbBioLab::Browser::Tracks do
    let(:locus) { 5_225_000...5_230_000 }
    let(:layers) do
      [{ kind: :accessibility, features: [[5_226_000, 5_226_400, 0.8]] },
       { kind: :methylation, features: [[5_226_100, 5_226_101, 0.9]] },
       { kind: :guides, features: [[5_226_110, 5_226_133, nil]] }]
    end

    it "refuses a frame with no biosample, because the cell type is the axis" do
      expect { described_class.view(cell_type: "", locus: locus, layers: layers) }
        .to raise_error(ArgumentError, /name the cell type/)
    end

    it "refuses to put two biosamples on one frame" do
      mixed = layers + [{ kind: :states, biosample: "K562", features: [[5_226_000, 5_227_000, 0.5]] }]
      expect { described_class.view(cell_type: "HSPC", locus: locus, layers: mixed) }
        .to raise_error(ArgumentError, /picture of neither/)
    end

    it "names the biosample in the title rather than leaving it to a key" do
      view = described_class.view(cell_type: "HSPC", locus: locus, layers: layers)
      expect(view.title).to include("HSPC")
    end

    it "says what each track means and does not mean" do
      view = described_class.view(cell_type: "HSPC", locus: locus, layers: layers)
      expect(view.rows.map(&:last)).to include(/candidate|position|average|as the assay called it/)
    end

    it "says the tracks were not measured in the same cells at the same time" do
      view = described_class.view(cell_type: "HSPC", locus: locus, layers: layers)
      expect(view.notes).to include(described_class::TRACKS_ARE_NOT_ALIGNED_IN_TIME)
    end

    it "says a guide drawn over a track is a position, not an outcome" do
      view = described_class.view(cell_type: "HSPC", locus: locus, layers: layers)
      expect(view.notes).to include(described_class::A_SITE_IS_NOT_AN_OUTCOME)
    end

    it "says a ChromHMM state is a label, not a measurement" do
      view = described_class.view(cell_type: "HSPC", locus: locus,
                                  layers: [{ kind: :states, features: [[5_226_000, 5_227_000, 0.4]] }])
      expect(sentences(view)).to include("the state is an interpretation")
    end

    it "stacks the tracks in one order whatever order they were given in" do
      forwards = described_class.view(cell_type: "HSPC", locus: locus, layers: layers)
      backwards = described_class.view(cell_type: "HSPC", locus: locus, layers: layers.reverse)
      expect(backwards.rows.map(&:first)).to eq(forwards.rows.map(&:first))
    end

    it "refuses a track kind it cannot draw rather than drawing an empty band" do
      expect do
        described_class.view(cell_type: "HSPC", locus: locus,
                             layers: [{ kind: :expression, features: [] }])
      end.to raise_error(ArgumentError, /unknown track kind/)
    end

    it "draws a frame whose size follows the number of tracks" do
      view = described_class.view(cell_type: "HSPC", locus: locus, layers: layers)
      expect(view.figure.height).to eq(3 * 34)
      expect(view.png.bytesize).to be > 100
    end
  end

  describe RbBioLab::Browser::MethylationMap do
    let(:mixture) { %w[1111 1111 1111 0000 0000] }

    it "counts the patterns rather than reporting a mean" do
      view = described_class.view(reads: mixture, positions: [1, 2, 3, 4])
      expect(view.title).to include("2 distinct pattern(s)")
      expect(view.title).not_to match(/mean|average/)
    end

    it "says a mean over the reads describes no molecule in a mixture" do
      view = described_class.view(reads: mixture, positions: [1, 2, 3, 4])
      expect(sentences(view)).to include("describes no molecule in it")
    end

    it "counts a read's methylation over the positions it covered, not the amplicon's" do
      expect(described_class.fraction("11..")).to eq(1.0)
    end

    it "calls a read with no covered CpG uncovered, never unmethylated" do
      expect(described_class.call_for("....")).to eq(:uncovered)
      expect(described_class.fraction("....")).to be_nil
    end

    it "says nothing about methylation where nothing was covered" do
      view = described_class.view(reads: %w[.... ....], positions: [1, 2, 3, 4])
      expect(view.notes).to include(described_class::NOTHING_WAS_COVERED)
    end

    it "sorts the reads for the picture so a mixture separates into blocks" do
      expect(described_class.order(%w[0000 1111 0000 1111])).to eq(%w[1111 1111 0000 0000])
    end

    it "lists the patterns in the table commonest first" do
      view = described_class.view(reads: %w[0000 1111 0000], positions: [1, 2, 3, 4])
      expect(view.rows.map(&:first)).to eq(%w[0000 1111])
    end

    it "leaves an uncovered position as background rather than drawing a zero" do
      view = described_class.view(reads: %w[1.1.], positions: [1, 2, 3, 4])
      expect(view.figure).to be_a(RbBioLab::Render::Figure)
      expect(view.png.bytesize).to be > 100
    end

    it "says a row is one molecule and not a cell" do
      view = described_class.view(reads: mixture, positions: [1, 2, 3, 4])
      expect(view.notes).to include(described_class::A_READ_IS_ONE_MOLECULE)
    end

    it "says there is no allele to attribute a pattern to without phasing" do
      expect(described_class.view(reads: mixture, positions: [1, 2, 3, 4]).notes)
        .to include(described_class::WITHOUT_PHASING_NO_ALLELE)
      expect(described_class.view(reads: mixture, positions: [1, 2, 3, 4], phased: true).notes)
        .not_to include(described_class::WITHOUT_PHASING_NO_ALLELE)
    end

    it "refuses a map with no CpG position" do
      expect { described_class.view(reads: mixture, positions: []) }
        .to raise_error(ArgumentError, /at least one CpG/)
    end
  end

  describe RbBioLab::Browser::Contacts do
    let(:matrix) { [[1.0, 0.7, 0.1], [0.7, 1.0, 0.2], [0.1, 0.2, 1.0]] }
    let(:bins) { [5_220_000, 5_240_000, 5_260_000] }
    let(:genes) { [{ name: "HBB", start: 5_225_464, stop: 5_229_395 }] }

    def view(**extra)
      described_class.view(matrix: matrix, bins: bins, bin_size: 20_000,
                           boundaries: [5_240_000], loops: [[5_225_000, 5_262_000]],
                           genes: genes, target: 5_226_000, **extra)
    end

    it "says a matrix is an average over millions of cells" do
      expect(view.notes).to include(described_class::A_MATRIX_IS_A_POPULATION)
    end

    it "says a boundary is a call at a resolution, and moves with the bin size" do
      expect(view.notes).to include(described_class::A_BOUNDARY_IS_A_CALL)
    end

    it "lists the genes in the target's own domain" do
      expect(view.rows.map(&:first)).to eq(%w[HBB])
    end

    it "says reach is where to look rather than the answer" do
      expect(view.notes).to include(described_class::REACH_IS_NOT_REGULATION)
    end

    it "leaves the diagonal out of the strong contacts" do
      expect(described_class.strong(matrix)).to eq(2)
    end

    it "says a thin matrix is a depth result, not a structure result" do
      expect(view(matrix: [[1.0, 0.0], [0.0, 1.0]], bins: bins.first(2)).notes.join(" "))
        .to include("depth as much as its structure")
    end

    it "reports an unbounded region as one open domain" do
      expect(described_class.domain(boundaries: [], position: 10)).to eq([nil, nil])
    end

    it "refuses a matrix that is not square, because it would have no axis" do
      expect { RbBioLab::Browser::Input.matrix(["1|0.5|0.2", "0.5|1|0.3"]) }
        .to raise_error(ArgumentError, /square/)
    end

    it "refuses a matrix with no bin coordinates" do
      expect { view(bins: [5_220_000]) }.to raise_error(ArgumentError, /bin start/)
    end

    it "says an arc is a frequency rather than a path" do
      expect(view.notes).to include(described_class::AN_ARC_IS_A_FREQUENCY)
    end
  end

  describe RbBioLab::Browser::ProteinView do
    def view(**extra)
      described_class.view(length: 480, domains: [{ name: "kinase", start: 40, stop: 300 }],
                           ptms: [{ site: 221 }], epitopes: [{ start: 101, stop: 115 }],
                           coverage: [[40, 120], [300, 480]],
                           edit_region: (121..180), **extra)
    end

    it "says in the title whether the edited region was covered at all" do
      expect(view.title).to include("the edited region is not covered")
      expect(view(edit_region: (60..90)).title).to include("the edited region is covered")
    end

    it "says an uncovered region is unmeasured rather than unchanged" do
      expect(view.notes).to include(described_class::UNCOVERED_IS_UNMEASURED)
    end

    it "sends the user to the protease rather than to a harder reading" do
      expect(view.notes.join(" ")).to include("Changing the protease is what changes that")
    end

    it "counts a residue once however many peptides covered it" do
      expect(described_class.covered_fraction([[1, 10], [5, 10]], 20)).to eq(0.5)
    end

    it "says a PTM site carries no occupancy" do
      expect(view.notes).to include(described_class::A_SITE_IS_NOT_AN_OCCUPANCY)
    end

    it "says a predicted and a measured epitope look the same on a ruler" do
      expect(view.notes).to include(described_class::AN_EPITOPE_IS_A_PREDICTION_OR_A_MEASUREMENT)
    end

    it "shows the four tracks in one order" do
      expect(view.rows.map(&:first)).to eq(%w[domains ptms epitopes coverage])
    end

    it "refuses a protein with no length" do
      expect { view(length: 0) }.to raise_error(ArgumentError, /length in residues/)
    end
  end

  describe RbBioLab::Browser::Spectrum do
    let(:peptide) { "PEPTIDEK" }

    it "calculates y1 of a C-terminal lysine from the residue masses" do
      y1 = described_class.ladder(peptide).find { |ion| ion[:name] == "y1" }
      expect(y1[:mz]).to be_within(0.0005).of(147.1128)
    end

    it "annotates a peak that matches an ion within the tolerance" do
      view = described_class.view(peaks: [[147.1128, 2400.0]], peptide: peptide)
      expect(view.title).to include("1 of 14 ion(s) matched")
    end

    it "leaves a peak outside the tolerance unannotated rather than claiming it" do
      view = described_class.view(peaks: [[147.4, 2400.0]], peptide: peptide)
      expect(view.title).to include("0 of 14")
    end

    it "says an annotation is a mass match and not an identification" do
      view = described_class.view(peaks: [[147.1128, 1.0]], peptide: peptide)
      expect(view.notes).to include(described_class::AN_ANNOTATION_IS_A_MASS_MATCH)
    end

    it "says the search database decided what could be assigned at all" do
      view = described_class.view(peaks: [[147.1128, 1.0]], peptide: peptide)
      expect(view.notes).to include(described_class::THE_DATABASE_DECIDED_WHAT_COULD_MATCH)
    end

    it "says a sparse ladder supports the assignment weakly whatever its score" do
      view = described_class.view(peaks: [[147.1128, 1.0]], peptide: peptide)
      expect(view.notes.join(" ")).to include("supports the assignment weakly")
    end

    it "lists the ions that did not match, because the gaps are the information" do
      view = described_class.view(peaks: [[147.1128, 1.0]], peptide: peptide)
      expect(view.rows.count { |row| row.last == "no" }).to eq(13)
    end

    it "refuses a residue it has no mass for rather than guessing one" do
      expect { described_class.view(peaks: [], peptide: "PEPTXDEK") }
        .to raise_error(ArgumentError, /unknown residue/)
    end

    it "refuses a spectrum with no peptide to read it against" do
      expect { described_class.view(peaks: [[100.0, 1.0]], peptide: " ") }
        .to raise_error(ArgumentError, /annotated against a peptide/)
    end

    it "takes the nearer ion where two are within tolerance of one peak" do
      ions = [{ name: "b2", series: :b, index: 2, mz: 227.1026 },
              { name: "y2", series: :y, index: 2, mz: 227.1100 }]
      matched = described_class.annotate([[227.1030, 1.0]], ions, tolerance: 0.02)
      expect(matched.first[:ion]).to eq("b2")
    end
  end

  describe RbBioLab::Browser::Input do
    it "reads a locus as a half-open range" do
      expect(described_class.locus("5225000-5230000")).to eq(5_225_000...5_230_000)
    end

    it "refuses a locus that is not a range, rather than choosing one" do
      expect { described_class.locus("5225000") }.to raise_error(ArgumentError, /start-stop/)
    end

    it "reads a single number as a span of one" do
      expect(described_class.spans(%w[221])).to eq([[221, 221]])
    end

    it "reads a layer with no value as a position" do
      expect(described_class.layers({ "guides" => "100-123" }))
        .to eq([{ kind: :guides, features: [[100, 123, nil]] }])
    end

    it "reads a peak with no intensity as a mass to draw" do
      expect(described_class.peaks(%w[147.1128])).to eq([[147.1128, 1.0]])
    end
  end

  describe "what no view in the browser does" do
    let(:every_text) do
      views = [RbBioLab::Browser::Tracks.view(cell_type: "HSPC", locus: 0...1000,
                                              layers: [{ kind: :guides,
                                                         features: [[10, 33, nil]] }]),
               RbBioLab::Browser::MethylationMap.view(reads: %w[1100], positions: [1, 2, 3, 4]),
               RbBioLab::Browser::ProteinView.view(length: 100, coverage: [[1, 50]],
                                                   edit_region: (60..70)),
               RbBioLab::Browser::Spectrum.view(peaks: [[147.1128, 1.0]], peptide: "PEPTIDEK")]
      views.flat_map { |view| [view.title] + view.rows.flatten + view.notes }
    end

    it "never prints a fold-change" do
      expect(every_text.join(" ")).not_to match(/\d+(\.\d+)?-fold/)
    end

    it "never calls a frame GPU-rendered" do
      expect(every_text.join(" ")).not_to match(/gpu[- ]render|ray[- ]trace/i)
    end

    it "reports the rasteriser honestly where it names one" do
      figure = RbBioLab::Render::Figure.new(width: 10, height: 10)
      expect(figure.device[:drawn_by]).to eq(:cpu_rasteriser)
    end
  end
end
