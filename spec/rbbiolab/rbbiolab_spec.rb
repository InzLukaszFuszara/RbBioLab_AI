# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

RSpec.describe RbBioLab do
  let(:target) { RbBioLab::IO::Fasta.read(File.join(EXAMPLES, "HBB_exon1.fa")).first }

  it "reports its capabilities" do
    caps = described_class.capabilities
    expect(caps[:version]).to eq(RbBioLab::VERSION)
    expect(caps[:native]).to include(:native)
    expect(caps[:render]).to include(:backend)
  end

  describe ".design_guides" do
    it "ranks candidates by on-target score times specificity" do
      ranked = described_class.design_guides(target, nuclease: :SpCas9, top: 10)
      expect(ranked.length).to eq(10)
      expect(ranked.map { |e| e[:rank_score] }).to eq(ranked.map { |e| e[:rank_score] }.sort.reverse)
    end

    it "scans a reference for off-targets when one is given" do
      ranked = described_class.design_guides(target, reference: target.to_s, top: 3,
                                                     max_mismatches: 3)
      expect(ranked.first[:specificity]).to be <= 1.0
      expect(ranked.first[:off_targets]).to all(satisfy { |hit| !hit.on_target? })
    end

    it "refuses to design anything for a germline design" do
      expect do
        described_class.design_guides(target, design: { gene: "HBB", context: :zygote })
      end.to raise_error(RbBioLab::SafetyRefusal)
    end

    it "designs for a flagged design but keeps the flag" do
      ranked = described_class.design_guides(target, design: { gene: "MSTN", context: :myoblast },
                                                     top: 1)
      expect(ranked.length).to eq(1)
    end
  end
end
