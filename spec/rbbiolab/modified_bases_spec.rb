# frozen_string_literal: true

require "spec_helper"

# The modified bases a basecaller wrote into the reads, read from the MM and ML
# tags the SAMtags specification describes. The tags here are written by hand
# from that specification, so each example states what the answer must be
# before the reader is asked.
RSpec.describe RbBioLab::Validation::ModifiedBases do
  let(:example) { File.join(EXAMPLES, "HBB_methylation.sam") }
  let(:report) { described_class.read(example) }

  def record(line)
    RbBioLab::IO::Sam.record(line)
  end

  def forward(tags)
    record("r1\t0\tchr11\t101\t60\t9M\t*\t0\t0\tAGCTCGCTA\tIIIIIIIII\t#{tags}")
  end

  describe ".entries" do
    it "reads the base, the strand, the code and the skip counts" do
      expect(described_class.entries("C+m,0,1;")).to eq(
        [{ base: "C", strand: "+", code: "m", implicit: true, skips: [0, 1] }]
      )
    end

    it "reads the ? flag as the caller having no opinion on the rest" do
      expect(described_class.entries("C+m?,0;").first[:implicit]).to be false
    end

    it "reads two modifications of the same base as two entries" do
      expect(described_class.entries("C+m,0;C+h,1;").map { |entry| entry[:code] })
        .to eq(%w[m h])
    end

    it "refuses something that is not a modification entry" do
      expect { described_class.entries("Z*q,0;") }
        .to raise_error(RbBioLab::Error, /not a modification entry/)
    end
  end

  describe ".calls_for" do
    it "counts the skips along the bases of the kind the tag names" do
      calls = described_class.calls_for(forward("MM:Z:C+m,0,1;\tML:B:C,230,10"))
      expect(calls.map(&:position)).to eq([103, 107])
    end

    it "turns the stored byte into the probability the specification defines" do
      calls = described_class.calls_for(forward("MM:Z:C+m,0;\tML:B:C,230"))
      expect(calls.first.probability).to be_within(1e-4).of((230 + 0.5) / 256.0)
    end

    it "calls a base above the threshold modified and one below unmodified" do
      calls = described_class.calls_for(forward("MM:Z:C+m,0,1;\tML:B:C,230,10"))
      expect(calls.map(&:call)).to eq(%i[modified unmodified])
    end

    it "leaves a base between the thresholds as no call" do
      calls = described_class.calls_for(forward("MM:Z:C+m,0;\tML:B:C,170"))
      expect(calls.first.call).to eq(:no_call)
      expect(calls.first).not_to be_called
    end

    it "counts a reverse read's bases on the strand the basecaller read" do
      reverse = record("r2\t16\tchr11\t101\t60\t9M\t*\t0\t0\tAGCTCGCTA\tIIIIIIIII\t" \
                       "MM:Z:C+m,0;\tML:B:C,250")
      call = described_class.calls_for(reverse).first
      expect(call.position).to eq(106)
      expect(call.strand).to eq(:minus)
    end

    it "walks a deletion in the alignment rather than counting through it" do
      deleted = record("r3\t0\tchr11\t101\t60\t4M2D5M\t*\t0\t0\tAGCTCGCTA\tIIIIIIIII\t" \
                       "MM:Z:C+m,1;\tML:B:C,250")
      expect(described_class.calls_for(deleted).first.position).to eq(107)
    end

    it "gives a soft-clipped base no reference position and counts from the aligned one" do
      clipped = record("r4\t0\tchr11\t101\t60\t2S7M\t*\t0\t0\tAGCTCGCTA\tIIIIIIIII\t" \
                       "MM:Z:C+m,0;\tML:B:C,250")
      expect(described_class.reference_positions(clipped).first(3)).to eq([nil, nil, 101])
      expect(described_class.calls_for(clipped).first.position).to eq(101)
    end

    it "refuses a hard-clipped read, whose counted bases are not all there" do
      clipped = record("r5\t0\tchr11\t101\t60\t2H7M\t*\t0\t0\tGCTCGCTA\tIIIIIIII\t" \
                       "MM:Z:C+m,0;\tML:B:C,250")
      expect { described_class.calls_for(clipped) }
        .to raise_error(RbBioLab::Error, /hard-clipped/)
    end

    it "gives a read with no modification tag no calls rather than a guess" do
      expect(described_class.calls_for(forward("NM:i:0"))).to be_empty
    end

    it "gives each entry its own share of the probability list" do
      calls = described_class.calls_for(forward("MM:Z:C+m,0;C+h,0;\tML:B:C,250,20"))
      expect(calls.map { |call| [call.code, call.call] })
        .to eq([["m", :modified], ["h", :unmodified]])
    end

    it "names the modification the code stands for" do
      call = described_class.calls_for(forward("MM:Z:C+m,0;\tML:B:C,250")).first
      expect(call.modification).to eq("5-methylcytosine")
    end
  end

  describe ".read" do
    it "leaves out an unmapped alignment and counts it" do
      expect(report.reads).to eq(4)
      expect(report.skipped).to eq(1)
      expect(report.notes).to include(a_string_matching(/unmapped or not the read's primary/))
    end

    it "reports the calls of the example alignment at the positions they align to" do
      expect(report.positions).to eq([5_226_901, 5_226_902, 5_226_906, 5_226_907, 5_226_908])
    end

    it "counts the no calls as their own answer" do
      expect(report.counted(:no_call)).to eq(1)
      expect(report.notes).to include(a_string_matching(/no call, not\s+unmodified/))
    end

    it "takes a threshold of the caller's own" do
      strict = described_class.read(example, threshold: 0.99)
      expect(strict.counted(:modified)).to be < report.counted(:modified)
      expect(strict.counted(:no_call)).to be > report.counted(:no_call)
    end

    it "says the call is the basecaller's and not recalculated here" do
      expect(report.limits.first).to match(/basecaller's, read back without being/)
    end

    it "sends a coverage question to the module that answers it" do
      expect(report.limits.join(" ")).to include("Validation::Mosaic")
    end

    it "refuses a file that is not there" do
      expect { described_class.read("/nowhere/reads.sam") }
        .to raise_error(RbBioLab::Error, /no such file/)
    end
  end

  describe ".pattern" do
    it "draws one string per read, with a dot where there is no call" do
      pattern = described_class.pattern(report)
      expect(pattern[:positions]).to eq(report.positions)
      expect(pattern[:reads].map(&:length)).to all(eq(report.positions.length))
      expect(pattern[:reads].join).to match(/[.01]+/)
    end

    it "lines the reads up with the positions it was given" do
      pattern = described_class.pattern(report, [5_226_902])
      expect(pattern[:reads]).to eq(%w[1 1 . .])
    end

    it "hands the methylation map something it can draw" do
      pattern = described_class.pattern(report)
      view = RbBioLab::Browser::MethylationMap.view(
        reads: pattern[:reads], positions: pattern[:positions]
      )
      expect(view.title).not_to be_empty
    end
  end
end
