# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

# Fetches the human sequences the ten somatic-therapy tutorials work on, through
# the application's own reference-data layer, and writes them under
# examples/human/ with a provenance record beside them.
#
#   ruby tools/fetch_human_examples.rb
#   ruby tools/fetch_human_examples.rb HBB CFTR
#
# Every base comes from NCBI Nucleotide in this run, and provenance.json records
# the request that produced it. The loci are those of the published studies the
# tutorials are checked against; the regions are small extracts around the
# edited position. Reference coordinates are GRCh38.p14.
#
# Nothing here is a patient's sequence: every record is the public reference
# assembly, and each disease allele is derived from it by the substitution its
# paper reports, so no person's genotype is redistributed with the project.

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

require "fileutils"
require "json"
require "rbbiolab"
require "rbbiolab/data/client"
require "rbbiolab/io/fasta"

OUT = File.expand_path("../examples/human", __dir__)
FileUtils.mkdir_p(OUT)

ncbi = RbBioLab::Data::NCBI.new
provenance = []

GRCH38 = "GRCh38.p14 (GCF_000001405.40)"

# One region to fetch: where it is, what it holds, and what to call the file.
REGIONS = [
  { name: "human_BCL11A_enhancer", acc: "NC_000002.12", from: 60_494_100, to: 60_500_500,
    strand: 1, assembly: GRCH38,
    label: "BCL11A intron 2 on chromosome 2, holding the +58 and +55 erythroid DNase I " \
           "hypersensitive sites whose half E-box/GATA motifs are the target of the enhancer " \
           "editing tested for sickle cell disease" },
  { name: "human_HBB_codon6", acc: "NC_000011.10", from: 5_226_500, to: 5_227_500, strand: 2,
    assembly: GRCH38,
    label: "HBB on chromosome 11 read in the direction the gene is transcribed, from the " \
           "promoter through exon 1, holding codon 6 where the sickle allele sits (rs334)" },
  { name: "human_TTR_exon2", acc: "NC_000018.10", from: 31_592_700, to: 31_593_250, strand: 1,
    assembly: GRCH38,
    label: "TTR exon 2 on chromosome 18 with its flanking intron, the coding exon a " \
           "liver-directed knockout of transthyretin is aimed at" },
  { name: "human_CEP290_intron26", acc: "NC_000012.12", from: 88_100_500, to: 88_102_000,
    strand: 2, assembly: GRCH38,
    label: "CEP290 intron 26 on chromosome 12 read in the direction the gene is transcribed, " \
           "around the position where c.2991+1655A>G creates the cryptic splice donor of " \
           "Leber congenital amaurosis 10" },
  { name: "human_DMD_exon51", acc: "NC_000023.11", from: 31_773_800, to: 31_774_350, strand: 2,
    assembly: GRCH38,
    label: "DMD exon 51 on the X chromosome read in the direction the gene is transcribed, " \
           "with its splice acceptor and donor, the exon skipped to restore the reading frame " \
           "of the commonest Duchenne deletions" },
  { name: "human_F9_exon8", acc: "NC_000023.11", from: 139_561_500, to: 139_562_200, strand: 1,
    assembly: GRCH38,
    label: "F9 exon 8 on the X chromosome, the last and largest coding exon, around the codon " \
           "where the Padua variant raises factor IX activity" },
  { name: "human_CFTR_exon11", acc: "NC_000007.14", from: 117_559_300, to: 117_559_800,
    strand: 1, assembly: GRCH38,
    label: "CFTR exon 11 on chromosome 7 (exon 10 in the legacy numbering) with its flanks, " \
           "holding the codons for isoleucine 507 and phenylalanine 508" },
  { name: "human_HTT_promoter", acc: "NC_000004.12", from: 3_073_400, to: 3_074_500, strand: 1,
    assembly: GRCH38,
    label: "HTT on chromosome 4 around rs2857935, the variant whose alleles decide whether an " \
           "SpCas9 protospacer adjacent motif is present, used to edit one huntingtin allele " \
           "and not the other" },
  { name: "human_PCSK9_promoter", acc: "NC_000001.11", from: 55_038_800, to: 55_040_300,
    strand: 1, assembly: GRCH38,
    label: "PCSK9 on chromosome 1 from upstream of the transcription start site into the " \
           "first intron, the CpG island a transcriptional repressor is aimed at" },
  { name: "human_IL2RG_mrna", acc: "NM_000206.3", from: 1, to: 1_500, strand: 1,
    assembly: "RefSeq transcript (no assembly)",
    label: "IL2RG reference transcript, the common gamma chain coding sequence a corrective " \
           "vector has to carry for X-linked severe combined immunodeficiency" }
].freeze

# Writes one record and notes where it came from.
def emit(entry, record, provenance)
  path = File.join(OUT, "#{entry[:name]}.fa")
  description = "Homo sapiens #{entry[:assembly]} #{entry[:acc]} #{entry[:from]}-#{entry[:to]}: " \
                "#{entry[:label]}"
  RbBioLab::IO::Fasta.write(path, [RbBioLab::Sequence.new(record.to_s, id: entry[:name],
                                                                       description: description)])
  provenance << { file: "#{entry[:name]}.fa", bases: record.to_s.length,
                  source: "NCBI Nucleotide (eutils.ncbi.nlm.nih.gov), US Government public domain",
                  request: "efetch nuccore #{entry[:acc]} #{entry[:from]}-#{entry[:to]} " \
                           "strand #{entry[:strand]}",
                  description: description }
  puts(format("%-28s %6d bases  %s", "#{entry[:name]}.fa", record.to_s.length, entry[:acc]))
end

# The disease alleles have no deposited sequence of their own, so each is derived
# here from the reference extract that was just fetched, by the change its paper
# reports and nothing else. The derivation is recorded in provenance.json, and
# the run stops if the base it expects is not where it should be.
DERIVED = [
  { name: "human_HBB_sickle", from: "human_HBB_codon6", find: "ACTCCTGAGGAGAAGTCTGCC",
    was: "GAG", now: "GTG", at: 6,
    label: "the sickle allele: the fetched HBB extract with the second base of codon 6 changed " \
           "(rs334, c.20A>T), so that GAG (glutamate) reads GTG (valine)" },
  { name: "human_CFTR_F508del", from: "human_CFTR_exon11", find: "ATCATCTTTGGTGTTTCCTATG",
    was: "CTT", now: "", at: 5,
    label: "the F508del allele: the fetched CFTR extract with the three bases c.1521_1523del " \
           "removed, so that isoleucine 507 is still coded and phenylalanine 508 is gone" },
  { name: "human_CEP290_IVS26", from: "human_CEP290_intron26", find: "TGTGAATATCTCATACCTATCC",
    was: "A", now: "G", at: 5,
    label: "the IVS26 allele: the fetched CEP290 extract with c.2991+1655A>G, the deep-intronic " \
           "change that creates a splice donor and puts a cryptic exon into the transcript" },
  { name: "human_HTT_rs2857935_A", from: "human_HTT_promoter", find: "GCGTCGGCGGGGGATCCTTTCC",
    was: "G", now: "A", at: 12,
    label: "the other allele of rs2857935: the fetched HTT extract with the A of that variant " \
           "in place of the G, the pair of alleles that decides whether one SpCas9 " \
           "protospacer adjacent motif is there" },
  { name: "human_F9_Padua", from: "human_F9_exon8", find: "TTCGATCTACAAAG", was: "G", now: "T",
    at: 3,
    label: "the Padua allele: the fetched F9 extract with c.1151G>T, so that the codon for " \
           "arginine 384 (338 in the numbering of the mature protein) reads leucine" }
].freeze

# One record that is a piece of another: the coding sequence of a transcript,
# taken from the transcript that was just fetched. The piece is located by the
# bases it starts with and checked for being whole codons and for ending on a
# stop, so a change to the record it comes from stops the run rather than
# writing a frame-shifted file.
EXTRACTS = [
  { name: "human_IL2RG_cds", from: "human_IL2RG_mrna", find: "ATGTTGAAGCCATCATTACCATTC",
    length: 1110,
    label: "the common gamma chain coding sequence, 1110 bases from the first base of the " \
           "open reading frame through the stop codon, which is what a corrective vector " \
           "has to carry" }
].freeze

# Writes one file and records where its bases came from.
def save(entry, bases, how, request, provenance)
  description = "#{how.capitalize} from #{entry[:from]}.fa: #{entry[:label]}"
  RbBioLab::IO::Fasta.write(File.join(OUT, "#{entry[:name]}.fa"),
                            [RbBioLab::Sequence.new(bases, id: entry[:name],
                                                           description: description)])
  provenance << { file: "#{entry[:name]}.fa", bases: bases.length,
                  source: "#{how} in this run from #{entry[:from]}.fa",
                  request: request, description: description }
  puts(format("%-28s %6d bases  %s from %s", "#{entry[:name]}.fa", bases.length, how,
              entry[:from]))
end

# The bases of a file this run has already written.
def written(entry)
  RbBioLab::IO::Fasta.read(File.join(OUT, "#{entry[:from]}.fa")).first.to_s.dup
end

# Writes one extract, after checking that it reads as a coding sequence.
def extract(entry, provenance)
  bases = written(entry)
  at = bases.index(entry[:find])
  at or abort("#{entry[:from]} does not start the reading frame with #{entry[:find]}")
  piece = bases[at, entry[:length]]
  (piece.length % 3).zero? or abort("#{entry[:name]} is #{piece.length} bases, not whole codons")
  %w[TAA TAG TGA].include?(piece[-3, 3]) or
    abort("#{entry[:name]} ends in #{piece[-3, 3]}, which is not a stop codon")
  save(entry, piece, "taken",
       "#{entry[:length]} bases from offset #{at} (0-based), no base changed", provenance)
end

# The offset the derivation changes, checked for being the only one.
def anchored(entry, bases)
  anchor = bases.index(entry[:find])
  anchor or abort("#{entry[:from]} does not hold #{entry[:find]}: the extract moved, so the " \
                  "derivation would be wrong")
  bases.index(entry[:find], anchor + 1).nil? or
    abort("#{entry[:from]} holds #{entry[:find]} more than once, so the position is ambiguous")
  anchor + entry[:at]
end

# Writes one derived allele, after checking the bases it is derived from.
def derive(entry, provenance)
  bases = written(entry)
  offset = anchored(entry, bases)
  found = bases[offset, entry[:was].length]
  found == entry[:was] or abort("#{entry[:from]} has #{found} at #{offset}, not #{entry[:was]}")
  bases[offset, entry[:was].length] = entry[:now]
  reads = entry[:now].empty? ? "nothing" : entry[:now]
  save(entry, bases, "derived",
       "#{entry[:was]} at #{offset} (0-based) reads #{reads}, no other base changed", provenance)
end

requested = ARGV.empty? ? REGIONS.map { |r| r[:name] } : ARGV
REGIONS.each do |entry|
  next unless requested.any? { |want| entry[:name].include?(want) }

  text = ncbi.efetch("nuccore", entry[:acc], rettype: "fasta", retmode: "text",
                                             seq_start: entry[:from], seq_stop: entry[:to],
                                             strand: entry[:strand])
  emit(entry, RbBioLab::IO::Fasta.parse(text).first, provenance)
  sleep(2)
end

EXTRACTS.each do |entry|
  next unless requested.any? { |want| entry[:name].include?(want) || entry[:from].include?(want) }

  extract(entry, provenance)
end

DERIVED.each do |entry|
  next unless requested.any? { |want| entry[:name].include?(want) || entry[:from].include?(want) }

  derive(entry, provenance)
end

path = File.join(OUT, "provenance.json")
existing = File.exist?(path) ? JSON.parse(File.read(path), symbolize_names: true)[:records] : []
kept = existing.reject { |record| provenance.any? { |fresh| fresh[:file] == record[:file] } }
File.write(path, "#{JSON.pretty_generate({ fetched_with: "tools/fetch_human_examples.rb",
                                           records: (kept + provenance).sort_by { |r| r[:file] } })}\n")
puts("provenance.json written")
