# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"
require "rexml/document"

RSpec.describe RbBioLab::IO do
  describe RbBioLab::IO::Fasta do
    it "reads the example target" do
      records = described_class.read(File.join(EXAMPLES, "HBB_exon1.fa"))
      expect(records.length).to eq(1)
      expect(records.first.id).to eq("HBB_exon1")
      expect(records.first.description).to match(/haemoglobin subunit beta/)
      expect(records.first.length).to eq(300)
    end

    it "reads several records" do
      records = described_class.parse(">a one\nACGT\nACGT\n>b two\nTTTT\n")
      expect(records.map(&:id)).to eq(%w[a b])
      expect(records.first.to_s).to eq("ACGTACGT")
    end

    it "rejects text that is not FASTA" do
      expect { described_class.parse("ACGT\n") }
        .to raise_error(RbBioLab::FormatError, /not FASTA/)
    end

    it "round-trips through dump and parse" do
      original = described_class.parse(">a desc\n#{"ACGT" * 40}\n")
      expect(described_class.parse(described_class.dump(original))).to eq(original)
    end

    it "writes the records to a file" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "out.fa")
        count = described_class.write(path, [RbBioLab::Sequence.new("ACGT", id: "x")])
        expect(count).to eq(1)
        expect(File.read(path)).to eq(">x\nACGT\n")
      end
    end
  end

  describe RbBioLab::IO::Genbank do
    let(:text) do
      <<~GENBANK
        LOCUS       pDEMO                  40 bp    DNA     circular SYN 26-DEC-2026
        DEFINITION  Demonstration construct.
        FEATURES             Location/Qualifiers
             promoter        1..10
                             /label="U6"
             CDS             complement(11..40)
                             /gene="EGFP"
                             /product="enhanced GFP"
        ORIGIN
                1 acgttgcaat cgaaggctta cgttgcaatc taaggttttt
        //
      GENBANK
    end

    it "reads the locus, definition and topology" do
      record = described_class.parse(text)
      expect(record.locus).to eq("pDEMO")
      expect(record.definition).to eq("Demonstration construct.")
      expect(record).to be_circular
    end

    it "reads the sequence without the line numbers" do
      record = described_class.parse(text)
      expect(record.sequence.to_s).to eq("ACGTTGCAATCGAAGGCTTACGTTGCAATCTAAGGTTTTT")
    end

    it "reads features with 0-based half-open coordinates and strand" do
      features = described_class.parse(text).features
      expect(features.map(&:kind)).to eq(%w[promoter CDS])
      expect(features.first.start).to eq(0)
      expect(features.first.stop).to eq(10)
      expect(features.last.strand).to eq(:minus)
    end

    it "reads feature qualifiers" do
      features = described_class.parse(text).features
      expect(features.first.name).to eq("U6")
      expect(features.last.name).to eq("EGFP")
    end

    it "rejects text that is not GenBank" do
      expect { described_class.parse("ACGT") }
        .to raise_error(RbBioLab::FormatError, /not GenBank/)
    end
  end
end

RSpec.describe "the v0.5 exporters" do
  let(:plasmid) do
    construct = RbBioLab::Cloning::Plasmid.new(
      "TAATACGACTCACTATAGGCCACCATGGCTGTGCTGACCTAA#{"ACGTTGCA" * 20}", name: "pExport"
    )
    construct.with_features(RbBioLab::Cloning::Elements.annotate(construct))
  end

  describe RbBioLab::IO::Genbank do
    it "writes a record that reads back unchanged" do
      text = described_class.dump(described_class.record_for(plasmid))
      parsed = described_class.parse(text)
      expect(parsed.sequence.to_s).to eq(plasmid.to_s)
      expect(parsed.locus).to eq("pExport")
      expect(parsed).to be_circular
      expect(parsed.features.map(&:name)).to eq(plasmid.features.map { |f| f.qualifiers["label"] })
    end

    it "writes 1-based inclusive coordinates, as the format uses" do
      text = described_class.dump(described_class.record_for(plasmid))
      expect(text).to include("     promoter        1..18")
    end

    it "marks a minus-strand feature as a complement" do
      reversed = RbBioLab::Cloning::Plasmid.new(
        RbBioLab::Sequence.new("TAATACGACTCACTATAG").reverse_complement.to_s + ("ACGT" * 10)
      )
      annotated = reversed.with_features(RbBioLab::Cloning::Elements.annotate(reversed))
      expect(described_class.dump(described_class.record_for(annotated))).to include("complement(")
    end

    it "writes the sequence in numbered rows of sixty bases" do
      text = described_class.dump(described_class.record_for(plasmid))
      origin = text.lines.drop_while { |line| !line.start_with?("ORIGIN") }.drop(1)
      expect(origin.first).to match(/\A {8}1 [acgt ]+\n\z/)
      expect(origin.first.scan(/[acgt]/).length).to eq(60)
    end

    it "writes a file to disk" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "construct.gb")
        described_class.write(path, described_class.record_for(plasmid))
        expect(described_class.read(path).sequence.to_s).to eq(plasmid.to_s)
      end
    end
  end

  describe RbBioLab::IO::Sbol do
    let(:document) { described_class.dump(plasmid) }

    it "writes XML a parser accepts" do
      expect { REXML::Document.new(document) }.not_to raise_error
      expect(REXML::Document.new(document).root.name).to eq("RDF")
    end

    it "carries the sequence and one sub-component per feature" do
      expect(document).to include(plasmid.to_s.downcase)
      expect(document.scan("sbol:SubComponent rdf:about").length).to eq(plasmid.features.length)
    end

    it "maps a feature kind to its Sequence Ontology term, and says when it cannot" do
      expect(described_class.role_for("promoter")).to eq("SO:0000167")
      expect(described_class.role_for("something_new")).to eq(described_class::GENERIC_ROLE)
    end

    it "marks a circular construct as circular" do
      expect(document).to include(described_class::TOPOLOGY[:circular])
      linear = RbBioLab::Cloning::Plasmid.new("ACGT" * 10, circular: false)
      expect(described_class.dump(linear)).to include(described_class::TOPOLOGY[:linear])
    end

    it "escapes a name that would break the document" do
      named = RbBioLab::Cloning::Plasmid.new("ACGT" * 10, name: "p<A&B>")
      expect { REXML::Document.new(described_class.dump(named)) }.not_to raise_error
    end
  end

  describe RbBioLab::IO::OrderSheet do
    it "chooses the scale and purification from the molecule's length" do
      expect(described_class.item(name: "p", sequence: "A" * 20).kind).to eq(:primer)
      expect(described_class.item(name: "p", sequence: "A" * 120).kind).to eq(:long_oligo)
      expect(described_class.item(name: "p", sequence: "A" * 1_000).kind).to eq(:gblock)
      expect(described_class.item(name: "p", sequence: "A" * 5_000).kind).to eq(:gene)
    end

    it "writes a header and one row per molecule" do
      items = [described_class.item(name: "a", sequence: "ACGT" * 10),
               described_class.item(name: "b", sequence: "ACGT" * 60)]
      lines = described_class.dump(items).lines
      expect(lines.first.chomp.split(",")).to eq(described_class::COLUMNS)
      expect(lines.length).to eq(3)
    end

    it "quotes a value that holds a comma" do
      item = described_class.item(name: "a", sequence: "ACGT", notes: "Tm 60 °C, plus strand")
      expect(described_class.dump([item])).to include('"Tm 60 °C, plus strand"')
    end

    it "takes its rows from a donor plan and from a primer pair" do
      locus = RbBioLab::Sequence.new("ATGGCTGTGCTGACCGGCAAGTTCGAGCGT" * 40)
      guide = RbBioLab::Design::GuideFinder.new.candidates(locus)
                                           .find { |candidate| candidate.cut_site > 300 }
      plan = RbBioLab::Design::Donor.design(
        locus, guide: guide,
               edit: RbBioLab::Design::Donor.substitution(position: guide.cut_site, to: "A")
      )
      pair = RbBioLab::Cloning::Primer.pair(locus.to_s, around: guide.cut_site)
      rows = [described_class.for_donor(plan)] + described_class.for_primers(pair, prefix: "check")
      expect(rows.map(&:name)).to eq(["donor-substitution-#{guide.cut_site + 1}", "check-F", "check-R"])
      expect(rows.first.purification).to eq("PAGE")
      expect(rows.last.notes).to match(/Tm /)
    end
  end
end
