# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"

RSpec.describe "the livestock module" do
  # These examples work on the real loci of the published farm-animal projects,
  # fetched by tools/fetch_livestock_examples.rb and recorded in
  # examples/livestock/provenance.json. Several of them are the checks the
  # tutorials are verified by: the published guides have to be found where the
  # paper says they are, and the residue the paper names has to be the residue
  # in the sequence.
  def locus(name)
    RbBioLab::IO::Fasta.read(File.expand_path("../../examples/livestock/#{name}.fa", __dir__)).first
  end

  # The protein a coding stretch makes, from a 0-based offset.
  def translate(sequence, offset, residues)
    RbBioLab::CodonTable.translate(sequence.to_s[offset, residues * 3])
  end

  describe RbBioLab::Livestock::Breeds do
    it "knows the five farm species" do
      expect(described_class.names).to contain_exactly(:cattle, :pig, :sheep, :goat, :chicken)
    end

    it "names the breed and the sex of the animal each assembly was built from" do
      expect(described_class[:cattle].breed).to eq("Hereford")
      expect(described_class[:pig].breed).to eq("Duroc")
      expect(described_class[:sheep].breed).to eq("Rambouillet")
      expect(described_class.all.map(&:sex)).to all(match(/female|male/))
    end

    it "says in the headline that the reference is one animal" do
      expect(described_class[:cattle].headline).to include("one Hereford female")
    end

    it "warns where the reference already carries the allele a project would install" do
      expect(described_class[:sheep].notes.join(" ")).to include("codon 171")
    end

    it "refuses a species it does not serve, by name" do
      expect { described_class.require_farm!("human") }
        .to raise_error(RbBioLab::UnknownComponentError, /not a farm species/)
      expect { described_class.require_farm!("Homo sapiens") }
        .to raise_error(RbBioLab::UnknownComponentError, /not a farm species/)
    end

    it "accepts a species by key, by common name or by binomial" do
      expect(described_class.require_farm!("pig").name).to eq(:pig)
      expect(described_class.require_farm!("Sus scrofa").name).to eq(:pig)
      expect(described_class.require_farm!(:chicken).name).to eq(:chicken)
    end
  end

  describe RbBioLab::Livestock::Haplotype do
    let(:sheep) { locus("sheep_PRNP_ARQ_mrna") }
    # The open reading frame of the transcript extract, found by its start
    # codon, so the codon positions below are not written in by hand.
    let(:orf) { sheep.to_s.index("ATGGTGAAAAG") }
    let(:codon) { ->(number) { orf + ((number - 1) * 3) } }

    it "reads the ARQ haplotype the scrapie literature numbers from" do
      protein = translate(sheep, orf, 180)
      expect([protein[135], protein[153], protein[170]]).to eq(%w[A R Q])
    end

    it "puts codon 171 in the seed of the guide that nicks beside it" do
      report = described_class.compare("TGGTTACTATACTGATCCAC", sequence: sheep,
                                                               variants: { "codon 171" => codon.call(171) })
      expect(report).to be_found
      expect(report.overlaps.first.verdict).to eq(:in_seed)
      expect(report.worst).to eq(:in_seed)
    end

    it "leaves the codons that are out of reach outside, rather than counting them" do
      report = described_class.compare("TGGTTACTATACTGATCCAC", sequence: sheep,
                                                               variants: { "codon 136" => codon.call(136),
                                                                           "codon 154" => codon.call(154) })
      expect(report.overlaps.map(&:verdict)).to eq(%i[outside outside])
      expect(report.hits).to be_empty
    end

    it "calls a variant in the PAM a guide that does not cut that haplotype" do
      sequence = sheep.to_s
      spacer = "TGGTTACTATACTGATCCAC"
      start = sequence.index(RbBioLab::Sequence.new(spacer).reverse_complement.to_s)
      report = described_class.compare(spacer, sequence: sheep,
                                               variants: { "PAM base" => start - 2 })
      expect(report.overlaps.first).to be_blocking
      expect(report.overlaps.first.sentence).to include("does not cut at all")
    end

    it "says plainly when the guide is not in the sequence at all" do
      report = described_class.compare("ACGTACGTACGTACGTACGT", sequence: sheep,
                                                               variants: { "codon 171" => codon.call(171) })
      expect(report).not_to be_found
      expect(report.summary).to include("not found")
    end

    it "refuses an empty spacer" do
      expect { described_class.compare("", sequence: sheep, variants: {}) }
        .to raise_error(ArgumentError, /spacer is empty/)
    end
  end

  describe RbBioLab::Livestock::Founder do
    it "calls a zygote injection a mosaic and a cell line clonal" do
      expect(described_class.plan(:zygote_injection, species: :pig)).to be_mosaic
      expect(described_class.plan(:somatic_cell_transfer, species: :cattle)).not_to be_mosaic
    end

    it "owes transmission and segregation before anything is a line" do
      owed = described_class.plan(:zygote_injection, species: :pig).outstanding.join(" ")
      expect(owed).to include("transmission").or include("Breed the founder")
      expect(owed).to include("segregates")
    end

    it "puts the species' own generation length in the plan" do
      expect(described_class.plan(:zygote_injection, species: :cattle).outstanding.join(" "))
        .to include("283 days")
      expect(described_class.plan(:primordial_germ_cells, species: :chicken).outstanding.join(" "))
        .to include("21 days of incubation")
    end

    it "gives no efficiency and no timetable" do
      notes = described_class.plan(:zygote_injection, species: :sheep).notes.join(" ")
      expect(notes).to include("No editing efficiency")
    end

    it "refuses a human species through the founder route as well" do
      expect { described_class.plan(:zygote_injection, species: "human") }
        .to raise_error(RbBioLab::UnknownComponentError, /not a farm species/)
    end

    it "refuses a route it does not know" do
      expect { described_class.plan(:electroporate_the_herd, species: :pig) }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown route/)
    end
  end

  describe RbBioLab::Livestock::Carriers do
    it "reports the surveys of an allele one by one, never as one prevalence" do
      surveys = described_class.surveys(:blad)
      expect(surveys.length).to eq(2)
      expect(surveys.map(&:percent)).to contain_exactly(15.0, 6.0)
      expect(surveys.map(&:reference).uniq).to eq(["Shuster et al. 1992, PNAS 89:9225-9229"])
    end

    it "says of each survey whether it counted carriers or alleles" do
      expect(described_class.surveys(:cvm).map(&:measure).uniq).to eq([:carriers])
      expect(described_class.surveys(:prnp_arr).map(&:measure).uniq).to eq([:allele_frequency])
    end

    it "keeps the number of animals, and says so where the report does not give one" do
      sicily = described_class.surveys(:prnp_arr).find { |survey| survey.animals == 10_960 }
      expect(sicily.sentence).to include("10960 animals")
      expect(described_class.surveys(:blad).first.sentence).to include("does not state")
    end

    it "works out carrier and allele frequency from counts, over their denominator" do
      count = described_class.count(reference: 184, heterozygous: 16)
      expect(count.animals).to eq(200)
      expect(count.carrier_frequency).to eq(0.08)
      expect(count.allele_frequency).to eq(0.04)
      expect(count.affected_per_thousand).to eq(1.6)
    end

    it "counts a homozygote as two copies of the allele" do
      count = described_class.count(reference: 98, heterozygous: 0, variant: 2)
      expect(count.allele_frequency).to eq(0.02)
      expect(count.carrier_frequency).to eq(0.0)
    end

    it "refuses a count of nothing rather than dividing by it" do
      expect { described_class.count(reference: 0, heterozygous: 0) }
        .to raise_error(ArgumentError, /no animals/)
    end

    it "says the Hardy-Weinberg figures assume random mating, which a breed does not" do
      expect(described_class::STANDING_NOTES.join(" ")).to include("random mating")
    end

    it "refuses an allele it has no surveys for" do
      expect { described_class.surveys(:polled) }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown allele/)
    end
  end

  describe "the loci the tutorials are checked against" do
    it "holds both published CD163 guides where Burkard 2017 puts them" do
      pig = locus("pig_CD163_exon7").to_s
      left = pig.index("GAATCGGCTAAGCCCACTGT")
      right = pig.index("CCCATGCCATGAAGAGGGTA")
      expect(left).not_to be_nil
      expect(right).not_to be_nil
      expect(pig[left + 20, 3]).to eq("AGG")
      expect(pig[right + 20, 3]).to eq("GGG")
      # 121 bases downstream of the first guide, 315 bases of exon 7, then 30
      # bases before the second: the architecture the paper describes.
      expect(right - (left + 20 + 121 + 315)).to eq(30)
    end

    it "removes a whole number of codons when the two guides are used as a pair" do
      pig = locus("pig_CD163_exon7")
      guides = RbBioLab::Design::GuideFinder.new.candidates(pig, nuclease: "SpCas9")
      left = guides.find { |guide| guide.spacer.to_s == "GAATCGGCTAAGCCCACTGT" }
      right = guides.find { |guide| guide.spacer.to_s == "CCCATGCCATGAAGAGGGTA" }
      plan = RbBioLab::Crop::Excision.plan(left, right, sequence: pig)
      expect(plan.deleted).to eq(486)
      expect(plan).to be_in_frame
    end

    it "carries tryptophan 38 of the chicken exchanger, the residue Koslova 2020 deleted" do
      chicken = locus("chicken_SLC9A1_W38").to_s
      codon = chicken.index("GCCGACGCCACGCGTGTCTCCGAGCCCACC") + 30
      expect(chicken[codon, 3]).to eq("TGG")
      expect(RbBioLab::CodonTable.translate(chicken[codon, 3])).to eq("W")
    end

    it "reaches that codon with a guide and takes three bases out in frame" do
      chicken = locus("chicken_SLC9A1_W38")
      codon = chicken.to_s.index("GCCGACGCCACGCGTGTCTCCGAGCCCACC") + 30
      guides = RbBioLab::Design::GuideFinder.new.candidates(chicken, nuclease: "SpCas9")
      guide = guides.find { |candidate| candidate.spacer.to_s == "TCCCCACGGCTGCTCCCAGG" }
      edit = RbBioLab::Design::Donor.deletion(position: codon, span: 3)
      plan = RbBioLab::Design::Donor.design(chicken, guide: guide, edit: edit)
      expect(plan.sequence.to_s).to include("GAGCCCACCGAGCAGCCGTGG")
      expect(plan.sequence.to_s).not_to include("GAGCCCACCTGGGAGCAGCCG")
    end

    it "carries aspartate 128 of bovine CD18, and glycine in the derived BLAD allele" do
      reference = locus("cattle_ITGB2_D128").to_s
      allele = locus("cattle_ITGB2_BLAD_allele").to_s
      codon = reference.index("ACCTTCCGGAGGGCCAAGGGCTACCCCATC") + 30
      expect(reference[codon, 3]).to eq("GAC")
      expect(allele[codon, 3]).to eq("GGC")
      expect(allele.chars.each_with_index.count { |base, i| base != reference[i] }).to eq(1)
    end

    it "corrects that allele only with a cytosine editor, and finds the bystander beside it" do
      allele = locus("cattle_ITGB2_BLAD_allele")
      codon = allele.to_s.index("ACCTTCCGGAGGGCCAAGGGCTACCCCATC") + 30
      plans = RbBioLab::Design::BaseEditor.plan(allele, position: codon + 1, from: "G", to: "A")
      expect(plans).not_to be_empty
      expect(plans.map { |plan| plan.editor.kind }.uniq).to eq([:cytosine])
      expect(plans.map { |plan| plan.guide.strand }.uniq).to eq([:minus])
      bystanders = plans.first.bystanders
      expect(bystanders.map(&:position)).to eq([codon])
      # The bystander is the first base of the same codon: edited with the
      # intended base it gives asparagine, which is neither the disease residue
      # nor the one being restored.
      expect(RbBioLab::CodonTable.translate("AAC")).to eq("N")
    end

    it "carries valine 180 of bovine SLC35A3, and phenylalanine in the derived CVM allele" do
      reference = locus("cattle_SLC35A3_V180").to_s
      allele = locus("cattle_SLC35A3_CVM_allele").to_s
      codon = reference.index("GCTGGCTCACAATTTGTAGGTCTCATGGCA") + 30
      expect(reference[codon, 3]).to eq("GTT")
      expect(allele[codon, 3]).to eq("TTT")
    end

    it "needs prime editing for that correction, because no base editor makes T to G" do
      expect(RbBioLab::Design::BaseEditor.for_change("T", "G")).to be_empty
      allele = locus("cattle_SLC35A3_CVM_allele")
      codon = allele.to_s.index("GCTGGCTCACAATTTGTAGGTCTCATGGCA") + 30
      plans = RbBioLab::Design::PrimeEditor.design(
        allele, edit: RbBioLab::Design::PrimeEditor.substitution(position: codon, to: "G", from: "T")
      )
      expect(plans).not_to be_empty
    end

    it "shows the ovine reference carrying R171 where the transcript carries Q171" do
      reference = locus("sheep_PRNP_reference").to_s
      transcript = locus("sheep_PRNP_ARQ_mrna").to_s
      from_genome = translate(reference, reference.index("ATGGTGAAAAG"), 180)
      from_mrna = translate(transcript, transcript.index("ATGGTGAAAAG"), 180)
      expect(from_genome[170]).to eq("R")
      expect(from_mrna[170]).to eq("Q")
      expect(from_genome[0, 170]).to eq(from_mrna[0, 170])
    end

    it "records where every example file came from" do
      path = File.expand_path("../../examples/livestock/provenance.json", __dir__)
      records = JSON.parse(File.read(path), symbolize_names: true)[:records]
      files = Dir[File.expand_path("../../examples/livestock/*.fa", __dir__)].map { |f| File.basename(f) }
      expect(records.map { |record| record[:file] }).to match_array(files)
      records.each do |record|
        sequence = locus(File.basename(record[:file], ".fa"))
        expect(sequence.to_s.length).to eq(record[:bases])
        expect(record[:request]).not_to be_empty
      end
    end
  end
end
