# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "spec_helper"
require "rbbiolab"
require "json"
require "tmpdir"

# Module 17: the proteome as reference data. The discipline is the same as
# module 1's — nothing ships, every file is the user's own, every claim carries
# its level — and these examples check the parts of that which are easy to let
# slip when a new source is added.
RSpec.describe "the proteome as reference data" do
  let(:catalogue) { RbBioLab::Proteome::Catalogue }
  let(:features) { RbBioLab::Proteome::Features }
  let(:abundance) { RbBioLab::Proteome::Abundance }
  let(:interactions) { RbBioLab::Proteome::Interactions }
  let(:directory) { @directory }

  around do |example|
    Dir.mktmpdir("proteome") do |path|
      @directory = path
      example.run
    end
  end

  def write(name, content)
    path = File.join(directory, name)
    File.write(path, content)
    path
  end

  def uniprot_json
    write("P68871.json", JSON.dump(
                           "primaryAccession" => "P68871",
                           "proteinDescription" => {
                             "recommendedName" => { "fullName" => { "value" => "Haemoglobin subunit beta" } }
                           },
                           "genes" => [{ "geneName" => { "value" => "HBB" } }],
                           "organism" => { "scientificName" => "Homo sapiens" },
                           "sequence" => { "length" => 147 },
                           "features" => [
                             { "type" => "Domain", "description" => "Globin",
                               "location" => { "start" => { "value" => 3 }, "end" => { "value" => 147 } },
                               "evidences" => [{ "evidenceCode" => "ECO:0000255" }] },
                             { "type" => "Modified residue", "description" => "N-acetylvaline",
                               "location" => { "start" => { "value" => 1 }, "end" => { "value" => 1 } } },
                             { "type" => "Natural variant", "description" => "in sickle cell anaemia",
                               "location" => { "start" => { "value" => 7 }, "end" => { "value" => 7 } } },
                             { "type" => "Sequence conflict", "description" => "ignored",
                               "location" => { "start" => { "value" => 9 }, "end" => { "value" => 9 } } }
                           ],
                           "comments" => [
                             { "commentType" => "ALTERNATIVE PRODUCTS",
                               "isoforms" => [
                                 { "isoformIds" => ["P68871-1"], "name" => { "value" => "1" },
                                   "isoformSequenceStatus" => "Displayed" },
                                 { "isoformIds" => ["P68871-2"], "name" => { "value" => "2" },
                                   "isoformSequenceStatus" => "Described" }
                               ] }
                           ]
                         ))
  end

  describe "the source catalogue" do
    it "answers which source provides each kind of data" do
      expect(catalogue.kinds).to include(:entries, :abundance, :interactions, :modifications)
      expect(catalogue.for(:interactions).map(&:name)).to eq(%i[string biogrid corum])
    end

    it "states the terms before a fetch, restricted ones named as restricted" do
      lines = catalogue.before_fetch(:modifications).join(" ")
      expect(lines).to include("PhosphoSitePlus", "RESTRICTED")
      expect(lines).to include("No dataset ships with this application")
    end

    it "treats a restricted source as not redistributable through this application" do
      expect(catalogue.redistributable?(:phosphosite)).to be false
      expect(catalogue.redistributable?(:uniprot)).to be true
      expect(catalogue.restricted.map(&:name)).to contain_exactly(:phosphosite, :dbptm)
    end

    it "gives every registered proteome source a licence and a base URL" do
      catalogue.all.each_key do |name|
        source = RbBioLab::Data::Source[name]
        expect(source.licence).not_to be_empty
        expect(source.base_url).to start_with("http")
        expect(source.attribution).to include(source.title)
      end
    end

    it "raises for a kind nobody registered rather than answering emptily" do
      expect { catalogue.for(:vibes) }.to raise_error(RbBioLab::UnknownComponentError)
    end
  end

  describe "protein features" do
    subject(:entry) { features.read_json(uniprot_json) }

    it "reads the domains, modifications and variants an edit touches" do
      expect(entry.domains.map(&:description)).to eq(["Globin"])
      expect(entry.modifications.length).to eq(1)
      expect(entry.variants.first.description).to include("sickle cell")
    end

    it "keeps only the feature kinds it knows what to do with" do
      expect(entry.features.map(&:kind)).not_to include("Sequence conflict")
    end

    it "answers what covers a residue" do
      expect(entry.at(7).map(&:kind)).to contain_exactly("Domain", "Natural variant")
      expect(entry.at(1).map(&:kind)).to contain_exactly("Modified residue")
    end

    it "lists every isoform and says which the positions are numbered in" do
      expect(entry.isoforms.length).to eq(2)
      expect(entry.isoforms.select(&:canonical?).map(&:id)).to eq(["P68871-1"])
    end

    it "warns that an edit lands in one isoform and not another" do
      expect(features::ISOFORM_WARNING).to include("lands in one isoform and not another")
    end

    it "carries UniProt's attribution on its claim, as CC BY 4.0 requires" do
      expect(entry.claims.first.source).to include("UniProt", "CC BY 4.0")
    end

    it "refuses a file that is not a UniProt entry" do
      expect { features.read_json(write("x.json", "{}")) }
        .to raise_error(RbBioLab::FormatError)
    end

    it "reads a tab-separated export as the entries it holds, with no invented features" do
      path = write("export.tsv", "Entry\tGene Names\tOrganism\tLength\n" \
                                 "P68871\tHBB HBD\tHomo sapiens\t147\n")
      found = features.read_table(path)
      expect(found.first.gene).to eq("HBB")
      expect(found.first.features).to be_empty
    end
  end

  describe "abundance" do
    let(:paxdb) do
      write("pax.txt", "#an abundance file\n1\t9606.ENSP00000333994\t1200.5\n" \
                       "2\t9606.ENSP00000000233\t12.25\n")
    end

    it "carries the tissue on every reading" do
      table = abundance.read_paxdb(paxdb, tissue: "liver")
      expect(table.readings.map(&:tissue).uniq).to eq(["liver"])
      expect(table.readings.first.claim.to_s).to include("in liver")
    end

    it "refuses to read an abundance file without a tissue" do
      expect { abundance.read_paxdb(paxdb, tissue: "") }
        .to raise_error(RbBioLab::ValidationError, /measurement in one tissue/)
    end

    it "gives no copies per cell, and says why" do
      expect(abundance.read_paxdb(paxdb, tissue: "liver").notes.join(" "))
        .to include("no copy number is given")
    end

    it "reports a protein missing from the file as not measured, not as absent" do
      table = abundance.read_paxdb(paxdb, tissue: "liver")
      expect(table.for("ENSP00000999999")).to be_nil
      expect(table.notes.join(" ")).to include("not a measurement of absence")
    end

    it "reads the atlas localisation export" do
      path = write("loc.tsv", "Gene name\tUniprot\tMain location\tReliability\n" \
                              "HBB\tP68871\tCytosol,Nucleoplasm\tApproved\n")
      place = abundance.read_atlas_locations(path).first
      expect(place.locations).to eq(%w[Cytosol Nucleoplasm])
      expect(place.to_s).to include("Approved")
    end
  end

  describe "interactions" do
    let(:links) do
      write("links.txt", "protein1 protein2 neighborhood fusion cooccurence coexpression " \
                         "experimental database textmining combined_score\n" \
                         "A B 0 0 0 120 0 0 300 450\n" \
                         "A C 0 0 0 0 800 900 100 950\n" \
                         "A D 0 0 0 0 0 0 200 200\n")
    end

    it "keeps the channels, so an inferred edge is distinguishable" do
      edges = interactions.read_string(links)
      expect(edges.map(&:from)).to eq(%w[A A])
      expect(edges.find { |edge| edge.to == "B" }).to be_inferred
      expect(edges.find { |edge| edge.to == "C" }).not_to be_inferred
    end

    it "drops edges below the score asked for" do
      expect(interactions.read_string(links, minimum: 0.9).length).to eq(1)
    end

    it "says a score is an association and not a measurement of binding" do
      edges = interactions.read_string(links)
      expect(interactions.notes(edges: edges).join(" "))
        .to include("not a measurement of binding")
      expect(interactions.notes(edges: edges).join(" ")).to include("rest on inferred channels alone")
    end

    it "reads a BioGRID export as experiments, with the method on each" do
      path = write("biogrid.tsv", "#BioGRID ID Interactor A\tOfficial Symbol Interactor A\t" \
                                  "Official Symbol Interactor B\tExperimental System\t" \
                                  "Experimental System Type\n" \
                                  "1\tHBB\tAHSP\tAffinity Capture-MS\tphysical\n")
      edge = interactions.read_biogrid(path).first
      expect(edge.from).to eq("HBB")
      expect(edge.method_used).to eq("Affinity Capture-MS")
      expect(edge.evidence).to eq(:published_once)
    end

    it "reads CORUM complexes and says a composition is a snapshot" do
      path = write("corum.tsv", "ComplexID\tComplexName\tOrganism\tsubunits(UniProt IDs)\n" \
                                "1\tHaemoglobin\tHuman\tP68871;P69905\n")
      complexes = interactions.read_corum(path)
      expect(complexes.first.subunits).to eq(%w[P68871 P69905])
      expect(interactions.complexes_with(complexes, "P68871").length).to eq(1)
      expect(interactions.notes(complexes: complexes).join(" ")).to include("is a composition reported")
    end

    it "says no interaction database ships with the application" do
      expect(interactions.notes.join(" ")).to include("No interaction database ships")
    end
  end
end
