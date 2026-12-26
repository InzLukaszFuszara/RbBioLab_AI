# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

Given("an empty reference-data cache") do
  @cache_root = Dir.mktmpdir
  @cache = RbBioLab::Data::Cache.new(root: @cache_root)
  @calls = 0
  @transport = lambda do |_uri|
    @calls += 1
    [200, '{"id":"ENSG00000244734","display_name":"HBB"}']
  end
end

Given("the gene {string} has been fetched from Ensembl") do |id|
  RbBioLab::Data::Ensembl.new(cache: @cache, transport: @transport).gene(id)
end

When("I fetch the gene {string} from Ensembl twice") do |id|
  client = RbBioLab::Data::Ensembl.new(cache: @cache, transport: @transport)
  2.times { client.gene(id) }
end

When("I go offline") do
  @cache = RbBioLab::Data::Cache.new(root: @cache_root, offline: true)
end

Then("the service was called once") do
  expect(@calls).to eq(1)
end

Then("the cache records the Ensembl attribution") do
  expect(@cache.attributions.join).to match(/Ensembl/)
end

Then("fetching the same gene still works") do
  client = RbBioLab::Data::Ensembl.new(cache: @cache, transport: @transport)
  expect(client.gene("ENSG00000244734")[:display_name]).to eq("HBB")
end

Then("fetching an uncached gene tells me what is missing") do
  client = RbBioLab::Data::Ensembl.new(cache: @cache, transport: @transport)
  expect { client.gene("ENSG00000000001") }
    .to raise_error(RbBioLab::Error, /offline: ensembl/)
end

Then("the source {string} is marked as restricted") do |name|
  expect(RbBioLab::Data::Source[name]).to be_restricted
end

Then("its attribution warns about the restriction") do
  expect(RbBioLab::Data::Source[:omim].attribution).to match(/Restricted terms/)
end

Then("{string}, {string} and {string} all mean chromosome {string} in GRCh38") do |a, b, c, canonical|
  assembly = RbBioLab::Data::Assembly[:GRCh38]
  expect([a, b, c].map { |name| assembly.resolve(name) }).to all(eq(canonical))
end

Then("{string} is refused as unknown") do |name|
  expect { RbBioLab::Data::Assembly[:GRCh38].resolve(name) }
    .to raise_error(RbBioLab::UnknownComponentError)
end
