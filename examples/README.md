# Examples

Short, illustrative sequence extracts used by the test suite, the Cucumber
features and the quick-start commands in the README. They are extracts of public
reference sequences and are here for testing only; real work loads sequences
through the reference-data layer (v0.2), which fetches and caches them from
Ensembl, RefSeq and the other sources listed in THIRD_PARTY_LICENSES.md.

`1A8O.pdb` is the deposited HIV-1 capsid C-terminal domain, used by the test
suite to check `Model::SecondaryStructure` against the helix records its own
depositor wrote. wwPDB distributes PDB entries under CC0, as recorded in
THIRD_PARTY_LICENSES.md.

`HBB_methylation.sam` is five alignment records written by hand from the
SAMtags specification's description of the `MM` and `ML` tags, to exercise
`Validation::ModifiedBases`: a forward read, a read with one base left
uncertain, a reverse-strand read, a read with a deletion, and an unmapped read.
No basecaller output is redistributed here, and nothing in it is measured data.

`crops/` holds the loci the five crop tutorials in `docs/tutorials/` work on:
the rice *SWEET11*, *SWEET13* and *SWEET14* promoters, the three wheat *TaMLO*
homoeologs, tomato *SlMlo1*, the two cassava *nCBP* loci and the banana
badnavirus genome. `tools/fetch_crop_examples.rb` fetches them through the
application's own Ensembl and NCBI clients and writes `crops/provenance.json`
beside them: for every file, the source, the exact request and the number of
bases. The test suite reads that file back, so an extract whose provenance no
longer matches fails the suite.

`livestock/` holds the loci the five farm-animal tutorials work on: pig
*CD163* around exon 7, the 5' end of chicken *SLC9A1*, bovine *ITGB2* around
codon 128, bovine *SLC35A3* around codon 180, and the ovine *PRNP* reading
frame from both the reference assembly and the RefSeq transcript, which differ
at codon 171. `tools/fetch_livestock_examples.rb` fetches them from NCBI
through the application's own client. Two files in that directory are
**derived rather than fetched**: the BLAD and CVM disease alleles have no
deposited sequence, so the tool takes the extract it has just fetched and
changes the single base the paper reports, recording that change in
`livestock/provenance.json`. The test suite reads the provenance back and
checks that a derived allele differs from its reference in exactly one place.

`human/` holds the loci the ten somatic-therapy tutorials work on: the
*BCL11A* erythroid enhancers, *HBB* around codon 6, *TTR* exon 2, *CEP290*
intron 26, *DMD* exon 51, *F9* exon 8, *CFTR* exon 11, the *HTT* promoter
around rs2857935, the *PCSK9* promoter, and the *IL2RG* reference transcript.
`tools/fetch_human_examples.rb` fetches them from NCBI through the
application's own client. Six files there are not fetched directly: five
**disease alleles are derived** from the extract the tool has just fetched, by
the change the paper reports and nothing else — the sickle allele of *HBB*,
*CFTR* F508del, factor IX Padua, the *CEP290* intronic allele and the other
base of rs2857935 — and the *IL2RG* coding sequence is **taken out of** the
fetched transcript, checked for being whole codons and for ending on a stop.
Every derivation is in `human/provenance.json`. No patient's sequence is in
this repository, and none is needed: a disease allele is the reference with
one published change in it.

Documentation licensed CC BY-SA 4.0.
