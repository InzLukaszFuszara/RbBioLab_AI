<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 9. Sheep, scrapie — when the reference is already the allele you wanted

**Strategy this tutorial shows:** designing against a population rather than a
sequence. Three codons segregate in one exon; the reference genome is one ewe
who happens to carry the resistant residue; and the guide that reaches the
codon you want has that codon inside its own seed.

**The published genetics.** Susceptibility to classical scrapie in sheep is
associated with codons **136, 154 and 171** of *PRNP*, written as haplotypes
such as ARQ and ARR; the ARR haplotype (A136 R154 R171) is the one associated
with least susceptibility, and it is the basis of the European scrapie
eradication plans. Two surveys the application carries:

* Migliore *et al.* 2019, *J Vet Diagn Invest* 31:629–633 — ARR allele
  frequency **43.9 %** in 10,960 sheep genotyped in Sicily, and **12.3 %** for
  the resistance-associated K222 in 1,822 goats. Note that in goats the
  resistance allele is a *different codon*: the species do not share the test.
* Teferedegn *et al.* 2020, *BMC Vet Res* 16:122 — ARR at **0.02** in Menz and
  **0.05** in Afar sheep in Ethiopia, with no ARR/ARR animal found at all.

**What the application is checked against here:** that the residues at codons
136, 154 and 171 of the fetched sequences are the ones the haplotype naming
says they are, and that the genome and the transcript disagree at exactly the
codon the literature calls the important one.

## Two files that differ by one base

```sh
ruby tools/fetch_livestock_examples.rb sheep
```

fetches two real records:

| File | Source | Haplotype at 136/154/171 |
|---|---|---|
| `sheep_PRNP_reference.fa` | `NC_056066.1:46654600-46656000`, the Rambouillet reference ewe | A, R, **R** |
| `sheep_PRNP_ARQ_mrna.fa` | `NM_001009481.1:101-1100`, the RefSeq transcript | A, R, **Q** |

Across the whole 771-base open reading frame these two differ in **exactly one
position**: the first base of codon 171, G in the assembly and A in the
transcript. The application translates both and compares them, and the spec
asserts that the first 170 residues are identical.

So the reference assembly of this species is already carrying the allele a
scrapie-resistance project would set out to install, while the transcript the
whole literature numbers from carries the susceptible one. Read a design off
the reference and it looks finished before it starts.

## Step 1 — open the allele that is actually being edited

**Home ▸ Open FASTA**, `sheep_PRNP_ARQ_mrna.fa` — the ARQ sequence, because
that is the animal in the pen.

![The ovine PRNP transcript open](images/sheep/01-open-transcript.png)

## Step 2 — let the window say whose genome the reference is

**Design ▸ Farm genomes**:

![Farm genomes, with the warning on the sheep row](images/sheep/02-farm-genomes.png)

The sheep row is one Rambouillet female, and the note is the whole reason this
tutorial exists:

> The reference ewe carries R at PRNP codon 171, the residue associated with
> resistance to classical scrapie, while the RefSeq transcript the scrapie
> literature numbers from carries Q: at this locus the reference is already the
> allele a design would set out to install.
>
> Codons 136, 154 and 171 segregate together in one exon, so a guide placed at
> one of them sits beside the others.

## Step 3 — the guide, against the codons that segregate

**Design ▸ Breed variants**. The guide is the one whose nick falls beside codon
171, `TGGTTACTATACTGATCCAC`; the variants are the three codons, given as
positions in the open file, which the application finds from the start codon
rather than from a paper's numbering.

![The breed-variant window, filled in](images/sheep/03-variation-form.png)

![Where each codon falls in the guide](images/sheep/04-variation-answer.png)

> `TGGTTACTATACTGATCCAC`: 564 on the minus strand, PAM TGG; **1 of 3 variants in
> reach — a variant sits in the seed**

| Variant | Position | Verdict |
|---|---|---|
| codon 136 | 465 | outside the protospacer and its PAM |
| codon 154 | 519 | outside the protospacer and its PAM |
| codon 171 | 570 | **in the seed**, 14 of 20 from the PAM-distal end |

Codon 171 — the codon being edited — sits in the PAM-proximal half of the very
guide that is meant to reach it. The practical consequence is the one a
breeding programme runs into: **this guide works on an ARQ animal and is
expected not to work on an animal that already carries R171**, which in Sicily
is a large share of the population. A single design, used across a flock, would
be reported as a failed injection in exactly the animals that needed it least.

The window is careful about what that means:

> The seed boundary is a convention, not a threshold: a seed mismatch sometimes
> cuts and a tail mismatch sometimes does not.
>
> The reference assembly is one animal: whether the animal you are editing
> carries these variants is a genotyping result, not a lookup.

Codons 136 and 154 are reported as **outside**, which is not the same as safe:
they are out of reach of this nuclease at this site, and they still change the
protein and the haplotype.

## Step 4 — the editor that can make Q171R

CAG → CGG is A→G on the strand we are reading, so this one *is* a base-editing
change, and an adenine editor can make it. **Design ▸ Base editor**, position
571, from `A`, to `G`:

![Adenine editors for Q171R](images/sheep/05-adenine-editors.png)

> **Base editors for A>G at 571 — 3 rows — 1 bystander A in the window at
> protospacer position 4**

All three designs are **ABE8e-NG**, the NG-PAM variant: the sequence around
this codon offers no NGG at the right distance, so the editor with the relaxed
PAM is the only one whose window reaches. And again there is a bystander — the
A at 568, the second base of **codon 170**. Codon 170 is `GAT`, aspartate;
editing that A as well gives `GGT`, glycine. The second-ranked design's
bystander is at 574 instead, the second base of codon 172, `TAT` → `TGT`,
tyrosine to cysteine.

So every design on offer can change a second residue of the prion protein
itself, in a gene where single residues are the entire subject. That is the
answer the window exists to give, and it is why this project would go to
sequencing of edited cells before it went to an animal.

## What this tutorial does not claim

* **No resistance is predicted.** ARR is associated with low susceptibility to
  classical scrapie in published genotyping; it is not immunity, and atypical
  scrapie behaves differently — codon 141 is the one named there.
* **No edited sheep is reported for this change** and the design here is the
  application's.
* **No single prevalence of ARR.** The surveys are reported one by one; between
  Sicily and Ethiopia they differ more than twentyfold.
* **Nothing is said about eradication policy or trade.** The application maps no
  statute here and files nothing with anyone.

## Repeating it

```sh
ruby tools/fetch_livestock_examples.rb sheep
bundle exec cucumber features/livestock_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=stock-sheep-haplotype
```
