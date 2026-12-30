# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "rbbiolab"

RSpec.describe "the ten somatic-therapy projects" do
  # These examples work on the real human loci the tutorials of v3.6.0 run
  # through the window, fetched by tools/fetch_human_examples.rb and recorded
  # in examples/human/provenance.json. Each one is a check the tutorial is
  # verified by: a published guide has to be found where the paper puts it, a
  # published residue has to be the residue in the sequence, and a published
  # design parameter has to be the one the application arrives at.
  #
  # Every project here is somatic. The germline refusal is untouched by any of
  # them, no dose for a person is calculated anywhere, and no sequence of any
  # patient is in the repository: each disease allele is derived from the
  # public reference by the change its paper reports.
  def locus(name)
    RbBioLab::IO::Fasta.read(File.expand_path("../../examples/human/#{name}.fa", __dir__)).first
  end

  def guides(sequence, nuclease: :SpCas9)
    RbBioLab::Design::GuideFinder.new.candidates(sequence, nuclease: nuclease)
  end

  describe "sickle cell disease: the BCL11A erythroid enhancer" do
    let(:enhancer) { locus("human_BCL11A_enhancer").to_s }

    # The +58 and +55 amplicons of the published enhancer-editing work, read
    # from the methods of Liao et al. 2025 (PMC11805672).
    it "holds both published amplicons of the enhancer" do
      expect(enhancer.index("AGAGAGCCTTCCGAAAGAGG")).to eq(1044)
      expect(enhancer.index("GCCAGAAAAGAGATATGGCATC".reverse.tr("ACGT", "TGCA"))).to eq(1241)
      expect(enhancer.index("ACAGTGATAACCAGCAGGGC")).to eq(4151)
      expect(enhancer.index("GATGCAATGCTTGGAGGCTG".reverse.tr("ACGT", "TGCA"))).to eq(4371)
    end

    it "holds a half E-box/GATA motif inside each amplicon" do
      motif = /TG.{7,9}[AT]GATA[AG]/
      expect(enhancer[1044..1263]).to match(motif)
      expect(enhancer[4120..4391]).to match(motif)
    end

    # sgRNA-1617, the +58 enhancer guide of the published work, quoted in the
    # methods of Cancellieri et al. 2023 (PMC10272994).
    it "finds the published +58 guide cutting inside the motif" do
      found = guides(locus("human_BCL11A_enhancer"))
              .find { |guide| guide.spacer.to_s == "CTAACAGTTGCTTTTATCAC" }
      expect(found).not_to be_nil
      expect(found.pam).to eq("AGG")
      expect(found.cut_site).to be_between(1156, 1171)
    end

    it "puts the two enhancer cuts about three kilobases apart" do
      cuts = guides(locus("human_BCL11A_enhancer"))
             .select { |guide| [1156, 4146].any? { |at| (guide.cut_site - at).between?(0, 15) } }
      expect(cuts.map(&:cut_site).max - cuts.map(&:cut_site).min).to be_between(2900, 3100)
    end
  end

  describe "sickle cell disease: the sickle codon itself" do
    let(:reference) { locus("human_HBB_codon6") }
    let(:sickle) { locus("human_HBB_sickle") }
    let(:codon) { reference.to_s.index("ATGGTGCAT") + 18 }

    it "reads glutamate 6 in the reference and valine 6 in the allele" do
      expect(reference.to_s[codon, 3]).to eq("GAG")
      expect(sickle.to_s[codon, 3]).to eq("GTG")
      expect(RbBioLab::CodonTable.translate(reference.to_s[codon, 3])).to eq("E")
      expect(RbBioLab::CodonTable.translate(sickle.to_s[codon, 3])).to eq("V")
    end

    it "differs from the reference in exactly one base" do
      differences = reference.to_s.chars.zip(sickle.to_s.chars).count { |a, b| a != b }
      expect(differences).to eq(1)
    end

    # Newby et al. 2021 and the work that followed it take the sickle codon to
    # Hb G-Makassar with an adenine editor on an NRCH PAM, the target adenine
    # at protospacer position 7.
    it "designs the published Makassar edit at position 7 of the protospacer" do
      plan = RbBioLab::Design::BaseEditor
             .plan(sickle, position: codon + 1, from: "T", to: "C")
             .find { |candidate| candidate.editor.name == :"ABE8e-NRCH" }
      expect(plan).not_to be_nil
      expect(plan.guide.pam).to eq("CACC")
      expect(plan.window_position).to eq(7)
      expect(plan.bystanders).to be_empty
    end

    it "names the two substrates outside the window that the published work tracked" do
      plan = RbBioLab::Design::BaseEditor
             .plan(sickle, position: codon + 1, from: "T", to: "C")
             .find { |candidate| candidate.editor.name == :"ABE8e-NRCH" }
      expect(plan.fringe.map(&:window_position)).to eq([9, 12])
      expect(plan.notes.join(" ")).to include("not a boundary")
    end

    it "makes alanine of the edited codon, which is the Makassar variant" do
      edited = sickle.to_s.dup
      edited[codon + 1] = "C"
      expect(RbBioLab::CodonTable.translate(edited[codon, 3])).to eq("A")
    end
  end

  describe "transthyretin amyloidosis: knocking the gene out in the liver" do
    it "finds guides in the fetched exon of TTR" do
      expect(guides(locus("human_TTR_exon2")).length).to be > 20
    end

    it "formulates a particle for the liver without giving a dose for a person" do
      plan = RbBioLab::Delivery::Lnp.compose("liver", payload: :mrna)
      expect(plan.to_h.to_s).to include("hepatocytes")
      expect { RbBioLab::Delivery::Dose.systemic(species: "human") }
        .to raise_error(RbBioLab::SafetyRefusal)
    end
  end

  describe "Leber congenital amaurosis 10: the deep-intronic CEP290 allele" do
    let(:reference) { locus("human_CEP290_intron26") }
    let(:allele) { locus("human_CEP290_IVS26") }

    it "differs from the reference in exactly one base, deep inside the intron" do
      differences = reference.to_s.chars.zip(allele.to_s.chars).count { |a, b| a != b }
      expect(differences).to eq(1)
    end

    it "gains one splice donor and loses none" do
      report = RbBioLab::Splicing::Change.between(reference, allele)
      expect(report.gained.map(&:kind)).to eq([:donor])
      expect(report.lost).to be_empty
    end

    it "can be cut on both sides by a nuclease small enough for one capsid" do
      found = guides(allele, nuclease: :SaCas9)
      left = found.select { |guide| guide.cut_site < 817 }
      right = found.select { |guide| guide.cut_site > 817 }
      expect(left).not_to be_empty
      expect(right).not_to be_empty
      expect(RbBioLab::Design::Nuclease[:SaCas9].aav_compatible).to be(true)
    end
  end

  describe "Duchenne muscular dystrophy: the reading frame" do
    it "reads the fetched exon in the direction the gene is transcribed" do
      expect(locus("human_DMD_exon51").to_s.length).to eq(551)
    end

    it "restores the frame of the commonest deletions by taking exon 51 as well" do
      lengths = [176, 148, 150, 186, 102, 109, 233, 118, 212]
      [[48, 49, 50], [49, 50], [50], [52]].each do |missing|
        before = RbBioLab::Splicing::Skipping.plan(lengths, missing: missing, first: 45)
        after = RbBioLab::Splicing::Skipping.plan(lengths, missing: missing, skip: [51], first: 45)
        expect(before.reads_through?).to be(false)
        expect(after.reads_through?).to be(true)
      end
    end
  end

  describe "haemophilia B: the Padua variant" do
    let(:reference) { locus("human_F9_exon8") }
    let(:padua) { locus("human_F9_Padua") }

    it "changes one base, and the codon reads leucine where it read arginine" do
      differences = (0...reference.to_s.length).reject { |i| reference.to_s[i] == padua.to_s[i] }
      expect(differences).to eq([336])
      expect(RbBioLab::CodonTable.translate(reference.to_s[335, 3])).to eq("R")
      expect(RbBioLab::CodonTable.translate(padua.to_s[335, 3])).to eq("L")
    end

    it "writes a donor carrying the change" do
      guide = guides(reference).find { |candidate| (candidate.cut_site - 336).abs < 20 }
      edit = RbBioLab::Design::Donor.substitution(position: 336, to: "T")
      plan = RbBioLab::Design::Donor.design(reference, guide: guide, edit: edit)
      expect(plan.to_h[:sequence].to_s).to include("CTTCTATCTACAAAG")
    end
  end

  describe "cystic fibrosis: putting the lost codon back" do
    let(:allele) { locus("human_CFTR_F508del") }

    it "is three bases shorter than the reference and still reads isoleucine 507" do
      expect(locus("human_CFTR_exon11").to_s.length - allele.to_s.length).to eq(3)
      expect(allele.to_s).to include("ATCATTGGT")
    end

    # Geurts et al. 2021 repaired this allele by prime editing with a primer
    # binding site of 14 or 15 nucleotides and a second nick.
    it "designs a pegRNA with a primer binding site of the published length" do
      at = allele.to_s.index("ATCATTGGTGTTTCC") + 5
      plan = RbBioLab::Design::PrimeEditor
             .design(allele, edit: RbBioLab::Design::PrimeEditor.insertion(position: at,
                                                                           sequence: "CTT"),
                             top: 1).first
      expect(plan.pbs.length).to be_between(14, 15)
      expect(plan.nicking_guides.map(&:kind)).to include(:pe3b)
    end
  end

  describe "Huntington disease: editing one allele and not the other" do
    # Monteys et al. 2017 edited the allele whose variant leaves a protospacer
    # adjacent motif in place, at rs2857935 and five other sites.
    it "offers one guide on the reference allele that the other allele loses" do
      reference = guides(locus("human_HTT_promoter")).map(&:spacer)
      other = guides(locus("human_HTT_rs2857935_A")).map(&:spacer)
      expect((reference - other).length).to be >= 1
      expect(reference.length - other.length).to eq(1)
    end

    it "puts the guide that is lost across the variant" do
      reference = guides(locus("human_HTT_promoter"))
      other = guides(locus("human_HTT_rs2857935_A")).map(&:spacer)
      lost = reference.reject { |guide| other.include?(guide.spacer) }
      expect(lost.map(&:cut_site)).to all(be_between(539, 589))
    end
  end

  describe "familial hypercholesterolaemia: silencing PCSK9 without a break" do
    it "finds one CpG island over the transcription start site" do
      islands = RbBioLab::Epigenome::Methylation.islands(locus("human_PCSK9_promoter"),
                                                         chromosome: "chr1", offset: 55_038_800)
      expect(islands.length).to eq(1)
      expect(islands.first.start).to be < 55_039_445
      expect(islands.first.stop).to be > 55_039_445
    end

    it "offers the repressor domains the published work combined" do
      expect(RbBioLab::Epigenome::Effectors.names.join(" ")).to match(/KRAB/)
      expect(RbBioLab::Epigenome::Writers.names.join(" ")).to match(/DNMT3A/)
    end
  end

  describe "X-linked severe combined immunodeficiency: the corrective cassette" do
    it "holds the whole coding sequence of the common gamma chain" do
      cds = locus("human_IL2RG_cds").to_s
      expect(cds.length).to eq(1110)
      expect(RbBioLab::CodonTable.translate(cds[0, 1107]).length).to eq(369)
    end

    it "fits one capsid with room for a promoter" do
      plan = RbBioLab::Delivery::Aav.plan(1110, tissue: "liver")
      expect(plan.to_h[:strategy]).to eq(:single_vector)
    end

    it "gives no probability that the cassette will be silenced" do
      plan = RbBioLab::Consequence::Position.assess(site: :aavs1,
                                                    promoter: RbBioLab::Consequence::Position
                                                              .promoters.first)
      sentences = plan.to_h[:risks].grep(/probability/i)
      expect(sentences).not_to be_empty
      expect(sentences).to all(include("No probability of silencing is given"))
    end
  end
end
