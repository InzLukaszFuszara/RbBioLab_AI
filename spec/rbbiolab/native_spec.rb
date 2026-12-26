# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab::Native do
  # KNOWLEDGE.md §2: every native kernel has a pure-Ruby fallback with identical
  # semantics, and both are covered by the same cases.
  let(:reference) do
    "ACGTTGCAATCGAAGGCTTACGTTGCAATCTAAGGTTTTACGTTGCAATGGAAGG" \
      "CCGTTGCAATCGAACCGTACGTTGCAATCGAAGG"
  end
  let(:spacer) { "ACGTTGCAATCG" }

  it "reports its capabilities" do
    expect(described_class.capabilities).to include(:native, :version, :threads)
  end

  describe "reverse complement" do
    it "agrees with the Ruby implementation" do
      skip "native library not built" unless NATIVE_AVAILABLE

      expect(described_class.revcomp(reference)).to eq(described_class.ruby_revcomp(reference))
    end

    it "complements unknown bytes to N" do
      expect(described_class.ruby_revcomp("ACGN")).to eq("NCGT")
    end
  end

  describe "PAM scan" do
    it "finds every NGG position" do
      expect(described_class.ruby_pam_scan("AAACGGTTTGGAA", "NGG")).to eq([3, 8])
    end

    it "agrees with the Ruby implementation" do
      skip "native library not built" unless NATIVE_AVAILABLE

      expect(described_class.pam_scan(reference, "NGG"))
        .to eq(described_class.ruby_pam_scan(reference, "NGG"))
    end

    it "handles an ambiguous PAM grammar" do
      # TTTV matches TTTA at 0 and TTTC at 6, but not TTTT.
      expect(described_class.ruby_pam_scan("TTTAGCTTTCG", "TTTV")).to eq([0, 6])
      expect(described_class.ruby_pam_scan("TTTTTT", "TTTV")).to be_empty
    end

    it "rejects a PAM code outside the alphabet" do
      expect { described_class.ruby_pam_scan("ACGT", "NXG") }
        .to raise_error(RbBioLab::SequenceError, /bad PAM code/)
    end
  end

  describe "off-target scan" do
    it "finds the exact site with no mismatches" do
      expect(described_class.ruby_offtarget_scan(reference, spacer, 0))
        .to include([0, :plus, 0])
    end

    it "widens the hit set as the mismatch budget grows" do
      tight = described_class.ruby_offtarget_scan(reference, spacer, 0)
      loose = described_class.ruby_offtarget_scan(reference, spacer, 2)
      expect(loose.length).to be > tight.length
    end

    it "agrees with the Ruby implementation for budgets 0 to 3" do
      skip "native library not built" unless NATIVE_AVAILABLE

      (0..3).each do |budget|
        expect(described_class.offtarget_scan(reference, spacer, budget))
          .to eq(described_class.ruby_offtarget_scan(reference, spacer, budget)),
              "budget #{budget} differs between the native kernel and the Ruby fallback"
      end
    end

    it "agrees with the Ruby implementation over a long reference" do
      skip "native library not built" unless NATIVE_AVAILABLE

      long = reference * 400
      expect(described_class.offtarget_scan(long, spacer, 2))
        .to eq(described_class.ruby_offtarget_scan(long, spacer, 2))
    end
  end
end
