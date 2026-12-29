# frozen_string_literal: true

require "rbbiolab"

RSpec.describe "product characterisation" do
  let(:attributes) { RbBioLab::Product::Attributes }
  let(:impurities) { RbBioLab::Product::Impurities }
  let(:stability) { RbBioLab::Product::Stability }
  let(:biomarkers) { RbBioLab::Product::Biomarkers }
  let(:durability) { RbBioLab::Product::Durability }

  describe RbBioLab::Product::Attributes do
    it "says of every attribute what its measurement does not establish" do
      expect(attributes.all).to all(have_attributes(does_not_tell: a_string_matching(/\S/)))
    end

    it "covers the RNP, the vector and a cell product" do
      expect(attributes.products).to contain_exactly(:rnp, :aav, :cell)
    end

    it "says on every panel that no limit is set here" do
      expect(attributes.panel(:rnp)[:notes].join(" ")).to include("No limit is set here")
    end

    it "says on every panel that this is not a release decision" do
      expect(attributes.panel(:aav)[:notes].join(" ")).to include("not a release decision")
    end

    it "compares a measurement against nothing, and says so" do
      panel = attributes.panel(:aav, measured: { empty_capsids: 0.22 })
      row = panel[:attributes].find { |entry| entry[:name] == :empty_capsids }
      expect(row[:compared_against]).to include("no limit is set here")
    end

    it "names the attributes nobody measured as missing, not passing" do
      panel = attributes.panel(:rnp, measured: { cas_identity: "within 2 Da" })
      expect(panel[:notes].join(" ")).to include("missing, not passing")
      expect(panel[:missing]).to include(:aggregation)
    end

    it "says a mass is identity and not activity" do
      expect(attributes[:cas_identity].does_not_tell).to include("not function")
    end

    it "says a purity figure names no impurity" do
      expect(attributes[:cas_purity].does_not_tell).to include("names no impurity")
    end

    it "says the empty-capsid methods disagree and are not interchangeable" do
      expect(attributes[:empty_capsids].measured_by).to include("not interchangeable")
    end

    it "treats a cell product's epigenetic profile as the product itself" do
      expect(attributes[:product_epigenome].tells).to include("rather than a property of it")
    end

    it "refuses a product it does not characterise" do
      expect { attributes.for(:ointment) }
        .to raise_error(RbBioLab::UnknownComponentError, /rnp/)
    end
  end

  describe RbBioLab::Product::Impurities do
    it "gives every impurity the blind spot of its own assay" do
      expect(impurities.all).to all(have_attributes(blind_spot: a_string_matching(/\S/)))
    end

    it "says an ELISA reports what its antiserum sees" do
      expect(impurities[:host_cell_proteins].blind_spot).to include("not reported")
    end

    it "says on every report that no limit is set" do
      expect(impurities.report(measured: { endotoxin: 0.05 })[:notes].join(" "))
        .to include("No limit is set here")
    end

    it "says an endotoxin figure means little without its route and the weight" do
      expect(impurities.report(measured: { endotoxin: 0.05 })[:notes].join(" "))
        .to include("cannot be compared with anything")
    end

    it "says a residual-enzyme figure with no enzyme named has no subject" do
      expect(impurities.report(measured: { residual_enzymes: 2 })[:notes].join(" "))
        .to include("number without a subject")
    end

    it "names the impurities nobody measured" do
      expect(impurities.report(measured: { endotoxin: 0.05 })[:not_measured])
        .to include("Host-cell proteins")
    end

    it "refuses an impurity it does not know" do
      expect { impurities.report(measured: { glitter: 1 }) }
        .to raise_error(RbBioLab::UnknownComponentError, /endotoxin/)
    end
  end

  describe RbBioLab::Product::Stability do
    it "finds an NG deamidation site and names it separately" do
      answer = stability.scan("AAANGAAA")
      expect(answer[:notes].join(" ")).to include("NG site(s)")
    end

    it "says on every answer that a motif is not a rate" do
      expect(stability.scan("AAANGAAA")[:notes].join(" ")).to include("not a rate")
    end

    it "calculates no shelf life and says so" do
      expect(stability.scan("AAAMAAA")[:notes].join(" ")).to include("No shelf life")
    end

    it "says a liability is a place to watch and not a defect" do
      expect(stability.scan("AAAMAAA")[:notes].join(" ")).to include("not a defect")
    end

    it "says a sequence cannot tell a paired cysteine from a free one" do
      expect(stability.scan("AAACAAA")[:notes].join(" ")).to include("not in the sequence")
    end

    it "groups the sites it finds by kind" do
      expect(stability.scan("NGDPMC")[:by_kind].keys)
        .to include(:deamidation, :fragmentation, :oxidation, :free_cysteine)
    end

    it "looks only for the liabilities asked for" do
      expect(stability.scan("NGDPMC", kinds: %i[oxidation])[:by_kind].keys).to eq([:oxidation])
    end

    it "refuses a scan with no sequence" do
      expect { stability.scan("") }
        .to raise_error(RbBioLab::ValidationError, /protein sequence/)
    end

    it "refuses a liability it does not look for" do
      expect { stability.scan("AAA", kinds: %i[telepathy]) }
        .to raise_error(RbBioLab::UnknownComponentError, /deamidation/)
    end

    it "says an accelerated condition does not give the rate at the storage condition" do
      expect(stability.study(conditions: ["40 C"])[:notes].join(" "))
        .to include("do not all speed up together")
    end

    it "refuses a study with no storage condition" do
      expect { stability.study(conditions: []) }
        .to raise_error(RbBioLab::ValidationError, /storage condition/)
    end
  end

  describe RbBioLab::Product::Biomarkers do
    it "says of every marker what it does not say" do
      expect(biomarkers.all).to all(have_attributes(what_it_does_not: a_string_matching(/\S/)))
    end

    it "says complement activates in the tube" do
      expect(biomarkers.plan(panels: %i[complement])[:notes].join(" "))
        .to include("activates in the tube")
    end

    it "asks for the baseline before a systemic infusion" do
      expect(biomarkers.plan(panels: %i[complement], route: "systemic")[:notes].join(" "))
        .to include("Take the baseline before the infusion")
    end

    it "never reports a methylation clock as a biological age" do
      expect(biomarkers.plan(panels: %i[research])[:notes].join(" "))
        .to include("not a biological age")
    end

    it "says a clock is not a prognosis or a health claim" do
      expect(biomarkers[:methylation_clock].what_it_does_not).to include("health claim")
    end

    it "says Olink and SomaScan values are not comparable" do
      expect(biomarkers[:plasma_proteome].handling).to include("not comparable")
    end

    it "says a titre decides eligibility for nothing" do
      expect(biomarkers[:antibodies].what_it_does_not).to include("not a rule")
    end

    it "says on every plan that no value here decides a patient's care" do
      expect(biomarkers.plan(panels: %i[inflammation])[:notes].join(" "))
        .to include("decision is a clinician's")
    end

    it "asks for the patient's own baseline on every plan" do
      expect(biomarkers.plan(panels: %i[immunity])[:notes].join(" "))
        .to include("own baseline")
    end

    it "carries an evidence level with every marker's claim" do
      expect(biomarkers.all.map { |marker| marker.claim.level.name }.uniq)
        .to all(be_a(Symbol))
    end

    it "refuses a panel it does not know" do
      expect { biomarkers.panel(:astrology) }
        .to raise_error(RbBioLab::UnknownComponentError, /complement/)
    end
  end

  describe RbBioLab::Product::Durability do
    it "makes no claim at all where no interval was given" do
      answer = durability.assess(mark: "5mC", dividing: false)
      expect(answer[:answer]).to eq(:not_measured)
      expect(answer[:notes].join(" ")).to include("absence of one")
    end

    it "says durability is the interval it was measured over" do
      expect(durability.assess(mark: "5mC", dividing: false, interval_days: 90)[:notes]
               .join(" ")).to include("interval it was measured over")
    end

    it "uses the word permanent only to deny it" do
      answer = durability.assess(mark: "5mC", dividing: true, interval_days: 90)
      sentences = (answer[:notes] + answer[:questions].values).join(" ").split(/(?<=\.)\s+/)
      claiming = sentences.grep(/permanent|irreversible|for life|forever/i)
      expect(claiming).to all(match(/Nothing here is|is not|never/i))
    end

    it "says heritable means mitotic, not transgenerational" do
      expect(durability.assess(mark: "5mC", dividing: true, interval_days: 30)[:notes]
               .join(" ")).to include("mitotic")
    end

    it "expects dilution where the cells divide and the mark is not maintained" do
      answer = durability.assess(mark: "H3K4me3", dividing: true, interval_days: 30)
      expect(answer[:answer]).to eq(:measured_but_dilution_expected)
    end

    it "treats DNA methylation as maintained through division" do
      answer = durability.assess(mark: "5mC", dividing: true, interval_days: 30)
      expect(answer[:copied]).to be(true)
    end

    it "puts H3K27me3 between the two cases rather than in either" do
      answer = durability.assess(mark: "H3K27me3", dividing: true, interval_days: 30)
      expect(answer[:copied]).to eq(:partly)
      expect(answer[:notes].join(" ")).to include("between the two")
    end

    it "says a population mean cannot tell weakening from reverting" do
      expect(durability.assess(mark: "5mC", dividing: false, interval_days: 30)[:notes]
               .join(" ")).to include("mosaic question")
    end

    it "says redosing is limited by immunity, which is measured" do
      expect(durability.assess(mark: "5mC", dividing: false, interval_days: 30)[:notes]
               .join(" ")).to include("Redosing is limited by immunity")
    end

    it "refuses an assessment with no mark" do
      expect { durability.assess(mark: "", dividing: false) }
        .to raise_error(RbBioLab::ValidationError, /which mark/)
    end
  end

  describe "what this version refuses to say" do
    def every_answer
      [attributes.panel(:rnp).to_s, impurities.report(measured: { endotoxin: 1 }).to_s,
       stability.scan("AAANGMC").to_s, biomarkers.plan(panels: %i[complement research]).to_s,
       durability.assess(mark: "5mC", dividing: true, interval_days: 90).to_s].join(" ")
    end

    it "never says a value is within limits or acceptable" do
      expect(every_answer).not_to match(/within limits|within specification|acceptable level/i)
    end

    it "never says a batch may be released" do
      expect(every_answer).not_to match(/may be released|release the batch|fit for release/i)
    end

    it "never calls a product safe for a patient" do
      expect(every_answer).not_to match(/safe for (a|the) patient/)
    end
  end
end
