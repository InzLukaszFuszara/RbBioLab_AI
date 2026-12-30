# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Fetches the crop sequences the five crop tutorials work on, through the
# application's own reference-data layer, and writes them under
# examples/crops/ with a provenance record beside them.
#
#   ruby tools/fetch_crop_examples.rb
#   ruby tools/fetch_crop_examples.rb rice wheat
#
# Nothing here is written from memory: every base comes from Ensembl Plants or
# NCBI in this run, and provenance.json records the request that produced it,
# so a reader can repeat the fetch and get the same file.

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "fileutils"
require "json"
require "rbbiolab"
require "rbbiolab/data/client"
require "rbbiolab/io/fasta"

OUT = File.expand_path("../examples/crops", __dir__)
FileUtils.mkdir_p(OUT)

ensembl = RbBioLab::Data::Ensembl.new
ncbi = RbBioLab::Data::NCBI.new
provenance = []

# Writes one record and notes where it came from.
def emit(name, sequence, provenance, description:, source:, request:)
  path = File.join(OUT, "#{name}.fa")
  record = RbBioLab::Sequence.new(sequence.to_s, id: name, description: description)
  RbBioLab::IO::Fasta.write(path, [record])
  provenance << { file: "#{name}.fa", bases: sequence.to_s.length, source: source,
                  request: request, description: description }
  puts(format("%-28s %6d bases  %s", "#{name}.fa", sequence.to_s.length, source))
end

# Rice: the promoters of the three SWEET genes Oliva 2019 edited, as the gene
# region with 1.5 kb of upstream sequence, which is where the TAL-effector
# binding elements sit.
def rice(ensembl, provenance)
  {
    "rice_SWEET11_promoter" => ["Os08g0535200", "SWEET11 / Xa13 (Os8N3)"],
    "rice_SWEET13_promoter" => ["Os12g0476200", "SWEET13 / Xa25 (Os12N3)"],
    "rice_SWEET14_promoter" => ["Os11g0508600", "SWEET14 (Os11N3)"]
  }.each do |name, (gene, label)|
    sequence = ensembl.sequence_id(gene, expand_5prime: 1500)
    emit(name, sequence.to_s[0, 2000], provenance,
         description: "Oryza sativa IRGSP-1.0 #{gene} #{label}, 1500 bp upstream plus the " \
                      "first 500 bp of the gene",
         source: "Ensembl Plants REST (rest.ensembl.org), Apache-2.0",
         request: "sequence/id/#{gene}?type=genomic;expand_5prime=1500")
  end
end

# Wheat: the three MLO homoeologs, as full gene regions, so that one spacer can
# be asked about all three subgenomes.
def wheat(ensembl, provenance)
  {
    "wheat_TaMLO_A1" => %w[TraesCS5A02G494800 5A],
    "wheat_TaMLO_B1" => %w[TraesCS4B02G322700 4B],
    "wheat_TaMLO_D1" => %w[TraesCS4D02G319100 4D]
  }.each do |name, (gene, chromosome)|
    sequence = ensembl.sequence_id(gene)
    emit(name, sequence, provenance,
         description: "Triticum aestivum IWGSC RefSeq #{gene}, MLO on chromosome #{chromosome}",
         source: "Ensembl Plants REST (rest.ensembl.org), Apache-2.0",
         request: "sequence/id/#{gene}?type=genomic")
  end
end

# Tomato: the SlMlo1 locus Nekrasov 2017 deleted 48 bp from.
def tomato(ncbi, provenance)
  text = ncbi.efetch("nuccore", "NC_090803.1", rettype: "fasta", retmode: "text",
                                               seq_start: 40_539_500, seq_stop: 40_542_400, strand: 2)
  record = RbBioLab::IO::Fasta.parse(text).first
  emit("tomato_SlMlo1", record, provenance,
       description: "Solanum lycopersicum NC_090803.1 chromosome 4 40539500-40542400 reverse " \
                    "strand, the 5' end of MLO1 (NCBI Gene 778228; Solyc04g049090)",
       source: "NCBI Nucleotide (eutils.ncbi.nlm.nih.gov), US Government public domain",
       request: "efetch nuccore NC_090803.1 40539500-40542400 strand 2")
end

# Cassava: the two nCBP loci Gomez 2019 knocked out, as genomic regions, so that
# intron 1 is in the file and an intron-retaining allele can be modelled.
def cassava(ncbi, provenance)
  [{ name: "cassava_nCBP1", acc: "NC_035169.2", from: 33_951_200, to: 33_954_600, strand: 2,
     label: "LOC110622140 on chromosome 9, nCBP-1 (nCBP_me1, KY673625)" },
   { name: "cassava_nCBP2", acc: "NC_035168.2", from: 38_697_700, to: 38_701_400, strand: 1,
     label: "LOC110620921 on chromosome 8, nCBP-2 (nCBP_me2, KY673623)" }].each do |entry|
    name, acc, from, to, strand, label = entry.values_at(:name, :acc, :from, :to, :strand, :label)
    text = ncbi.efetch("nuccore", acc, rettype: "fasta", retmode: "text",
                                       seq_start: from, seq_stop: to, strand: strand)
    record = RbBioLab::IO::Fasta.parse(text).first
    emit(name, record, provenance,
         description: "Manihot esculenta #{acc} #{from}-#{to}, #{label}",
         source: "NCBI Nucleotide (eutils.ncbi.nlm.nih.gov), US Government public domain",
         request: "efetch nuccore #{acc} #{from}-#{to} strand #{strand}")
  end
end

# Banana: the reference genome of banana streak OL virus, the virus whose
# integrated copy Tripathi 2019 cut in the B genome.
def banana(ncbi, provenance)
  text = ncbi.efetch("nuccore", "NC_003381.1", rettype: "fasta", retmode: "text")
  record = RbBioLab::IO::Fasta.parse(text).first
  emit("banana_BSOLV_genome", record, provenance,
       description: "Banana streak OL virus complete genome NC_003381.1, the sequence whose " \
                    "integrated copy is eBSOLV in the Musa balbisiana B genome",
       source: "NCBI RefSeq (eutils.ncbi.nlm.nih.gov), US Government public domain",
       request: "efetch nuccore NC_003381.1")
end

requested = ARGV.empty? ? %w[rice wheat tomato cassava banana] : ARGV
requested.each do |group|
  case group
  when "rice" then rice(ensembl, provenance)
  when "wheat" then wheat(ensembl, provenance)
  when "tomato" then tomato(ncbi, provenance)
  when "cassava" then cassava(ncbi, provenance)
  when "banana" then banana(ncbi, provenance)
  else abort("unknown group #{group.inspect}")
  end
end

path = File.join(OUT, "provenance.json")
existing = File.exist?(path) ? JSON.parse(File.read(path), symbolize_names: true)[:records] : []
kept = existing.reject { |record| provenance.any? { |fresh| fresh[:file] == record[:file] } }
File.write(path, "#{JSON.pretty_generate({ fetched_with: "tools/fetch_crop_examples.rb",
                                           records: (kept + provenance).sort_by { |r| r[:file] } })}\n")
puts("provenance.json written")
