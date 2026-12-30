<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 18. Huntington disease — editing one allele and not the other

**Strategy this tutorial shows:** using a harmless variant as a switch. The
disease allele and the healthy allele differ, at the gene itself, only in the
length of a repeat — which no guide can read. What they also differ in, in
most patients, is a common single-base variant nearby, and that base decides
whether a protospacer adjacent motif exists at all.

**The published work.** Monteys *et al.* 2017, *Molecular Therapy* 25:12
(PMC5363210), screened variants in and around *HTT* for ones whose alleles
create or destroy an SpCas9 motif, and used a pair of guides to excise the
promoter and first exon of the mutant allele only, in fibroblasts from
patients. Their SNP1 is **rs2857935**, heterozygous in about 22 per cent of
people, and in 9 of the 11 heterozygous lines they tested the motif-bearing
base sat on the mutant allele. Where the variant disrupted the motif, that
allele was not cut.

**What the application is checked against here:** that the two alleles of this
one variant differ by exactly one guide in the whole locus, and that the guide
which disappears is the one whose motif the variant carries.

## The locus and the two alleles

```sh
ruby tools/fetch_human_examples.rb HTT
```

fetches `NC_000004.12:3073400-3074500` — 1,101 bases around rs2857935, which
sits at 3,073,964 — and derives the other allele by that one base. Reference
and allele are both ordinary human sequence; neither is a patient's.

## Step 1 — the guides on the allele that is open

**Home ▸ Open FASTA**, `human_HTT_promoter.fa`, then **Design ▸ Guides ▸ Find
guides** with `top` high enough to list them all.

![The first allele open](images/hd-allele/01-open-allele.png)

![329 candidates](images/hd-allele/02-guides-first.png)

> Candidates — 329 row(s)

## Step 2 — the same question on the other allele

**Home ▸ Open FASTA**, `human_HTT_rs2857935_A.fa`, and the same window again.

![The other allele open](images/hd-allele/03-open-other.png)

![328 candidates](images/hd-allele/04-guides-other.png)

> Candidates — 328 row(s)

**One guide fewer.** Comparing the two lists by where each guide cuts rather
than by its sequence — several spacers change text because they span the
variant, which is a different thing — exactly one site, cutting at 542 on the
plus strand, exists on the first allele and not on the second. Its motif is
the variant.

That is the whole mechanism of allele-selective editing with this enzyme, and
it is visible in two presses of the same button on two files. A guide is
allele-selective when the allele's own base is what makes the motif; a guide
that merely overlaps a variant is not selective at all, it is just less likely
to bind, which is the distinction the breed-variant window of v3.5.0 draws for
farm animals and which the two files draw here.

## Step 3 — what has to be true before this is usable

The guide is selective for *a base*, not for *the disease*. Which allele
carries the motif-bearing base is a property of the patient, established by
phasing the variant against the repeat — in the published work, by cloning and
sequencing amplicons that span both. Until that is done, an allele-selective
guide is as likely to cut the healthy allele as the mutant one. The
application's phasing window (v2.9.0) is where that question goes, and its
first answer is that short reads cannot phase a variant against a repeat of
this length.

## What this project does not settle

* **Which allele is which.** Nothing in a reference sequence can say.
* **Whether lowering one allele helps.** That is the subject of the clinical
  programmes, and some of them have been stopped.
* **No cutting efficiency, and no claim that the healthy allele is untouched.**
  A motif that is absent is not a guarantee; mismatch tolerance in the motif is
  real and is measured.
