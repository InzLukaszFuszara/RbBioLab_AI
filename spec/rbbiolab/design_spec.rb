# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Design do
  let(:target) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }

  describe RbBioLab::Design::Nuclease do
    it "knows the SpCas9 PAM and geometry" do
      spcas9 = described_class[:SpCas9]
      expect(spcas9.pam).to eq("NGG")
      expect(spcas9.spacer_length).to eq(20)
      expect(spcas9.pam_side).to eq(:three_prime)
    end

    it "matches a PAM through its IUPAC grammar" do
      spcas9 = described_class[:SpCas9]
      expect(spcas9.pam_matches?("AGG")).to be(true)
      expect(spcas9.pam_matches?("AGA")).to be(false)
      expect(spcas9.pam_matches?("AG")).to be(false)
    end

    it "matches the Cas12a T-rich PAM" do
      expect(described_class[:Cas12a].pam_matches?("TTTA")).to be(true)
      expect(described_class[:Cas12a].pam_matches?("TTTT")).to be(false)
    end

    it "lists the AAV-sized systems" do
      expect(described_class.aav_compatible.map(&:name)).to include(:SaCas9)
    end

    it "raises for an unknown system" do
      expect { described_class[:NotACas] }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown nuclease/)
    end
  end

  describe RbBioLab::Design::GuideFinder do
    subject(:finder) { described_class.new }

    it "finds candidates on both strands" do
      guides = finder.candidates(target, nuclease: :SpCas9)
      expect(guides.map(&:strand).uniq).to contain_exactly(:plus, :minus)
    end

    it "reports plus-strand coordinates for every candidate" do
      guides = finder.candidates(target, nuclease: :SpCas9)
      expect(guides).to all(have_attributes(start: a_value >= 0))
      expect(guides.map(&:start)).to eq(guides.map(&:start).sort)
    end

    it "extracts a protospacer of the nuclease's spacer length" do
      guides = finder.candidates(target, nuclease: :SaCas9)
      expect(guides.map(&:length).uniq).to eq([21])
    end

    it "finds a candidate next to a real PAM" do
      guide = finder.candidates(target, nuclease: :SpCas9).first
      expect(guide.nuclease.pam_matches?(guide.pam)).to be(true)
    end

    it "places the protospacer where the reference says it is" do
      guide = finder.candidates(target, nuclease: :SpCas9).find { |g| g.strand == :plus }
      expect(target.to_s[guide.start, guide.length]).to eq(guide.spacer.to_s)
    end

    it "places a minus-strand protospacer as the reverse complement of the reference" do
      guide = finder.candidates(target, nuclease: :SpCas9).find { |g| g.strand == :minus }
      slice = target.to_s[guide.start, guide.length]
      expect(RbBioLab::Native.ruby_revcomp(slice)).to eq(guide.spacer.to_s)
    end

    it "rejects a sequence shorter than one protospacer and PAM" do
      expect { finder.candidates(RbBioLab::Sequence.new("ACGT")) }
        .to raise_error(RbBioLab::SequenceError, /shorter than/)
    end

    it "refuses to design DNA guides for an RNA-targeting system" do
      expect { finder.candidates(target, nuclease: :Cas13d) }
        .to raise_error(RbBioLab::UnknownComponentError, /targets RNA/)
    end

    it "overlays patient variants onto the candidates it found" do
      guides = finder.candidates(target, nuclease: :SpCas9).first(3)
      assessed = finder.apply_variants(guides, [], chromosome: "11")
      expect(assessed.map(&:status)).to all(eq(:valid))
    end

    context "when the native kernel is available" do
      it "finds the same candidates as the Ruby fallback" do
        skip "native library not built" unless NATIVE_AVAILABLE

        native = described_class.new(native: true).candidates(target)
        ruby = described_class.new(native: false).candidates(target)
        expect(native).to eq(ruby)
      end
    end
  end

  describe RbBioLab::Design::Guide do
    let(:guide) do
      RbBioLab::Design::Guide.new(spacer: "GTTGGCCAATCTACTCCCAG", pam: "AGG", start: 100,
                                  stop: 120, strand: :plus, nuclease: :SpCas9)
    end

    it "cuts three bases from the PAM on the plus strand" do
      expect(guide.cut_site).to eq(117)
    end

    it "cuts three bases from the PAM on the minus strand" do
      minus = RbBioLab::Design::Guide.new(spacer: guide.spacer, pam: "AGG", start: 100, stop: 120,
                                          strand: :minus, nuclease: :SpCas9)
      expect(minus.cut_site).to eq(103)
    end

    it "reports the twelve PAM-proximal bases as the seed" do
      expect(guide.seed).to eq("CCAATCTACTCCCAG"[3..])
    end

    it "flags a Pol III terminator in the spacer" do
      poly = RbBioLab::Design::Guide.new(spacer: "GTTTTCCAATCTACTCCCAG", pam: "AGG", start: 0,
                                         stop: 20, strand: :plus, nuclease: :SpCas9)
      expect(poly).to be_poly_t
    end
  end

  describe RbBioLab::Design::Scoring do
    let(:guide) do
      RbBioLab::Design::Guide.new(spacer: "GTTGGCCAATCTACTCCCAG", pam: "AGG", start: 0,
                                  stop: 20, strand: :plus, nuclease: :SpCas9)
    end

    it "scores between zero and one" do
      expect(described_class.on_target(guide)).to be_between(0.0, 1.0)
    end

    it "punishes a Pol III terminator" do
      poly = RbBioLab::Design::Guide.new(spacer: "GTTTTCCAATCTACTCCCAG", pam: "AGG", start: 0,
                                         stop: 20, strand: :plus, nuclease: :SpCas9)
      expect(described_class.on_target(poly)).to be < described_class.on_target(guide)
    end

    it "punishes extreme GC content" do
      expect(described_class.gc_term(0.9)).to be < described_class.gc_term(0.55)
    end

    describe ".cfd" do
      it "scores a perfect match as 1.0" do
        expect(described_class.cfd(guide, guide.spacer.to_s, offtarget_pam: "AGG")).to eq(1.0)
      end

      it "punishes a seed mismatch more than a distal one" do
        seed = guide.spacer.to_s.dup
        seed[-2] = seed[-2] == "A" ? "C" : "A"
        distal = guide.spacer.to_s.dup
        distal[0] = distal[0] == "A" ? "C" : "A"

        expect(described_class.cfd(guide, seed)).to be < described_class.cfd(guide, distal)
      end

      it "punishes a non-canonical PAM" do
        with_pam = described_class.cfd(guide, guide.spacer.to_s, offtarget_pam: "AAA")
        expect(with_pam).to be < 0.1
      end

      it "rejects a protospacer of the wrong length" do
        expect { described_class.cfd(guide, "ACGT") }
          .to raise_error(RbBioLab::SequenceError, /lengths differ/)
      end
    end

    it "derives specificity in the style of Hsu et al. 2013" do
      expect(described_class.specificity(guide, [])).to eq(1.0)
      expect(described_class.specificity(guide, [1.0])).to eq(0.5)
    end
  end

  describe RbBioLab::Design::OffTarget do
    let(:guide) do
      finder = RbBioLab::Design::GuideFinder.new
      finder.candidates(target, nuclease: :SpCas9).find { |g| g.strand == :plus }
    end

    it "finds the guide's own site and marks it as on-target" do
      hits = described_class.scan(guide, target.to_s, max_mismatches: 0)
      expect(hits.select(&:on_target?).map(&:position)).to eq([guide.start])
    end

    it "orders hits by descending score" do
      hits = described_class.scan(guide, target.to_s, max_mismatches: 4)
      expect(hits.map(&:score)).to eq(hits.map(&:score).sort.reverse)
    end

    it "reports mismatch positions counted from the PAM" do
      # A site with two mismatches is planted next to the real locus, so the
      # expectation does not depend on what the extract happens to contain.
      planted = guide.spacer.to_s.dup
      planted[0] = planted[0] == "A" ? "C" : "A"
      planted[5] = planted[5] == "A" ? "C" : "A"
      reference = "#{target}TTTT#{planted}CGG"

      hit = described_class.scan(guide, reference, max_mismatches: 2)
                           .reject(&:on_target?)
                           .find { |h| h.mismatches == 2 && h.strand == :plus }

      expect(hit).not_to be_nil
      expect(hit.mismatch_positions(guide).length).to eq(2)
      expect(hit.mismatch_positions(guide)).to eq([guide.length, guide.length - 5])
    end

    it "derives a specificity from the scan" do
      hits = described_class.scan(guide, target.to_s, max_mismatches: 3)
      expect(described_class.specificity(guide, hits)).to be_between(0.0, 1.0)
    end

    it "refuses a reference larger than the in-memory limit and names the genome scan" do
      allow(described_class).to receive(:scan).and_call_original
      huge = instance_double(String, length: described_class::MAX_REFERENCE + 1, to_s: "")
      allow(huge).to receive(:respond_to?).with(:to_s).and_return(false)
      expect { described_class.scan(guide, huge) }
        .to raise_error(RbBioLab::Error, /in-memory limit.*scan_file/m)
    end
  end
end
