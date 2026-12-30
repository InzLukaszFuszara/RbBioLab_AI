<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 11. Sickle cell disease — disrupting a transcription factor's seat

**Strategy this tutorial shows:** editing something that is not a gene. The
target is an enhancer, the aim is to stop one protein being made in one
lineage, and the guide is chosen for *where it cuts* rather than for what the
scoring model thinks of its sequence.

**The published work.** The erythroid enhancer of *BCL11A* was mapped by
saturating mutagenesis in Canver *et al.* 2015, *Nature* 527:192, which found
that the functional core of the +58 DNase I hypersensitive site is a half
E-box/GATA composite motif, the seat of the GATA1 and TAL1 activation complex.
Disrupting it lowers BCL11A in red cells only, fetal haemoglobin comes back,
and the sickle polymer has less to work with. That is the mechanism of the
therapy licensed as exagamglogene autotemcel. The guide used throughout this
line of work, sgRNA-1617, is quoted in the methods of Cancellieri *et al.*
2023, *Nature Genetics* (PMC10272994) as `CTAACAGTTGCTTTTATCAC`; the +58 and
+55 amplicon primers used to read the edits are quoted in the methods of the
dual-enhancer work in PMC11805672.

**What the application is checked against here:** that both published
amplicons are in the fetched locus where the primers say; that each amplicon
contains a half E-box/GATA motif; that the published guide is a real site of
this sequence with an NGG motif, cutting inside the +58 motif; and that the
distance between the +58 and +55 cuts is the ~3 kb the dual-enhancer work
reports as its programmed deletion.

## The locus

```sh
ruby tools/fetch_human_examples.rb BCL11A
```

fetches `NC_000002.12:60494100-60500500` into
`examples/human/human_BCL11A_enhancer.fa` — 6,401 bases of intron 2 holding
both enhancers. Nothing here is coding sequence, which is the point: a
consequence window would have nothing to say about this project.

## Step 1 — open the enhancer

**Home ▸ Open FASTA**, `human_BCL11A_enhancer.fa`.

![The enhancer open in the window](images/scd-enhancer/01-open-locus.png)

## Step 2 — ask the window for guides, and read the answer carefully

**Design ▸ Guides ▸ Find guides**, `top` = 10.

![The Design tab](images/scd-enhancer/02-design-tab.png)

![The ten best-scoring candidates](images/scd-enhancer/03-guides-ranked.png)

The published guide is **not** among them. Ranked by the application's
on-target heuristic it comes 958th of the 991 candidates in this locus. That
is not a disagreement with the paper and not a fault in either: the guide was
chosen because its cut falls on the GATA1 seat, and no sequence score knows
where that seat is. A score ranks guides against each other on sequence
features; it does not rank them against the biology of the locus. This is the
single most useful thing this project shows about the application.

## Step 3 — put the published guide in and ask what it hits

**Design ▸ Specificity ▸ Off-targets**, spacer `CTAACAGTTGCTTTTATCAC`, three
mismatches.

![The published guide scanned against the locus](images/scd-enhancer/04-offtarget-scan.png)

The window answers `Off-targets of CTAACAGTTGCTTTTATCAC — 1 site(s) within
the budget`: the one site is the on-target itself, because the only sequence
searched is the 6.4 kb that is open. A reference scan is a scan of whatever
was handed to the window, and a genome-wide scan is a different question with
a different answer — the paper this guide comes from exists because off-target
sites differ between people's genomes.

## Step 4 — the pair of cuts

**Design ▸ Crops ▸ Paired deletion** takes two spacers; the window is named for
the crop work it was written for and the geometry it reports is the same
geometry for any organism. Left `CTAACAGTTGCTTTTATCAC` (+58), right
`GCCCTGCTGGTTATCACTGT` (+55).

![What the two cuts would leave](images/scd-enhancer/05-paired-deletion.png)

> 2987 bp removed between cuts at 1167 and 4154, a frameshift if it is in
> coding sequence

Three things in that one line are worth separating. The **2,987 bp** is the
programmed deletion of the dual-enhancer work, which reports deletions and
inversions of this fragment as a third of the alleles each. The window names
the inversion beside the deletion, in that order, because an inversion leaves
the same two motifs disrupted and the same amplicon length. The **frameshift
clause is conditional and does not apply here**: this is an intron, and the
window has no way to know that unless a coding range is declared — read it as
the warning it is, not as a finding about this project.

## What this project does not settle

* **Nothing here is a red cell.** Fetal haemoglobin induction is measured by
  HPLC on erythroid cells from the edited stem cells; the application reports
  what the guides cut, and stops.
* **No efficiency.** Not for the single cut, not for the pair, and not for the
  deletion-to-inversion ratio, all of which are measurements in the papers.
* **One genome.** The off-target scan searched one reference sequence. The
  variation between people's genomes at off-target sites is the subject of the
  paper the guide sequence was read from.
