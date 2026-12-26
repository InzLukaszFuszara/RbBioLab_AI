# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::IO::Fastq do
  let(:text) { "@read1 first\nACGTAC\n+\nIIIII!\n@read2\nTTTTTT\n+\nIIIIII\n" }

  it "reads the bases and the quality scores of every record" do
    reads = described_class.parse(text)
    expect(reads.map(&:id)).to eq(%w[read1 read2])
    expect(reads.first.bases).to eq("ACGTAC")
    expect(reads.first.qualities.last).to eq(0)
  end

  it "reports the mean quality and whether every base clears a floor" do
    read = described_class.parse(text).first
    expect(read.mean_quality).to eq(33.33)
    expect(read).not_to be_clean(minimum: 20)
    expect(described_class.parse(text).last).to be_clean(minimum: 20)
  end

  it "trims a read at the first base below the floor" do
    expect(described_class.parse(text).first.trimmed(minimum: 20).bases).to eq("ACGTA")
  end

  it "refuses a truncated record and a mismatched quality line" do
    expect { described_class.parse("@r\nACGT\n+\n") }
      .to raise_error(RbBioLab::FormatError, /truncated/)
    expect { described_class.parse("@r\nACGT\n+\nII\n") }
      .to raise_error(RbBioLab::FormatError, /4 base\(s\) and 2 quality/)
  end

  it "refuses scores that cannot be Phred+33 rather than guessing the encoding" do
    expect { described_class.parse("@r\nACGT\n+\nhhhh\n") }
      .to raise_error(RbBioLab::FormatError, /not Phred\+33/)
  end

  it "writes what it read" do
    expect(described_class.dump(described_class.parse(text))).to eq(text.sub(" first", " first"))
  end
end

RSpec.describe RbBioLab::Assay::Alignment do
  it "aligns a deletion as a gap in the query" do
    pair = described_class.global("ACGTACGTAA", "ACGTCGTAA")
    expect(pair.query).to eq("ACGT-CGTAA")
    expect(pair.deleted).to eq(1)
    expect(pair.net).to eq(-1)
  end

  it "aligns an insertion as a gap in the reference" do
    pair = described_class.global("ACGTACGT", "ACGTTTACGT")
    expect(pair.inserted).to eq(2)
    expect(pair.net).to eq(2)
  end

  it "counts a substitution without opening a gap" do
    pair = described_class.global("ACGTACGT", "ACGTTCGT")
    expect(pair).not_to be_indel
    expect(pair.mismatches).to eq(1)
  end

  it "keeps one long deletion whole instead of splitting it into several" do
    pair = described_class.global("ACGTTTTTTTTTACGT", "ACGTACGT")
    expect(pair.query.scan(/-+/).length).to eq(1)
    expect(pair.deleted).to eq(8)
    expect(pair.net).to eq(-8)
  end

  it "refuses an empty sequence" do
    expect { described_class.global("", "ACGT") }
      .to raise_error(RbBioLab::SequenceError, /empty/)
  end
end

RSpec.describe RbBioLab::Assay::Amplicon do
  let(:amplicon) { "ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGGACTTGCAATTGGCCAAGGTTCCAAGG" }
  let(:cut) { 30 }

  def reads_for(counts)
    counts.flat_map { |bases, count| Array.new(count) { bases } }
  end

  it "counts an edit only when it falls inside the quantification window" do
    inside = amplicon[0, 28] + amplicon[31..]
    outside = amplicon[0, 60] + amplicon[63..]
    report = described_class.analyse(reads_for({ amplicon => 60, inside => 30, outside => 10 }),
                                     amplicon: amplicon, cut_site: cut)
    expect(report.modified).to eq(30)
    expect(report.efficiency).to eq(0.3)
  end

  it "separates homology-directed repair from end joining" do
    donor = "#{amplicon[0, 30]}AAA#{amplicon[30..]}"
    report = described_class.analyse(
      reads_for({ amplicon => 50, donor => 30, amplicon[0, 28] + amplicon[31..] => 20 }),
      amplicon: amplicon, cut_site: cut, donor: donor
    )
    expect(report.hdr).to eq(30)
    expect(report.hdr_fraction).to eq(0.3)
    expect(report.nhej_fraction).to eq(0.2)
  end

  it "reports the indel spectrum as net length change against reads" do
    report = described_class.analyse(
      reads_for({ amplicon => 10, amplicon[0, 28] + amplicon[31..] => 6,
                  "#{amplicon[0, 30]}T#{amplicon[30..]}" => 4 }),
      amplicon: amplicon, cut_site: cut
    )
    expect(report.spectrum).to eq({ -3 => 6, 1 => 4 })
    expect(report.frameshift_fraction).to eq(0.4)
  end

  it "discards reads too short or too poor to carry a result" do
    short = RbBioLab::IO::Fastq::Read.new(id: "s", qualities: Array.new(10, 40),
                                          sequence: RbBioLab::Sequence.new(amplicon[0, 10]))
    poor = RbBioLab::IO::Fastq::Read.new(id: "p", qualities: Array.new(amplicon.length, 5),
                                         sequence: RbBioLab::Sequence.new(amplicon))
    report = described_class.analyse([short, poor], amplicon: amplicon, cut_site: cut)
    expect(report.analysed).to eq(0)
    expect(report.discarded).to eq(2)
  end

  it "says a small run is a pilot rather than a rate" do
    report = described_class.analyse(reads_for({ amplicon => 40 }), amplicon: amplicon, cut_site: cut)
    expect(report.warnings.first).to match(/this is a pilot, not a rate/)
  end

  it "flags a window full of substitutions, which a nuclease does not make" do
    substituted = amplicon.dup.tap { |bases| bases[cut] = bases[cut] == "A" ? "C" : "A" }
    report = described_class.analyse(reads_for({ amplicon => 50, substituted => 50 }),
                                     amplicon: amplicon, cut_site: cut)
    expect(report.warnings.join).to match(/carry only substitutions in the window/)
  end

  it "refuses a cut site outside the amplicon" do
    expect { described_class.analyse([], amplicon: amplicon, cut_site: 500) }
      .to raise_error(RbBioLab::SequenceError, /outside the #{amplicon.length} base amplicon/)
  end
end

RSpec.describe RbBioLab::Assay::Sanger do
  let(:table) { "scan,G,A,T,C\n0,10,900,20,30\n1,800,10,10,10\n2,5,5,900,5\n" }

  it "calls each scan's base from its tallest channel" do
    trace = described_class.parse_table(table, "trace")
    expect(trace.bases).to eq("AGT")
    expect(trace.length).to eq(3)
  end

  it "gives the four channel proportions at a base, which TIDE decomposes" do
    trace = described_class.parse_table(table)
    expect(trace.proportions(0)[:A]).to eq(0.9375)
    expect(trace.proportions(0).values.sum).to be_within(0.001).of(1.0)
  end

  it "reads an ABIF file's channels, base calls and peak positions" do
    trace = described_class.parse(abif_fixture, "fixture.ab1")
    expect(trace.source).to eq(:abif)
    expect(trace.bases).to eq("GATCGA")
    expect(trace.channel(:A)).to eq([100, 101, 102, 103, 104, 105])
    expect(trace.column(2)[:T]).to eq(202)
  end

  it "refuses a file that is not ABIF and names the channel it does not have" do
    expect { described_class.parse("not a trace") }
      .to raise_error(RbBioLab::FormatError, /no ABIF magic/)
    expect { described_class.parse_table(table).channel(:U) }
      .to raise_error(RbBioLab::UnknownComponentError, /no U channel/)
  end

  it "refuses a table with no rows" do
    expect { described_class.parse_table("scan,G,A,T,C\n") }
      .to raise_error(RbBioLab::FormatError, /no rows/)
  end

  # A minimal ABIF file: header, root directory entry, six entries and their
  # data. Built here rather than committed, so the reader is tested against the
  # format and not against one instrument's file.
  def abif_fixture
    channels = (0..3).map { |index| (0...6).map { |scan| (index * 100) + scan }.pack("n*") }
    blobs = channels + ["GATCGA", [0, 1, 2, 3, 4, 5].pack("n*")]
    positions = abif_positions(blobs)
    entries = channels.each_with_index.map do |blob, index|
      abif_entry("DATA", 9 + index, blob, positions[index])
    end
    entries << abif_entry("PBAS", 1, blobs[4], positions[4])
    entries << abif_entry("PLOC", 1, blobs[5], positions[5])
    root = abif_entry("tdir", 1, "", 128, count: 6, size: 6 * described_class::ENTRY_SIZE)

    header = "ABIF#{[101].pack("n")}#{root}"
    header + ("\0" * (128 - header.bytesize)) + entries.join + blobs.join
  end

  # Where each blob is written, after the header and the directory.
  def abif_positions(blobs)
    offset = 128 + (6 * described_class::ENTRY_SIZE)
    blobs.inject([offset]) { |list, blob| list << (list.last + blob.bytesize) }[0..-2]
  end

  # One 28-byte ABIF directory entry.
  def abif_entry(tag, number, blob, position, count: nil, size: nil)
    [tag, number, 4, 2, count || blob.bytesize, size || blob.bytesize, position, 0].pack("a4NnnNNNN")
  end
end

RSpec.describe RbBioLab::Assay::Tide do
  let(:sequence) { "ACGTTGCAACCGGTTACGATCGATCGGATCCAATTGGCCATTACGGACTTGCAATTGGCCAAGGTTCCAAGGTTACGT" * 2 }
  let(:cut) { 40 }
  let(:control) { trace_for { |base, _| channel_values(base) } }

  # A trace where the pool is +fraction+ of an indel of +size+ past the cut.
  def mixture(size:, fraction:)
    trace_for do |base, index|
      next channel_values(base) if index < cut

      blended(base, sequence[index - size] || "A", fraction)
    end
  end

  def trace_for(&block)
    rows = sequence.each_char.with_index.map { |base, index| ([0] + block.call(base, index)).join(",") }
    RbBioLab::Assay::Sanger.parse_table((["scan,G,A,T,C"] + rows).join("\n"), "trace")
  end

  def channel_values(base)
    RbBioLab::Assay::Sanger::CHANNELS.map { |channel| channel.to_s == base ? 900 : 20 }
  end

  def blended(base, other, fraction)
    RbBioLab::Assay::Sanger::CHANNELS.map do |channel|
      value = 10.0
      value += 900 * (1 - fraction) if channel.to_s == base
      value += 900 * fraction if channel.to_s == other
      value.round
    end
  end

  it "recovers the indel size and the fraction of the pool carrying it" do
    result = described_class.decompose(control: control, sample: mixture(size: -2, fraction: 0.4),
                                       cut_base: cut, range: (-5..5))
    expect(result.ranked.first.first).to eq(-2)
    expect(result.efficiency).to be_within(0.05).of(0.4)
    expect(result).to be_reliable
  end

  it "reports an unedited sample as unedited" do
    result = described_class.decompose(control: control, sample: control, cut_base: cut, range: (-5..5))
    expect(result.unmodified).to be_within(0.05).of(1.0)
    expect(result.efficiency).to be < 0.05
  end

  it "counts a three base indel as in frame and a two base indel as a frameshift" do
    shifted = described_class.decompose(control: control, sample: mixture(size: -3, fraction: 0.5),
                                        cut_base: cut, range: (-5..5))
    expect(shifted.frameshift).to be < 0.1
  end

  it "refuses to call a sample whose trace disagrees upstream of the cut" do
    whole = trace_for { |base, index| blended(base, sequence[index - 2] || "A", 0.4) }
    result = described_class.decompose(control: control, sample: whole, cut_base: cut, range: (-5..5))
    expect(result).not_to be_reliable
    expect(result.warnings.first).to match(/disagree upstream of the cut/)
  end

  it "says when a fraction sits at the edge of the range it was given" do
    result = described_class.decompose(control: control, sample: mixture(size: -5, fraction: 0.4),
                                       cut_base: cut, range: (-5..5))
    expect(result.warnings.join).to match(/edge of the/)
  end

  it "reports the fit quality with the fractions" do
    result = described_class.decompose(control: control, sample: mixture(size: -2, fraction: 0.4),
                                       cut_base: cut, range: (-5..5))
    expect(result.fit).to be > 0.9
    expect(result.notes.join).to match(/Brinkman/)
  end
end

RSpec.describe RbBioLab::Assay::MismatchCleavage do
  it "works the indel fraction out of the cleaved fraction" do
    result = described_class.quantify(parent: 1000.0, cleaved: [250.0, 250.0])
    expect(result.cleaved_fraction).to eq(0.3333)
    expect(result.indel_fraction).to eq(0.1835)
  end

  it "says when the number is outside the range the assay can quantify" do
    expect(described_class.quantify(parent: 2000.0, cleaved: [20.0, 18.0]).warnings.first)
      .to match(/outside the assay's usable range/)
    expect(described_class.quantify(parent: 1000.0, cleaved: [250.0, 250.0])).to be_quantitative
  end

  it "warns when only one cleavage product was measured" do
    expect(described_class.quantify(parent: 1000.0, cleaved: [400.0]).warnings.join)
      .to match(/both products of the cut/)
  end

  it "always states what the assay cannot see" do
    expect(described_class.quantify(parent: 1000.0, cleaved: [250.0, 250.0]).warnings.last)
      .to match(/cannot see an indel shared by every allele/)
  end

  it "says that Surveyor reads a single-base mismatch poorly" do
    expect(described_class.quantify(parent: 1000.0, cleaved: [250.0, 250.0], enzyme: :surveyor)
             .notes.first).to match(/under-reports base editing/)
  end

  it "refuses an empty lane, a negative band and an enzyme it does not know" do
    expect { described_class.quantify(parent: 0.0, cleaved: [0.0]) }
      .to raise_error(RbBioLab::SequenceError, /lane is empty/)
    expect { described_class.quantify(parent: 100.0, cleaved: [-5.0]) }
      .to raise_error(RbBioLab::SequenceError, /cannot be negative/)
    expect { described_class.quantify(parent: 100.0, cleaved: [50.0], enzyme: :cel1) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown mismatch-cleavage enzyme/)
  end
end

RSpec.describe RbBioLab::Assay::EmpiricalOffTarget do
  let(:table) do
    "chromosome,start,strand,sequence,mismatches,reads,gene\n" \
      "chr11,5226000,+,GTAACGGCAGACTTCTCCTC,0,4200,HBB\n" \
      "chr2,118000,-,GTAACGGCAGACTTCTCCTA,1,320,BCL11A\n" \
      "chr7,900000,+,GTAACGGCAGACTTCTCAAA,3,8,\n"
  end

  it "takes the site matching the guide as the intended one" do
    import = described_class.parse(:guide_seq, table, guide: "GTAACGGCAGACTTCTCCTC")
    expect(import.on_target.locus).to eq("chr11:5226001")
    expect(import.off_target_count).to eq(2)
  end

  it "ranks the measured sites by their evidence" do
    import = described_class.parse(:guide_seq, table)
    expect(import.ranked.map(&:reads)).to eq([320, 8])
  end

  it "reads a tab-separated table as readily as a comma-separated one" do
    import = described_class.parse(:guide_seq, table.tr(",", "\t"))
    expect(import.sites.length).to eq(3)
  end

  it "leaves a site below a thousandth of the on-target signal as background" do
    faint = table.sub("3,8,", "3,1,")
    import = described_class.parse(:guide_seq, faint, guide: "GTAACGGCAGACTTCTCCTC")
    expect(import.ranked.map(&:locus)).to eq(["chr2:118001"])
  end

  it "says what the assay cannot see" do
    expect(described_class.parse(:circle_seq, table).warnings.first)
      .to match(/Cell-free, so it reports sites that chromatin never exposes/)
    expect(described_class.parse(:rhampseq, table).warnings.first)
      .to match(/cannot discover one/)
  end

  it "names the sites that fall in a gene" do
    expect(described_class.parse(:guide_seq, table).warnings.join)
      .to match(/2 of 3 site\(s\) fall in a gene/)
  end

  it "separates confirmed predictions from sites no prediction named" do
    import = described_class.parse(:guide_seq, table, guide: "GTAACGGCAGACTTCTCCTC")
    comparison = described_class.compare(import, [{ sequence: "GTAACGGCAGACTTCTCCTA" },
                                                  { sequence: "GTAACGGCAGACTTCTGGGG" }])
    expect(comparison[:confirmed].length).to eq(1)
    expect(comparison[:unconfirmed].length).to eq(1)
    expect(comparison[:unpredicted].map(&:locus)).to eq(["chr7:900001"])
  end

  it "refuses an unknown assay and an empty table" do
    expect { described_class.parse(:chip_seq, table) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown off-target assay/)
    expect { described_class.parse(:guide_seq, "chromosome,start\n") }
      .to raise_error(RbBioLab::FormatError, /no rows/)
  end
end

RSpec.describe RbBioLab::Assay::Structural do
  let(:cut_sites) { [{ chromosome: "chr11", position: 5_226_050 }] }

  def alignments(ordinary: 200, deletions: 12, translocations: 5)
    rows = Array.new(ordinary) { { chromosome: "chr11", start: 5_226_000, stop: 5_226_200 } }
    rows += Array.new(deletions) do
      { chromosome: "chr11", start: 5_226_000, stop: 5_226_100, mate_start: 5_231_000 }
    end
    rows + Array.new(translocations) do
      { chromosome: "chr11", start: 5_226_010, mate_chromosome: "chr2", mate_start: 60_000 }
    end
  end

  it "finds a deletion too long for an amplicon to carry" do
    report = described_class.detect(alignments, cut_sites: cut_sites)
    finding = report.of(:large_deletion).first
    expect(finding.reads).to eq(12)
    expect(finding.span).to be >= described_class::LARGE_DELETION
  end

  it "finds reads whose halves land on different chromosomes" do
    report = described_class.detect(alignments, cut_sites: cut_sites)
    expect(report.of(:translocation).first.partner).to eq("chr2")
  end

  it "treats a blank mate column as an unsplit read, not another chromosome" do
    rows = [{ chromosome: "chr11", start: 5_226_000, stop: 5_226_200, mate_chromosome: "" }]
    expect(described_class.detect(rows, cut_sites: cut_sites).findings).to be_empty
  end

  it "says that an amplicon rate measured on this sample is an underestimate" do
    report = described_class.detect(alignments, cut_sites: cut_sites)
    expect(report).to be_hides_alleles
    expect(report.warnings.first).to match(/is an underestimate/)
  end

  it "finds donor sequence left at the cut site" do
    donor = "TTTTGGGGCCCCAAAATTTTGGGGCCCCAAAATTTTGGGGCC"
    rows = alignments + Array.new(4) { { chromosome: "chr11", start: 5_226_010, sequence: donor } }
    expect(described_class.detect(rows, cut_sites: cut_sites, donor: donor)
             .of(:vector_integration).first.reads).to eq(4)
  end

  it "calls a thinly supported event a candidate" do
    report = described_class.detect(alignments(translocations: 2), cut_sites: cut_sites)
    expect(report.of(:translocation).first).not_to be_called
    expect(report.warnings.join).to match(/candidates, not findings/)
  end

  it "says plainly when nothing was examined" do
    expect(described_class.detect([], cut_sites: cut_sites).warnings.join)
      .to match(/nothing here rules a structural event out/)
  end
end

RSpec.describe RbBioLab::Assay::Response do
  describe ".p53" do
    it "calls the pathway active when most measured targets rose" do
      report = described_class.p53({ "CDKN1A" => 3.1, "MDM2" => 2.2, "GADD45A" => 1.1, "BBC3" => 1.8 })
      expect(report).to be_active
      expect(report.raised).to eq(3)
    end

    it "treats no response in a pool that edited as the finding, not the absence of one" do
      report = described_class.p53({ "CDKN1A" => 1.0, "MDM2" => 1.1, "GADD45A" => 0.9 })
      expect(report).not_to be_active
      expect(report.warnings.first).to match(/Sequence TP53 before expanding this pool/)
    end

    it "says a pool that lost half its cells is a selected population" do
      report = described_class.p53({ "CDKN1A" => 1.0, "MDM2" => 1.0, "GADD45A" => 1.0 }, viability: 0.4)
      expect(report).to be_selected
      expect(report.warnings.join).to match(/selected population/)
    end

    it "calls a one-gene read-out weak" do
      expect(described_class.p53({ "CDKN1A" => 4.0 }).warnings.join)
        .to match(/the pathway call is weak below three/)
    end

    it "refuses to call the pathway from genes that were not measured" do
      expect { described_class.p53({ "GAPDH" => 1.0 }) }
        .to raise_error(RbBioLab::UnknownComponentError, /none of the p53 targets were measured/)
    end
  end

  describe ".immunity" do
    it "reports the fraction of adults with antibodies and with reactive T cells" do
      report = described_class.immunity(:SpCas9)
      expect(report.antibodies).to eq(0.58)
      expect(report.worst).to eq(0.67)
      expect(report.notes.join).to match(/Charlesworth/)
    end

    it "says immunity matters in the body and mostly does not ex vivo" do
      expect(described_class.immunity(:SaCas9, route: :in_vivo).warnings.first)
        .to match(/will be cleared/)
      expect(described_class.immunity(:SaCas9).warnings.first)
        .to match(/edited ex vivo and washed/)
    end

    it "refuses a nuclease it has no data for rather than guessing" do
      expect { described_class.immunity(:Cas13) }
        .to raise_error(RbBioLab::UnknownComponentError, /no immunity data/)
    end
  end

  describe ".mosaicism" do
    it "says what fraction each genotype makes up" do
      report = described_class.mosaicism({ "wt" => 40, "-3" => 35, "+1" => 25 })
      expect(report.genotype_count).to eq(3)
      expect(report.genotypes["wt"]).to eq(0.4)
      expect(report.dominant).to eq("wt")
    end

    it "says a mosaic pool cannot carry a phenotype on its own" do
      report = described_class.mosaicism({ "wt" => 40, "-3" => 35, "+1" => 25 })
      expect(report).not_to be_clonal
      expect(report.warnings.first).to match(/belongs to the mixture and not to the edit/)
    end

    it "calls a pool clonal once one genotype is above ninety per cent" do
      report = described_class.mosaicism({ "-3" => 95, "wt" => 5 })
      expect(report).to be_clonal
      expect(report.warnings).to be_empty
    end

    it "refuses an empty pool" do
      expect { described_class.mosaicism({ "wt" => 0 }) }
        .to raise_error(RbBioLab::SequenceError, /no alleles to assess/)
    end
  end
end

RSpec.describe RbBioLab::Assay::Functional do
  it "reports the fold change, the spread and the effect size" do
    summary = described_class.summarise(edited: [2.0, 2.1, 1.9, 2.0], control: [1.0, 1.1, 0.9, 1.0])
    expect(summary.fold_change).to eq(2.0)
    expect(summary.direction).to eq(:up)
    expect(summary.effect_size).to be > 2.0
    expect(summary).to be_separated
  end

  it "uses Welch's t, because the two groups rarely share a variance" do
    summary = described_class.summarise(edited: [2.0, 4.0, 6.0], control: [1.0, 1.05, 0.95])
    expect(summary.notes.join).to match(/Welch's t is used/)
    expect(summary.t_statistic).to be_within(0.01).of(described_class.welch([2.0, 4.0, 6.0],
                                                                            [1.0, 1.05, 0.95]))
  end

  it "withholds a p-value below three replicates and points at the effect size" do
    expect(described_class.summarise(edited: [2.0, 2.2], control: [1.0, 1.1]).warnings.first)
      .to match(/no p-value is reported/)
  end

  it "says when the spread inside a group is as large as the difference between them" do
    expect(described_class.summarise(edited: [1.0, 3.0, 2.0], control: [1.8, 2.2, 2.0]).warnings.join)
      .to match(/not a separation/)
  end

  it "says that cells are not replicates for a single-cell readout" do
    expect(described_class.summarise(edited: [0.4, 0.45, 0.5], control: [0.1, 0.12, 0.08],
                                     readout: :single_cell).warnings.join)
      .to match(/replicates must be wells or animals/)
  end

  it "reports no fold change when the control is zero rather than dividing by it" do
    expect(described_class.summarise(edited: [2.0, 2.1, 1.9], control: [0.0, 0.0, 0.0]).fold_change)
      .to be_nil
  end

  it "refuses a group of one and a readout it does not know" do
    expect { described_class.summarise(edited: [2.0], control: [1.0, 1.1]) }
      .to raise_error(RbBioLab::SequenceError, /not replicated/)
    expect { described_class.summarise(edited: [2.0, 2.1], control: [1.0, 1.1], readout: :survival) }
      .to raise_error(RbBioLab::UnknownComponentError, /unknown readout/)
  end
end
