<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 4. Cassava, brown streak disease — the same cut, several outcomes

**Strategy this tutorial shows:** consequence prediction. One cut does not make
one allele, and the alleles are not the same knockout.

**The published work.** Gomez *et al.* 2019, *Plant Biotechnology Journal*
17:421–434, "Simultaneous CRISPR/Cas9-mediated editing of cassava eIF4E
isoforms nCBP-1 and nCBP-2 reduces cassava brown streak disease symptom
severity and incidence"
([PMC6335076](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6335076/)). One
construct, two guides, two genes, in cultivar 60444. The indels they recovered
were insertions of 1–16 bp and deletions of up to 127 bp; most frameshifted or
disrupted a splice site, but **one clone kept 35 nt of intron 1 and encoded a
protein with a 12-amino-acid insertion** — an allele that still makes a
protein. Double mutants had delayed symptoms and 43–45 % less viral RNA in
storage roots.

**What the application is checked against here:** that it ranks candidates on
the real locus, that it lists the alleles a cut would leave with the
consequence of each, and that it answers the decay question by the rule rather
than calling every indel a knockout.

## The loci, and how they were identified

The authors deposited their own sequences: `KY673625`/`KY673626` for
*nCBP-1* and `KY673623`/`KY673624` for *nCBP-2*, from cultivar TMS60444. Those
mRNAs align to `LOC110622140` on chromosome 9 (100 % of the mRNA) and
`LOC110620921` on chromosome 8 (97 %) in the cassava RefSeq assembly, which is
how the genomic loci here were chosen — by alignment, not by gene name.

```sh
ruby tools/fetch_crop_examples.rb cassava
```

writes `examples/crops/cassava_nCBP1.fa` (3401 bases, chromosome 9) and
`cassava_nCBP2.fa` (3701 bases, chromosome 8). Both are genomic, so intron 1 is
in the file — which the intron-retention allele needs.

## Step 1 — open nCBP-1

![The nCBP-1 locus open](images/cassava/01-open-locus.png)

## Step 2 — rank candidates on the real locus

**Design ▸ Find guides**, keeping the best five.

![Five candidates on the cassava locus](images/cassava/02-candidates.png)

The answer names the model that ranked them — `model rbbiolab-heuristic-0.1` —
so a built-in heuristic is never mistaken for a licensed predictor.

## Step 3 — what alleles would a cut leave?

**Epigenome ▸ Alleles by consequence** (the consequence windows share a tab
with the epigenome ones), with the locus and a cut site:

![Ten alleles, ranked two ways](images/cassava/03-alleles.png)

Ten alleles, and the window ranks them **twice**:

```
RANKING      ALLELE                CLASS      RESIDUES  DECAY     INTERFERES
frequency    -12 (MH 4 nt: GGAG)   in_frame   0         unknown   —
…
consequence  -5  (MH 2 nt: AG)     truncated  0         unknown   —
```

with the sentence that explains why:

> Two rankings are shown and they disagree. The frequency ranking says which
> allele you will get most of; the consequence ranking says which allele you
> want. A design is chosen on both: a rare clean null in a pool of truncating
> alleles is not a knockout, and the alleles are not a population average —
> each cell carries one or two of them.
>
> The most frequent allele (-12, MH 4 nt: GGAG) is not the one that leaves the
> cleanest result (-5, MH 2 nt: AG): an in-frame change — a protein missing or
> gaining residues, often partly functional.

This is the cassava result stated in advance: the most likely allele was an
in-frame change, and the authors found one that made a protein.

## Step 4 — ask the decay question about one allele

**Transcript and decay**, given the edited coding sequence as a file and the
exon–exon junction:

![What the transcript does](images/cassava/04-transcript.png)

```
The transcript escapes decay: a product of 36 residues is made
```

and under it:

> Nonsense-mediated decay here is the 50–55 nucleotide rule applied to the
> junctions you gave, not a measurement. The rule has exceptions this module
> names where it can see them, and others it cannot. Measure the transcript, by
> RT-qPCR with and without a translation inhibitor, before treating a predicted
> knockout as one.

An allele that escapes decay and makes a short protein is not a null. That is
the difference between the clones in the paper, and it is the difference the
window is for.

## The same run from the command line

```sh
rbbiolab guides --fasta examples/crops/cassava_nCBP1.fa --top 5
rbbiolab alleles --fasta examples/crops/cassava_nCBP1.fa --cut-site 300 --top 5
```

## What this tutorial does not show

No resistance, no viral load, no yield. The 43–45 % reduction in viral RNA is
the authors' measurement in their trial, and a cassava plant is propagated
clonally — so an edited plant is multiplied as it is, mosaic and all, which is
why the crop-genome window says the mosaicism assay is not optional.

The tests behind this tutorial: the cassava scenario of
`features/crop_projects.feature` and the visual scenario
`crop-cassava-consequence`.
