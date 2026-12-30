# frozen_string_literal: true

require "rbbiolab"

RSpec.describe "multi-omic validation" do
  let(:catalogue) { RbBioLab::Validation::Catalogue }
  let(:long_read) { RbBioLab::Validation::LongRead }
  let(:proteotypic) { RbBioLab::Validation::Proteotypic }
  let(:mosaic) { RbBioLab::Validation::Mosaic }

  describe RbBioLab::Validation::Catalogue do
    it "gives every assay what it cannot settle, not only what it measures" do
      expect(catalogue.all).to all(have_attributes(cannot: a_string_matching(/\S/)))
    end

    it "cites a study for each assay" do
      expect(catalogue.all).to all(have_attributes(citation: a_string_matching(/\S/)))
    end

    it "says how much material each assay needs, because that is what decides the plan" do
      expect(catalogue.all).to all(have_attributes(material: a_string_matching(/\S/)))
    end

    it "names ChIP-seq against dCas9 as the direct map of where the effector bound" do
      expect(catalogue[:dcas9_chip].settles).to include("direct map")
    end

    it "says that binding does not establish an effect" do
      expect(catalogue[:dcas9_chip].cannot).to match(/caused|cause/)
    end

    it "says that bisulfite reads 5hmC as methylated" do
      expect(catalogue[:wgbs].cannot).to include("5hmC")
    end

    it "gives CUT&RUN the cell numbers that make primary samples possible" do
      expect(catalogue[:cut_and_run].material).to match(/100|1,000/)
    end

    it "refuses an assay it does not know, naming the ones it does" do
      expect { catalogue[:inventing_one] }
        .to raise_error(RbBioLab::UnknownComponentError, /atac/)
    end

    it "groups the assays into families" do
      expect(catalogue.families).to include(:epigenetic, :methylation, :architecture,
                                            :single_cell)
    end

    it "builds a plan whose left-over column is as long as its assay list" do
      plan = catalogue.plan("did the mark move?", assays: %i[cut_and_run atac])
      expect(plan[:left_over].length).to eq(2)
    end

    it "refuses a plan with no assay in it" do
      expect { catalogue.plan("anything", assays: []) }
        .to raise_error(RbBioLab::ValidationError, /at least one/)
    end

    it "says on every plan that an assay's silence is not an answer" do
      plan = catalogue.plan("did the mark move?", assays: %i[atac])
      expect(plan[:notes].join(" ")).to include("silence is not an answer")
    end

    it "warns that a population mean hides a mosaic where no single-cell assay is in the plan" do
      plan = catalogue.plan("did the mark move?", assays: %i[atac wgbs])
      expect(plan[:notes].join(" ")).to include("hides a mosaic")
    end

    it "drops that warning once a single-cell assay is in the plan" do
      plan = catalogue.plan("did the mark move?", assays: %i[atac scatac])
      expect(plan[:notes].join(" ")).not_to include("hides a mosaic")
    end

    it "warns where a methylation plan has no per-read assay in it" do
      plan = catalogue.plan("is it methylated?", assays: %i[wgbs])
      expect(plan[:notes].join(" ")).to include("average over molecules")
    end

    it "carries an evidence level with each assay's claim" do
      expect(catalogue[:atac].claim.level.name).to eq(:replicated)
    end
  end

  describe RbBioLab::Validation::LongRead do
    it "says on every phasing plan that short reads cannot do this" do
      plan = long_read.plan(locus: "HBB")
      expect(plan.warnings.join(" ")).to include("Short reads cannot phase")
    end

    it "leaves that sentence out where nothing is being phased" do
      plan = long_read.plan(locus: "HBB", phase: false)
      expect(plan.warnings.join(" ")).not_to include("Short reads cannot phase")
    end

    it "counts coverage per allele, not only per locus" do
      plan = long_read.plan(locus: "HBB")
      expect(plan.coverage[:per_allele]).to eq(plan.coverage[:per_locus] / 2)
    end

    it "asks for more coverage where the edit is in a small subclone" do
      plan = long_read.plan(locus: "HBB", subclone: 0.05)
      expect(plan.coverage[:per_locus]).to eq(600)
    end

    it "suggests sorting rather than sequencing deeper for a very small subclone" do
      plan = long_read.plan(locus: "HBB", subclone: 0.02)
      expect(plan.warnings.join(" ")).to include("cell-culture one")
    end

    it "refuses a subclone share outside nought to one" do
      expect { long_read.plan(locus: "HBB", subclone: 4) }
        .to raise_error(RbBioLab::ValidationError, /between 0 and 1/)
    end

    it "refuses a plan with no locus" do
      expect { long_read.plan(locus: "") }
        .to raise_error(RbBioLab::ValidationError, /needs a locus/)
    end

    it "says that nanopore separates 5mC from 5hmC and PacBio does not" do
      expect(long_read.platform(:nanopore)[:modifications]).to include("5hmC")
      expect(long_read.platform(:pacbio)[:note]).to include("5hmC is not separated")
    end

    it "tells the user to record the basecaller version with the data" do
      plan = long_read.plan(locus: "HBB", platform: :nanopore)
      expect(plan.warnings.join(" ")).to include("basecaller's version")
    end

    it "reports each haplotype's methylation separately rather than as a mean" do
      plan = long_read.plan(locus: "HBB")
      expect(plan.steps.join(" ")).to include("mean over both")
    end

    it "refuses a platform it does not know" do
      expect { long_read.platform(:sanger) }
        .to raise_error(RbBioLab::UnknownComponentError, /nanopore/)
    end
  end

  describe RbBioLab::Validation::Proteotypic do
    # A lysine- and arginine-rich head, then a long stretch with neither, which
    # is the case this module exists for: trypsin cannot see the second half.
    let(:protein) do
      "MKRTADGSEKFESPKKRKVIIILLLVVVFFFQQQNNNWWWYYYSSSTTTGGGAAADDDEEEIIILLLVVV"
    end

    it "cuts after K and R for trypsin" do
      peptides = proteotypic.digest("AAAKBBBRCCC", protease: :trypsin)
      expect(peptides.map(&:sequence)).to eq(%w[AAAK BBBR CCC])
    end

    it "does not cut before proline" do
      peptides = proteotypic.digest("AAAKPBBB", protease: :trypsin)
      expect(peptides.map(&:sequence)).to eq(["AAAKPBBB"])
    end

    it "cuts after E and D for Glu-C, which is a different peptide list entirely" do
      peptides = proteotypic.digest("AAAEBBBDCCC", protease: :glu_c)
      expect(peptides.map(&:sequence)).to eq(%w[AAAE BBBD CCC])
    end

    it "refuses a digest with no sequence" do
      expect { proteotypic.digest("") }
        .to raise_error(RbBioLab::ValidationError, /protein sequence/)
    end

    it "finds no usable peptide over a region trypsin cannot cut into" do
      answer = proteotypic.cover(protein, region: 40..55, protease: :trypsin)
      expect(answer[:usable]).to be_empty
    end

    it "offers a protease that would see that region instead" do
      answer = proteotypic.cover(protein, region: 40..55, protease: :trypsin)
      expect(answer[:alternatives].map { |entry| entry[:protease] }).to include(:chymotrypsin)
    end

    it "offers no alternative where the digest already works" do
      answer = proteotypic.cover(protein, region: 2..10, protease: :trypsin)
      expect(answer[:alternatives]).to be_empty
    end

    it "says that an assay missing the edited region reports both proteins alike" do
      answer = proteotypic.cover(protein, region: 40..55, protease: :trypsin)
      expect(answer[:notes].join(" ")).to include("reports the edited protein and the " \
                                                  "wild-type protein identically")
    end

    it "marks a peptide that occurs twice in the proteome as not unique" do
      answer = proteotypic.cover("AAAKBBBR", region: 1..4, protease: :trypsin,
                                             proteome: %w[AAAKBBBR ZZAAAKZZ])
      expect(answer[:unique]["AAAK"]).to be(false)
    end

    it "marks a peptide found once as unique" do
      answer = proteotypic.cover("AAAKBBBR", region: 1..4, protease: :trypsin,
                                             proteome: ["AAAKBBBR"])
      expect(answer[:unique]["AAAK"]).to be(true)
    end

    it "says that uniqueness was not checked where no proteome was given" do
      answer = proteotypic.cover("AAAKBBBR", region: 1..4)
      expect(answer[:notes].join(" ")).to include("uniqueness was not checked")
    end

    it "cautions about a methionine, which oxidises into a second species" do
      answer = proteotypic.cover("AAMAAAAKBBB", region: 1..8, protease: :trypsin, missed: 0)
      expect(answer[:covering].map { |peptide| peptide[:caution] }.compact.join(" "))
        .to include("oxidises")
    end

    it "asks for heavy-labelled standards where a peptide is usable" do
      answer = proteotypic.cover(protein, region: 2..10, protease: :trypsin)
      expect(answer[:notes].join(" ")).to include("heavy-labelled")
    end

    it "says that the protease decides what the assay can see" do
      answer = proteotypic.cover(protein, region: 2..10)
      expect(answer[:notes].join(" ")).to include("protease decides")
    end

    it "takes a single residue as the region" do
      answer = proteotypic.cover("AAAKBBBR", region: 2)
      expect(answer[:covering]).not_to be_empty
    end

    it "refuses a protease it does not know" do
      expect { proteotypic.digest("AAAK", protease: :pepsin) }
        .to raise_error(RbBioLab::UnknownComponentError, /trypsin/)
    end
  end

  describe RbBioLab::Validation::Mosaic do
    it "gives several distributions for one mean, not one" do
      expect(mosaic.readings(0.5).length).to eq(3)
    end

    it "says that a mean is not a statement about any cell" do
      expect(mosaic.assess(0.5, readout: "expression")[:notes].join(" "))
        .to include("not a statement about any cell")
    end

    it "calls a mean near half the least informative number the readout can give" do
      expect(mosaic.assess(0.5, readout: "expression")[:notes].join(" "))
        .to include("least informative")
    end

    it "warns that a subclone hides best behind a small mean" do
      expect(mosaic.assess(0.05, readout: "expression")[:notes].join(" "))
        .to include("subclone hides best")
    end

    it "offers per-read sequencing where the readout is methylation" do
      expect(mosaic.assess(0.4, readout: "methylation")[:settled_by].join(" "))
        .to include("per-read methylation")
    end

    it "offers single-cell RNA-seq where the readout is expression" do
      expect(mosaic.assess(0.4, readout: "expression")[:settled_by].join(" "))
        .to include("single-cell RNA-seq")
    end

    it "refuses a mean above the maximum the readout can take" do
      expect { mosaic.readings(1.5) }
        .to raise_error(RbBioLab::ValidationError, /between 0 and the maximum/)
    end

    it "gives only the uniform reading for a mean of nought" do
      expect(mosaic.readings(0).length).to eq(1)
    end

    it "says that an edited population is a mosaic until shown otherwise" do
      expect(mosaic.assess(0.3, readout: "editing")[:notes].join(" "))
        .to include("mosaic until it is shown not to be")
    end
  end

  describe "what this version refuses to say" do
    it "never calls a construct or a result safe for a patient" do
      text = [catalogue.all.map(&:to_h).to_s, long_read.plan(locus: "X").to_h.to_s,
              mosaic.assess(0.5, readout: "expression").to_s].join(" ")
      expect(text).not_to match(/safe for (a|the) patient/)
    end

    it "promises no fold-change and no efficiency in percent of its own" do
      text = catalogue.all.map(&:to_h).to_s
      expect(text).not_to match(/\d+(\.\d+)?-fold/)
    end

    it "runs nothing: every answer is a plan for someone else to carry out" do
      expect(long_read.plan(locus: "X").steps).to all(be_a(String))
    end
  end
end
