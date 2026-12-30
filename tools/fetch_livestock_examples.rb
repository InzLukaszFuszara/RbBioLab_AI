# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Fetches the farm-animal sequences the five livestock tutorials work on,
# through the application's own reference-data layer, and writes them under
# examples/livestock/ with a provenance record beside them.
#
#   ruby tools/fetch_livestock_examples.rb
#   ruby tools/fetch_livestock_examples.rb pig sheep
#
# Every base comes from NCBI Nucleotide in this run, and provenance.json records
# the request that produced it, so a reader can repeat the fetch and compare.
# The loci are those of the published studies the tutorials are checked
# against; the regions are small extracts around the edited position.

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "fileutils"
require "json"
require "rbbiolab"
require "rbbiolab/data/client"
require "rbbiolab/io/fasta"

OUT = File.expand_path("../examples/livestock", __dir__)
FileUtils.mkdir_p(OUT)

ncbi = RbBioLab::Data::NCBI.new
provenance = []

# One region to fetch: where it is, what it holds, and what to call the file.
REGIONS = [
  { name: "pig_CD163_exon7", acc: "NC_139387.1", from: 70_114_100, to: 70_115_800, strand: 1,
    species: "Sus scrofa", assembly: "Sscrofa11.1 (GCF_000003025.6)",
    label: "CD163 intron 6 to exon 8 on chromosome 5, the region Burkard et al. 2017 " \
           "excised exon 7 (SRCR5) from with guides SL26 and SL28" },
  { name: "chicken_SLC9A1_W38", acc: "NC_052554.1", from: 2_255_600, to: 2_257_100, strand: 2,
    species: "Gallus gallus", assembly: "bGalGal1.mat.broiler.GRCg7b (GCF_016699485.2)",
    label: "SLC9A1 (chNHE1) 5' end on chromosome 23, reverse strand, holding the codon for " \
           "tryptophan 38 that Koslova et al. 2020 deleted" },
  { name: "cattle_ITGB2_D128", acc: "NC_037328.1", from: 144_769_499, to: 144_770_699, strand: 2,
    species: "Bos taurus", assembly: "ARS-UCD2.0 (GCF_002263795.3)",
    label: "ITGB2 (CD18) on chromosome 1, reverse strand, around codon 128, where the BLAD " \
           "allele c.383A>G changes aspartate 128 to glycine (Shuster et al. 1992)" },
  { name: "cattle_SLC35A3_V180", acc: "NC_037330.1", from: 43_261_364, to: 43_262_564, strand: 2,
    species: "Bos taurus", assembly: "ARS-UCD2.0 (GCF_002263795.3)",
    label: "SLC35A3 on chromosome 3, reverse strand, around codon 180, where the complex " \
           "vertebral malformation allele changes valine 180 to phenylalanine (Thomsen et al. 2006)" },
  { name: "sheep_PRNP_reference", acc: "NC_056066.1", from: 46_654_600, to: 46_656_000, strand: 1,
    species: "Ovis aries", assembly: "ARS-UI_Ramb_v3.0 (GCF_016772045.2)",
    label: "PRNP open reading frame on chromosome 13 of the Rambouillet reference ewe, the " \
           "whole coding sequence in exon 3, carrying codons 136, 154 and 171" },
  { name: "sheep_PRNP_ARQ_mrna", acc: "NM_001009481.1", from: 101, to: 1_100, strand: 1,
    species: "Ovis aries", assembly: "RefSeq transcript (no assembly)",
    label: "Ovine PRNP reference transcript around the open reading frame, the haplotype the " \
           "numbering in the scrapie literature follows" }
].freeze

# Writes one record and notes where it came from.
def emit(entry, record, provenance)
  path = File.join(OUT, "#{entry[:name]}.fa")
  description = "#{entry[:species]} #{entry[:assembly]} #{entry[:acc]} " \
                "#{entry[:from]}-#{entry[:to]}: #{entry[:label]}"
  RbBioLab::IO::Fasta.write(path, [RbBioLab::Sequence.new(record.to_s, id: entry[:name],
                                                                       description: description)])
  provenance << { file: "#{entry[:name]}.fa", bases: record.to_s.length,
                  source: "NCBI Nucleotide (eutils.ncbi.nlm.nih.gov), US Government public domain",
                  request: "efetch nuccore #{entry[:acc]} #{entry[:from]}-#{entry[:to]} " \
                           "strand #{entry[:strand]}",
                  description: description }
  puts(format("%-30s %6d bases  %s", "#{entry[:name]}.fa", record.to_s.length, entry[:acc]))
end

# The two disease alleles have no deposited sequence of their own, so they are
# derived here from the reference extract that was just fetched, by the single
# substitution the paper reports and nothing else. The derivation is recorded in
# provenance.json beside the fetch, so it can be repeated and checked; no base
# of either file is typed in by hand.
DERIVED = [
  { name: "cattle_ITGB2_BLAD_allele", from: "cattle_ITGB2_D128", offset: 621, was: "A", now: "G",
    label: "the BLAD allele: the fetched ITGB2 extract with c.383A>G, the second base of codon " \
           "128, so that GAC (aspartate) reads GGC (glycine) (Shuster et al. 1992)" },
  { name: "cattle_SLC35A3_CVM_allele", from: "cattle_SLC35A3_V180", offset: 619, was: "G",
    now: "T",
    label: "the CVM allele: the fetched SLC35A3 extract with the first base of codon 180 " \
           "changed, so that GTT (valine) reads TTT (phenylalanine) (Thomsen et al. 2006)" }
].freeze

# Writes one derived allele, after checking the base it is derived from.
def derive(entry, provenance)
  source = File.join(OUT, "#{entry[:from]}.fa")
  record = RbBioLab::IO::Fasta.read(source).first
  bases = record.to_s.dup
  found = bases[entry[:offset]]
  found == entry[:was] or
    abort("#{entry[:from]} has #{found} at #{entry[:offset]}, not #{entry[:was]}: " \
          "the extract moved, so the derivation would be wrong")
  bases[entry[:offset]] = entry[:now]
  description = "Derived from #{entry[:from]}.fa: #{entry[:label]}"
  RbBioLab::IO::Fasta.write(File.join(OUT, "#{entry[:name]}.fa"),
                            [RbBioLab::Sequence.new(bases, id: entry[:name],
                                                           description: description)])
  provenance << { file: "#{entry[:name]}.fa", bases: bases.length,
                  source: "derived in this run from #{entry[:from]}.fa",
                  request: "position #{entry[:offset]} (0-based) #{entry[:was]}>#{entry[:now]}, " \
                           "no other base changed",
                  description: description }
  puts(format("%-30s %6d bases  derived from %s", "#{entry[:name]}.fa", bases.length,
              entry[:from]))
end

requested = ARGV.empty? ? REGIONS.map { |r| r[:name] } : ARGV
REGIONS.each do |entry|
  next unless requested.any? { |want| entry[:name].include?(want) }

  text = ncbi.efetch("nuccore", entry[:acc], rettype: "fasta", retmode: "text",
                                             seq_start: entry[:from], seq_stop: entry[:to],
                                             strand: entry[:strand])
  emit(entry, RbBioLab::IO::Fasta.parse(text).first, provenance)
end

DERIVED.each do |entry|
  next unless requested.any? { |want| entry[:name].include?(want) || entry[:from].include?(want) }

  derive(entry, provenance)
end

path = File.join(OUT, "provenance.json")
existing = File.exist?(path) ? JSON.parse(File.read(path), symbolize_names: true)[:records] : []
kept = existing.reject { |record| provenance.any? { |fresh| fresh[:file] == record[:file] } }
File.write(path, "#{JSON.pretty_generate({ fetched_with: "tools/fetch_livestock_examples.rb",
                                           records: (kept + provenance).sort_by { |r| r[:file] } })}\n")
puts("provenance.json written")
