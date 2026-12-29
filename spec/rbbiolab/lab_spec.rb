# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "tmpdir"

RSpec.describe RbBioLab::Lab do
  let(:steps) do
    [{ text: "Thaw the RNP on ice", duration_min: 10, critical: true },
     { text: "Electroporate at 1700 V, 20 ms", duration_min: 5, critical: true },
     { text: "Plate at 1e5 cells per well", duration_min: 15 }]
  end

  describe RbBioLab::Lab::Protocol do
    subject(:protocol) { described_class.build(name: "RNP electroporation", steps: steps) }

    it "numbers the steps in the order they are given" do
      expect(protocol.steps.map(&:number)).to eq([1, 2, 3])
    end

    it "sums the declared hands-on time" do
      expect(protocol.duration_min).to eq(30)
    end

    it "is frozen, so a published version cannot be edited in place" do
      expect(protocol).to be_frozen
    end

    it "gives the same digest for the same content" do
      again = described_class.build(name: "RNP electroporation", steps: steps)
      expect(again.digest).to eq(protocol.digest)
    end

    it "changes the digest when a step changes" do
      changed = steps.dup
      changed[1] = { text: "Electroporate at 1400 V, 20 ms", duration_min: 5 }
      other = described_class.build(name: "RNP electroporation", steps: changed)
      expect(other.digest).not_to eq(protocol.digest)
    end

    it "refuses a step with no text, because it cannot be followed" do
      expect { described_class.build(name: "x", steps: [{ duration_min: 5 }]) }
        .to raise_error(RbBioLab::Error, /no text/)
    end

    it "refuses a protocol with no steps" do
      expect { described_class.build(name: "x", steps: []) }
        .to raise_error(RbBioLab::Error, /at least one step/)
    end

    describe ".revise" do
      subject(:revision) do
        described_class.revise(protocol, steps: steps + [{ text: "Change the medium at 24 h" }])
      end

      it "advances the version" do
        expect(revision.version).to eq(2)
      end

      it "names the digest of the version it supersedes" do
        expect(revision.supersedes).to eq(protocol.digest)
      end

      it "carries the materials over when they are not given" do
        with_materials = described_class.build(name: "x", steps: steps,
                                               materials: [{ item: "Cas9", amount: 10, unit: "ug" }])
        expect(described_class.revise(with_materials).materials.map(&:item)).to eq(["Cas9"])
      end
    end

    describe ".diff" do
      it "names the step that was added and the one whose text changed" do
        changed = steps.dup
        changed[0] = { text: "Thaw the RNP at room temperature", duration_min: 10 }
        revision = described_class.revise(protocol, steps: changed + [{ text: "Count the cells" }])
        diff = described_class.diff(protocol, revision)
        expect(diff).to include(added: [4], removed: [], changed: [1])
      end
    end

    it "tells a record whether it followed this exact version" do
      expect(described_class.followed?(protocol, protocol.digest)).to be(true)
      expect(described_class.followed?(protocol, "0" * 64)).to be(false)
    end
  end

  describe RbBioLab::Lab::Inventory do
    subject(:inventory) { described_class.new }

    before do
      inventory.add(kind: :plasmid, name: "pX458-HBB-g3", amount: 40, unit: "ug",
                    location: "-20 box 3 A1")
    end

    it "opens with the amount it was given" do
      expect(inventory.stock("pX458-HBB-g3")).to eq(40.0)
    end

    it "subtracts what is consumed" do
      inventory.consume(name: "pX458-HBB-g3", amount: 5)
      expect(inventory.stock("pX458-HBB-g3")).to eq(35.0)
    end

    it "refuses to go negative, because a freezer cannot owe you plasmid" do
      expect { inventory.consume(name: "pX458-HBB-g3", amount: 41) }
        .to raise_error(RbBioLab::Error, /40 ug left/)
    end

    it "records a restock with its lot, so a lot-dependent result is traceable" do
      inventory.restock(name: "pX458-HBB-g3", amount: 20, lot: "mp-2026-12")
      expect(inventory.history("pX458-HBB-g3").last[:note]).to eq("lot mp-2026-12")
    end

    it "refuses an item whose kind needs a field it was not given" do
      expect { inventory.add(kind: :reagent, name: "Cas9", amount: 1, unit: "ug") }
        .to raise_error(RbBioLab::Error, /location, lot, expires_on/)
    end

    it "refuses a duplicate name" do
      expect { inventory.add(kind: :plasmid, name: "pX458-HBB-g3", amount: 1, unit: "ug", location: "x") }
        .to raise_error(RbBioLab::Error, /already in the inventory/)
    end

    it "reports an item down to a fifth of its opening amount" do
      inventory.consume(name: "pX458-HBB-g3", amount: 33)
      expect(inventory.low_stock.first).to include(name: "pX458-HBB-g3", left: 7.0)
    end

    it "reports a reagent with no expiry date as undated rather than as fine" do
      inventory.add(kind: :reagent, name: "Buffer", amount: 1, unit: "ml", location: "x",
                    lot: "l1", expires_on: nil)
      expect(inventory.expired.first).to include(name: "Buffer", status: :undated)
    end

    it "reports a reagent whose date has passed" do
      inventory.add(kind: :reagent, name: "Old buffer", amount: 1, unit: "ml", location: "x",
                    lot: "l1", expires_on: "2020-01-01")
      expect(inventory.expired.first).to include(status: :expired)
    end
  end

  describe RbBioLab::Lab::Sample::Lineage do
    subject(:lineage) { described_class.new(name: "HEK293T-HBB", cell_type: :hek293t) }

    let(:thawed) { lineage.thaw(passage: 8, vial: "wc-2026-04") }

    it "derives doublings from the split ratio, not from the passage count" do
      split = lineage.split(from: thawed[:id], ratio: 4)
      expect(lineage.cumulative_doublings(split[:id])).to eq(2.0)
    end

    it "accumulates doublings along the chain" do
      first = lineage.split(from: thawed[:id], ratio: 4)
      second = lineage.split(from: first[:id], ratio: 8)
      expect(lineage.cumulative_doublings(second[:id])).to eq(5.0)
    end

    it "refuses a 1:1 split, which is not a passage" do
      expect { lineage.split(from: thawed[:id], ratio: 1) }
        .to raise_error(RbBioLab::Error, /greater than 1/)
    end

    it "warns that no STR profile is on record" do
      expect(lineage.warnings(thawed[:id]).join(" ")).to match(/str profile/i)
    end

    it "stops warning once an authentication is recorded" do
      lineage.authenticate(test: :str, result: :match)
      lineage.authenticate(test: :mycoplasma, result: :negative)
      expect(lineage.warnings(thawed[:id])).to be_empty
    end

    it "warns when an authentication is older than its validity window" do
      lineage.authenticate(test: :str, result: :match, date: Date.today - 400)
      lineage.authenticate(test: :mycoplasma, result: :negative)
      expect(lineage.warnings(thawed[:id]).join(" ")).to match(/400 days old/)
    end

    it "reports a passage past the supplier's limit without refusing it" do
      late = lineage.thaw(passage: 44)
      expect(lineage.warnings(late[:id]).join(" ")).to match(/past the 30/)
    end

    it "refuses an unknown authentication test" do
      expect { lineage.authenticate(test: :vibes, result: :fine) }
        .to raise_error(RbBioLab::Error, /unknown authentication/)
    end
  end
end
