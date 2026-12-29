# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"

RSpec.describe "effector engineering" do
  after { RbBioLab::Effector::Domains.unload_all }

  describe RbBioLab::Effector::Domains do
    it "carries a length, a source and a licence for every domain" do
      described_class.all.each do |domain|
        expect(domain.residues).to be_positive
        expect(domain.source).not_to be_empty
        expect(domain.licence).not_to be_empty
      end
    end

    it "ships no sequence, and says so" do
      expect(described_class::NO_SEQUENCE).to include("No protein sequence ships")
      expect { described_class[:SpCas9].sequence }
        .to raise_error(RbBioLab::UnknownComponentError, /no sequence loaded/)
    end

    it "takes a sequence from the user's own file" do
      described_class.load(:KRAB, sequence: "M" * 75)
      expect(described_class[:KRAB]).to be_loaded
      expect(described_class[:KRAB].sequence.length).to eq(75)
    end

    it "refuses a sequence whose length is far from the catalogued one" do
      expect { described_class.load(:KRAB, sequence: "M" * 400) }
        .to raise_error(RbBioLab::ValidationError, /check that this is the right domain/)
    end

    it "names an unknown domain rather than guessing" do
      expect { described_class[:Cas12z] }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown domain/)
    end

    it "says of each linker what it is for" do
      expect(described_class.linker(:EAAAK)[:rigidity]).to eq(:rigid)
      expect(described_class.linker(:GS)[:rigidity]).to eq(:flexible)
    end
  end

  describe RbBioLab::Effector::Fusion do
    it "places a localisation signal at both termini" do
      plan = described_class.design(enzyme: :dCas9, effector: :KRAB)
      expect(plan.elements.first.name).to eq(:bpNLS)
      expect(plan.elements.last.name).to eq(:bpNLS)
    end

    it "puts the linker between the enzyme and the effector" do
      plan = described_class.design(enzyme: :dCas9, effector: :KRAB, linker: :EAAAK)
      names = plan.elements.map(&:name)
      expect(names[names.index(:EAAAK) - 1]).to eq(:dCas9)
      expect(names[names.index(:EAAAK) + 1]).to eq(:KRAB)
    end

    it "says that domain order changes activity" do
      plan = described_class.design(enzyme: :ABE8e)
      expect(plan.notes.join(" ")).to include("Domain order changes activity")
    end

    it "lays the effector out N-terminal when asked" do
      plan = described_class.design(enzyme: :dCas9, effector: :VPR, effector_first: true)
      names = plan.elements.map(&:name)
      expect(names.index(:VPR)).to be < names.index(:dCas9)
    end

    it "reports the coding sequence a layout needs" do
      plan = described_class.design(enzyme: :SaCas9, effector: :KRAB)
      expect(plan.coding_bases).to eq(((1_053 + 75 + 16 + 16 + 16) * 3) + 3)
    end

    it "takes the promoter and polyA out of the AAV budget before answering" do
      expect(described_class.budget(:aav)[:bases]).to be < 4_700
      expect(described_class.design(enzyme: :SpCas9, effector: :KRAB).fits?(:aav)).to be false
      expect(described_class.design(enzyme: :SaCas9).fits?(:aav)).to be true
    end

    it "says an RNP delivers no coding sequence at all" do
      expect(described_class.budget(:rnp)[:note]).to include("no coding sequence is")
      expect(described_class.design(enzyme: :SpCas9, effector: :VPR).fits?(:rnp)).to be true
    end

    it "says a layout with nothing loaded is a layout, not a construct" do
      plan = described_class.design(enzyme: :dCas9, effector: :KRAB)
      expect(plan.notes.join(" ")).to include("not an assembled construct")
    end

    it "carries each domain's source and licence with the layout" do
      plan = described_class.design(enzyme: :dCas9, effector: :KRAB)
      expect(plan.claims.map(&:source).join(" ")).to include("Addgene")
    end

    it "refuses an arrangement that puts a tag where the enzyme goes" do
      expect { described_class.design(enzyme: :HA) }
        .to raise_error(RbBioLab::ValidationError, /is a tag domain, not a enzyme/)
    end
  end

  describe RbBioLab::Effector::Split do
    it "splits an enzyme into two halves that each carry the intein" do
      plan = described_class.plan(:SpCas9, at: 574)
      expect(plan.halves.map(&:residues)).to eq([574, 794])
      expect(plan.halves.map(&:coding_bases).sum).to be > ((1_368 * 3) + 3)
    end

    it "warns when the split falls inside a domain nobody has published" do
      plan = described_class.plan(:SpCas9, at: 820)
      expect(plan.inside).to eq("HNH")
      expect(plan).not_to be_safe
      expect(plan.warnings.join(" ")).to include("does not cut").or include("does not work")
    end

    it "trusts a published split point over its own boundary table" do
      plan = described_class.plan(:SpCas9, at: 574)
      expect(plan).to be_published
      expect(plan).to be_safe
      expect(plan.warnings.join(" ")).to include("surface loop")
    end

    it "says reconstitution is measured and not predicted" do
      expect(described_class.plan(:SpCas9, at: 574).warnings.join(" "))
        .to include("measured, not predicted")
    end

    it "offers the published points first when none is given" do
      plans = described_class.suggest(:SpCas9)
      expect(plans.map(&:position)).to eq(described_class.published_points(:SpCas9).keys)
      expect(plans).to all(be_published)
    end

    it "checks each half against the AAV allowance" do
      plan = described_class.plan(:SpCas9, at: 574)
      expect(plan.halves).to all(satisfy { |half| half.fits?(:aav) })
    end

    it "refuses a split point outside the protein" do
      expect { described_class.plan(:SpCas9, at: 2_000) }
        .to raise_error(RbBioLab::ValidationError, /inside the protein/)
    end

    it "names an enzyme it has no architecture for rather than guessing" do
      expect { described_class.plan(:SaCas9, at: 500) }
        .to raise_error(RbBioLab::UnknownComponentError, /no domain architecture/)
    end
  end

  describe RbBioLab::Effector::Control do
    it "says that an editor being off is a measurement" do
      expect(described_class::OFF_IS_MEASURED).to include("measurement, not a setting")
      expect(described_class.plan(:dTAG)[:notes]).to include(described_class::OFF_IS_MEASURED)
    end

    it "separates what acts on the protein from what acts on expression" do
      expect(described_class[:dTAG].acts_on).to eq(:protein)
      expect(described_class[:"doxycycline-on"].acts_on).to eq(:expression)
      expect(described_class.plan(:"doxycycline-on")[:notes].join(" "))
        .to include("not on the protein already made")
    end

    it "lists what each method needs besides the editor" do
      expect(described_class[:AID].needs).to include("OsTIR1")
      expect(described_class[:"split-rapamycin"].needs).to include("rapamycin")
    end

    it "promises no efficiency, only an onset and a citation" do
      described_class.options.each do |method|
        expect(method.onset).not_to match(/\d+\s*%/)
        expect(method.citation).not_to be_empty
      end
    end

    it "asks for the protein's disappearance, not the ligand change" do
      expect(described_class.plan(:dTAG, duration_hours: 48)[:measurements].join(" "))
        .to include("not only the ligand change")
    end

    it "names an unknown method rather than guessing" do
      expect { described_class[:lightswitch] }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown control method/)
    end
  end

  describe RbBioLab::Effector::Properties do
    let(:sequence) { "MKKRKVEEEDDDAAAGGSGGSIIILLLVVVFFFKKRRHH" }

    it "calculates an isoelectric point from the published pKa table" do
      expect(described_class.assess(sequence).isoelectric_point).to be_between(4.0, 11.0)
    end

    it "reports no folding free energy, and says why" do
      report = described_class.assess(sequence)
      expect(report.to_h).not_to have_key(:ddg)
      expect(report.notes.join(" ")).to include("No " \
                                                "folding free energy and no ΔΔG is calculated")
    end

    it "calls the hydrophobic windows a composition statistic" do
      expect(described_class::NOT_A_PREDICTION).to include("composition statistic")
    end

    it "warns when the pI sits at the buffer's pH" do
      point = described_class.isoelectric_point(sequence)
      report = described_class.assess(sequence, buffer_ph: point.round(1))
      expect(report.notes.join(" ")).to include("least soluble at its pI")
    end

    it "refuses a letter that is not an amino acid" do
      expect { described_class.assess("MKKZZZ") }
        .to raise_error(RbBioLab::ValidationError, /not an amino-acid letter/)
    end

    it "reports a charge that falls as the pH rises" do
      expect(described_class.charge(sequence, 5.0)).to be > described_class.charge(sequence, 9.0)
    end
  end

  describe RbBioLab::Effector::Coding do
    it "finds a donor consensus and calls it a motif, not a site" do
      found = described_class.splice_sites("ATGAAGCGTACCGCAGGTAAGTAGCAGATGGGTTAA")
      expect(found.map(&:kind)).to include(:donor)
      expect(described_class::MOTIF_IS_NOT_A_SITE).to include("place to look, not a splice site")
    end

    it "reads the Kozak context when the upstream bases are given" do
      expect(described_class.kozak("ATGGCTGCT", context: "GCCACC")[:matches]).to be true
      expect(described_class.kozak("ATGGCTGCT")[:upstream_known]).to be false
    end

    it "says which position could not be read without the upstream context" do
      review = described_class.review("ATGAAGCGTACCGCAGGTAAGTAG")
      expect(review[:notes].join(" ")).to include("purine at -3")
    end

    it "keeps the protein the optimiser was given" do
      review = described_class.review("ATGAAGCGTACCGCAGGTAAGTAGCAGATGGGTTAA")
      expect(review[:protein_unchanged]).to be true
    end

    it "says a usage table is a statement about the organism, not the cell line" do
      expect(described_class.review("ATGAAGCGTTAA")[:notes].join(" "))
        .to include("not about your cell line")
    end
  end
end
