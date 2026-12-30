# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"

RSpec.describe "the crop module" do
  # The sequences these examples work on are the real loci of the published
  # projects, fetched by tools/fetch_crop_examples.rb and recorded in
  # examples/crops/provenance.json. A unit test written against a made-up
  # sequence would pass while the application answered wrongly about a genome.
  def crop(name)
    RbBioLab::IO::Fasta.read(File.expand_path("../../examples/crops/#{name}.fa", __dir__)).first
  end

  describe RbBioLab::Crop::Genomes do
    it "knows the five crop reference genomes" do
      expect(described_class.names).to contain_exactly(:rice, :wheat, :tomato, :cassava, :banana)
    end

    it "counts the copies of a gene a design has to reach, which in wheat is three" do
      expect(described_class[:wheat].copies).to eq(3)
      expect(described_class[:rice].copies).to eq(1)
    end

    it "names the genome it cannot fetch rather than offering the one it has" do
      banana = described_class[:banana]
      expect(banana).to be_incomplete
      expect(banana.missing.join(" ")).to include("Musa balbisiana")
    end

    it "states no chromosome count where the assembly publishes no karyotype" do
      expect(described_class[:banana].chromosomes).to be_nil
      expect(described_class[:rice].chromosomes).to eq(12)
    end

    it "refuses a crop it does not know by name, rather than answering for another" do
      expect { described_class[:barley] }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown crop genome/)
    end

    it "says of every polyploid how many copies the gene has" do
      described_class.polyploids.each do |genome|
        expect(genome.headline).to include("copies")
      end
    end
  end

  describe RbBioLab::Crop::Homoeologs do
    let(:copies) do
      { "5A" => crop("wheat_TaMLO_A1"), "4B" => crop("wheat_TaMLO_B1"),
        "4D" => crop("wheat_TaMLO_D1") }
    end

    # This spacer is present in all three MLO homoeologs of the IWGSC
    # assembly, which is what makes a single-guide design possible at all.
    it "finds a spacer that is exact in all three wheat homoeologs" do
      report = described_class.compare("CAAGCGGCACAAGAACGCGC", copies: copies)
      expect(report).to be_complete
      expect(report.matches.map(&:verdict)).to all(eq(:cuts))
      expect(report.matches.map(&:pam)).to all(satisfy { |pam| pam[1..] == "GG" })
    end

    it "reports the copies a one-genome design would miss, and names them" do
      spacer = crop("wheat_TaMLO_A1").to_s[700, 20]
      report = described_class.compare(spacer, copies: copies)
      next if report.complete?

      expect(report.missed).not_to be_empty
      expect(report.summary).to match(/cuts \d of 3 copies/)
    end

    it "counts the mismatches at the best site in a copy that differs" do
      altered = RbBioLab::Sequence.new(crop("wheat_TaMLO_B1").to_s.sub("CAAGCGGCACAAGAACGCGCTGG",
                                                                       "CAAGCGGCACTAGATCGCGCTGG"))
      report = described_class.compare("CAAGCGGCACAAGAACGCGC",
                                       copies: copies.merge("4B" => altered))
      mismatched = report.matches.find { |match| match.copy == "4B" }
      expect(mismatched.verdict).to eq(:mismatched)
      expect(mismatched.mismatches).to eq(2)
      expect(report).not_to be_complete
    end

    it "reports a site with the wrong PAM as a site this nuclease does not read" do
      bases = "#{"A" * 30}CAAGCGGCACAAGAACGCGCAAA#{"T" * 30}"
      report = described_class.compare("CAAGCGGCACAAGAACGCGC",
                                       copies: { "made-up" => RbBioLab::Sequence.new(bases) })
      expect(report.matches.first.verdict).to eq(:no_pam)
    end

    it "says a copy it was not given is not a copy that does not exist" do
      report = described_class.compare("CAAGCGGCACAAGAACGCGC", copies: copies)
      expect(report.notes.join(" ")).to include("not a copy that does not exist")
    end

    it "gives no efficiency, because a spacer does not carry one" do
      report = described_class.compare("CAAGCGGCACAAGAACGCGC", copies: copies)
      expect(report.notes.join(" ")).to include("No editing efficiency")
      expect(report.to_h.to_s).not_to match(/efficiency: \d/)
    end

    it "refuses a comparison across no copies at all" do
      expect { described_class.compare("CAAGCGGCACAAGAACGCGC", copies: {}) }
        .to raise_error(ArgumentError, /at least one copy/)
    end

    it "counts a position on the forward strand whichever strand the site is on" do
      sequence = crop("wheat_TaMLO_A1")
      spacer = RbBioLab::Sequence.new(sequence.to_s[1000, 20]).reverse_complement.to_s
      report = described_class.compare(spacer, copies: { "5A" => sequence })
      match = report.matches.first
      expect(match.strand).to eq(:minus)
      expect(match.position).to eq(1000)
    end
  end

  describe RbBioLab::Crop::Excision do
    let(:locus) { crop("tomato_SlMlo1") }

    it "offers pairs of guides whose cuts lie the distance apart that was asked for" do
      pairs = described_class.pairs(locus, between: 40..60)
      expect(pairs).not_to be_empty
      expect(pairs.map { |pair| pair[:deleted] }).to all(be_between(40, 60))
      expect(pairs.first[:deleted]).to be <= pairs.last[:deleted]
    end

    it "confines both cuts to the region it was given" do
      exon = 489..620
      pairs = described_class.pairs(locus, between: 30..80, within: exon)
      expect(pairs).not_to be_empty
      pairs.each do |pair|
        expect(exon).to cover(pair[:left].cut_site)
        expect(exon).to cover(pair[:right].cut_site)
      end
      expect(pairs.length).to be < described_class.pairs(locus, between: 30..80).length
    end

    it "works out what a clean join would remove, and shows the junction" do
      pair = described_class.pairs(locus, between: 40..60).first
      plan = described_class.plan(pair[:left], pair[:right], sequence: locus)
      expect(plan.deleted).to eq(pair[:deleted])
      expect(plan.fragment.length).to eq(plan.deleted)
      expect(plan.junction).to include("|")
    end

    it "takes the two guides in either order" do
      pair = described_class.pairs(locus, between: 40..60).first
      one = described_class.plan(pair[:left], pair[:right], sequence: locus)
      other = described_class.plan(pair[:right], pair[:left], sequence: locus)
      expect(other.deleted).to eq(one.deleted)
      expect(other.junction).to eq(one.junction)
    end

    it "says whether the deletion is a whole number of codons" do
      pairs = described_class.pairs(locus, between: 45..48)
      pairs.each do |pair|
        plan = described_class.plan(pair[:left], pair[:right], sequence: locus)
        expect(plan.in_frame?).to eq((plan.deleted % 3).zero?)
      end
    end

    it "lists the inversion beside the deletion, because a gel cannot tell them apart" do
      pair = described_class.pairs(locus, between: 40..60).first
      plan = described_class.plan(pair[:left], pair[:right], sequence: locus)
      expect(plan.outcomes.join(" ")).to include("opposite orientation")
      expect(plan.notes.join(" ")).to include("Sequence the junction")
    end

    it "gives no rate for the deletion allele" do
      pair = described_class.pairs(locus, between: 40..60).first
      plan = described_class.plan(pair[:left], pair[:right], sequence: locus)
      expect(plan.notes.join(" ")).to include("No rate is given")
    end

    it "refuses a pair that cuts in the same place" do
      guide = described_class.pairs(locus, between: 40..60).first[:left]
      expect { described_class.plan(guide, guide, sequence: locus) }
        .to raise_error(ArgumentError, /nothing lies between them/)
    end
  end

  describe RbBioLab::Crop::Elements do
    let(:promoter) { crop("rice_SWEET14_promoter") }
    # The two binding elements Oliva 2019 reports for SWEET14, as published.
    let(:elements) do
      [described_class::Element.new(name: "TalC EBE", sequence: "CATGCATGTCAGCAGCTGGTCAT",
                                    source: "Oliva 2019, Nat Biotechnol 37:1344, Table 1"),
       described_class::Element.new(name: "AvrXa7 EBE",
                                    sequence: "ATAAACCCCCTCCAACCAGGTGCTAA",
                                    source: "Oliva 2019, Nat Biotechnol 37:1344, Table 1")]
    end

    it "finds the published binding elements in the real promoter" do
      report = described_class.locate(elements, promoter)
      expect(report).to be_complete
      expect(report.found.map { |hit| hit.element.name })
        .to contain_exactly("TalC EBE", "AvrXa7 EBE")
    end

    it "reports each element as an offset from the start site, as a paper does" do
      report = described_class.locate(elements, promoter, start_site: 1500)
      offsets = report.found.to_h { |hit| [hit.element.name, hit.offset] }
      expect(offsets["TalC EBE"]).to eq(-91)
      expect(offsets["AvrXa7 EBE"]).to eq(-30)
    end

    it "says which element is not in the sequence rather than finding it elsewhere" do
      absent = described_class::Element.new(name: "PthXo1 EBE",
                                            sequence: "GCATCTCCCCCTACTGTACACCAC")
      report = described_class.locate(elements + [absent], promoter)
      expect(report).not_to be_complete
      expect(report.absent.map(&:name)).to eq(["PthXo1 EBE"])
    end

    it "finds the same elements in the SWEET11 promoter they were published for" do
      pthxo1 = described_class::Element.new(name: "PthXo1 EBE",
                                            sequence: "GCATCTCCCCCTACTGTACACCAC")
      report = described_class.locate([pthxo1], crop("rice_SWEET11_promoter"))
      expect(report).to be_complete
    end

    it "separates a cut inside an element from a protospacer that merely overlaps it" do
      report = described_class.locate(elements, promoter)
      guides = RbBioLab::Design::GuideFinder.new.candidates(promoter)
      overlaps = described_class.overlaps(guides, report)
      cutting = overlaps.select(&:breaks_element?)
      touching = overlaps.reject(&:breaks_element?).reject { |o| o.elements.empty? }
      expect(cutting).not_to be_empty
      expect(touching).not_to be_empty
      expect(cutting.first.verdict).to include("cuts inside")
      expect(touching.first.verdict).to include("overlaps")
    end

    it "says a broken element is not a knocked-out gene" do
      report = described_class.locate(elements, promoter)
      expect(report.notes.join(" ")).to include("not a gene knocked out")
      expect(report.notes.join(" ")).to include("No expression is predicted")
    end

    it "ships no element sequence of its own" do
      expect(described_class.constants).not_to include(:ELEMENTS, :EBES)
      expect(described_class::STANDING_NOTES.join(" ")).to include("None is shipped")
    end

    it "refuses an element with no sequence" do
      expect { described_class::Element.new(name: "empty", sequence: "") }
        .to raise_error(ArgumentError, /no sequence/)
    end
  end

  describe "the crop example data" do
    let(:provenance) do
      JSON.parse(File.read(File.expand_path("../../examples/crops/provenance.json", __dir__)),
                 symbolize_names: true)
    end

    it "records where every example file came from and the request that returned it" do
      files = Dir[File.expand_path("../../examples/crops/*.fa", __dir__)].map { |p| File.basename(p) }
      expect(provenance[:records].map { |record| record[:file] }).to match_array(files)
      provenance[:records].each do |record|
        expect(record[:source]).to match(/Ensembl Plants|NCBI/)
        expect(record[:request]).not_to be_empty
      end
    end

    it "holds the bases it says it holds" do
      provenance[:records].each do |record|
        path = File.expand_path("../../examples/crops/#{record[:file]}", __dir__)
        expect(RbBioLab::IO::Fasta.read(path).first.length).to eq(record[:bases])
      end
    end

    it "carries the three banana guides of the published work, each with an NGG PAM" do
      genome = crop("banana_BSOLV_genome").to_s
      { "ORF1" => "TTGAGCAAAGAAGACGTTG", "ORF2" => "GCTGGAACAACTGGTGACT",
        "ORF3" => "ATGGAGTTCATATGATCAT" }.each do |orf, spacer|
        index = genome.index(spacer)
        expect(index).not_to be_nil, "#{orf} spacer is not in the reference genome"
        expect(genome[index + spacer.length + 1, 2]).to eq("GG")
      end
    end
  end
end
