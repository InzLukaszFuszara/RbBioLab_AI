# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "tmpdir"

RSpec.describe RbBioLab::Data do
  describe RbBioLab::Data::Source do
    it "knows the licence and attribution of a source" do
      expect(described_class[:ensembl].attribution).to match(%r{Ensembl .*https://rest\.ensembl\.org})
    end

    it "marks a restricted source and says so in its attribution" do
      expect(described_class[:omim]).to be_restricted
      expect(described_class[:omim].attribution).to match(/Restricted terms/)
      expect(described_class.restricted.map(&:name)).to include(:omim)
    end

    it "raises for an unknown source" do
      expect { described_class[:nowhere] }
        .to raise_error(RbBioLab::UnknownComponentError, /unknown data source/)
    end

    it "collects the attributions a report needs" do
      expect(described_class.attributions(%i[ensembl gnomad]).length).to eq(2)
    end
  end

  describe RbBioLab::Data::Assembly do
    subject(:grch38) { described_class[:GRCh38] }

    it "accepts the common spellings of an assembly" do
      expect(described_class["hg38"].name).to eq(:GRCh38)
      expect(described_class["chm13"].name).to eq(:"T2T-CHM13")
    end

    it "resolves chromosome spellings onto one canonical name" do
      expect(grch38.resolve("chr11")).to eq("11")
      expect(grch38.resolve("11")).to eq("11")
      expect(grch38.resolve("chrX")).to eq("X")
      expect(grch38.resolve("NC_000011")).to eq("11")
      expect(grch38.resolve("chrM")).to eq("MT")
    end

    it "refuses a name that belongs to no chromosome instead of matching nothing" do
      expect { grch38.resolve("chr99") }
        .to raise_error(RbBioLab::UnknownComponentError, /not a chromosome/)
      expect(grch38.chromosome?("chr99")).to be(false)
    end

    it "knows the chromosome lengths" do
      expect(grch38.length("chr11")).to eq(135_086_622)
      expect(grch38.total_length).to be > 3_000_000_000
    end

    it "marks T2T-CHM13 as a complete assembly" do
      expect(described_class[:"T2T-CHM13"]).to be_complete
      expect(grch38).not_to be_complete
    end
  end

  describe RbBioLab::Data::Cache do
    around { |example| Dir.mktmpdir { |dir| @root = dir and example.run } }

    def cache(**options) = described_class.new(root: @root, **options)

    it "stores and returns bytes with their metadata" do
      store = cache
      store.fetch(:ensembl, "lookup/ENSG1") { "payload" }

      expect(store.read(:ensembl, "lookup/ENSG1")).to eq("payload")
      entry = store.entries.first
      expect(entry[:source]).to eq("ensembl")
      expect(entry[:bytes]).to eq(7)
      expect(entry[:attribution]).to match(/Ensembl/)
    end

    it "serves the second call without calling the fetcher again" do
      store = cache
      calls = 0
      2.times { store.fetch(:ensembl, "k") { calls += 1 and "v" } }
      expect(calls).to eq(1)
    end

    it "refetches an entry that is older than the time to live" do
      store = cache
      store.fetch(:ensembl, "k") { "old" }
      File.utime(Time.now - 120, Time.now - 120, store.path_for(:ensembl, "k"))

      expect(store.fetch(:ensembl, "k", ttl: 60) { "new" }).to eq("new")
    end

    it "refuses a miss while offline, naming what is missing" do
      store = cache(offline: true)
      expect { store.fetch(:ensembl, "lookup/ENSG1") { "payload" } }
        .to raise_error(RbBioLab::Error, %r{offline: ensembl/lookup/ENSG1})
    end

    it "serves a hit while offline" do
      cache.fetch(:ensembl, "k") { "v" }
      expect(cache(offline: true).fetch(:ensembl, "k")).to eq("v")
    end

    it "rejects an unknown source before writing anything" do
      expect { cache.fetch(:nowhere, "k") { "v" } }
        .to raise_error(RbBioLab::UnknownComponentError)
      expect(cache.entries).to be_empty
    end

    it "lists one attribution per source it holds data from" do
      store = cache
      store.fetch(:ensembl, "a") { "1" }
      store.fetch(:ensembl, "b") { "2" }
      store.fetch(:gnomad, "c") { "3" }
      expect(store.attributions.length).to eq(2)
    end

    it "deletes an entry" do
      store = cache
      store.fetch(:ensembl, "k") { "v" }
      expect(store.delete(:ensembl, "k")).to be(true)
      expect(store.include?(:ensembl, "k")).to be(false)
    end
  end

  describe RbBioLab::Data::Client do
    around { |example| Dir.mktmpdir { |dir| @root = dir and example.run } }

    let(:cache) { RbBioLab::Data::Cache.new(root: @root) }

    it "builds a URI from the source's base URL" do
      client = RbBioLab::Data::Ensembl.new(cache: cache, transport: ->(_uri) { [200, "{}"] })
      expect(client.build_uri("lookup/id/X", { expand: 1 }).to_s)
        .to eq("https://rest.ensembl.org/lookup/id/X?expand=1")
    end

    it "sends a User-Agent that names the software and no personal data" do
      client = RbBioLab::Data::Ensembl.new(cache: cache, transport: ->(_uri) { [200, "{}"] })
      expect(client.user_agent).to eq("RbBioLab-AI/#{RbBioLab::VERSION} " \
                                      "(+https://github.com/InzLukaszFuszara/RbBioLab_AI)")
    end

    it "caches the response, so the transport is called once" do
      calls = 0
      client = RbBioLab::Data::Ensembl.new(cache: cache,
                                           transport: lambda { |_uri|
                                             calls += 1
                                             [200, '{"id":"ENSG1"}']
                                           })
      2.times { client.gene("ENSG1") }
      expect(calls).to eq(1)
    end

    it "parses a JSON answer" do
      client = RbBioLab::Data::Ensembl.new(cache: cache,
                                           transport: ->(_uri) { [200, '{"id":"ENSG1"}'] })
      expect(client.gene("ENSG1")[:id]).to eq("ENSG1")
    end

    it "reports an error status rather than caching it" do
      client = RbBioLab::Data::Ensembl.new(cache: cache, transport: ->(_uri) { [503, "busy"] })
      expect { client.gene("ENSG1") }.to raise_error(RbBioLab::Error, /answered 503/)
      expect(cache.entries).to be_empty
    end

    it "says plainly when a service answers with something that is not JSON" do
      client = RbBioLab::Data::Ensembl.new(cache: cache, transport: ->(_uri) { [200, "<html>"] })
      expect { client.gene("ENSG1") }.to raise_error(RbBioLab::FormatError, /did not return JSON/)
    end

    it "returns a region as a Sequence carrying its genomic offset" do
      body = '{"id":"chromosome:GRCh38:11:5225464:5225480:-1","seq":"ACGTTGCAATCGAAGGC"}'
      client = RbBioLab::Data::Ensembl.new(cache: cache, transport: ->(_uri) { [200, body] })
      sequence = client.sequence_region("11:5225464..5225480:-1")

      expect(sequence).to be_a(RbBioLab::Sequence)
      expect(sequence.offset).to eq(5_225_463)
      expect(sequence.to_s).to eq("ACGTTGCAATCGAAGGC")
    end

    it "adds the user's NCBI key to the request when there is one" do
      seen = nil
      client = RbBioLab::Data::NCBI.new(cache: cache, api_key: "secret",
                                        transport: lambda { |uri|
                                          seen = uri
                                          [200, "{}"]
                                        })
      client.esearch("clinvar", "HBB")
      expect(seen.to_s).to include("api_key=secret")
    end

    it "searches UniProt" do
      client = RbBioLab::Data::UniProt.new(cache: cache,
                                           transport: ->(_uri) { [200, '{"results":[]}'] })
      expect(client.search("gene:HBB")[:results]).to eq([])
    end
  end
end
