<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 17. Cystic fibrosis — putting three lost bases back without a break

**Strategy this tutorial shows:** prime editing, where the edit is written from
a template carried by the guide itself and no double-strand break is made. The
change needed is an insertion of three bases, which no base editor can make.

**The published work.** Geurts *et al.* 2021, *Life Science Alliance*
4:e202000940 (PMC8356249), repaired *CFTR* F508del by prime editing in
intestinal organoids from patients and showed the channel working again in a
forskolin swelling assay. They report comparing eight pegRNA and PE3-guide
pairs with primer binding sites of **14 or 15 nucleotides**, and that a second
nick in the opposite strand raises the yield.

**What the application is checked against here:** that the derived allele is
three bases shorter and still reads isoleucine 507; that the window's pegRNA
designs land on the published primer binding site length; and that it offers a
second nick that only cuts after the edit is written.

## The locus and the allele

```sh
ruby tools/fetch_human_examples.rb CFTR
```

fetches `NC_000007.14:117559300-117559800` — exon 11 (exon 10 in the legacy
numbering) with its flanks — and derives the F508del allele by removing the
three bases of `c.1521_1523del`. The reference reads `ATC ATC TTT GGT`:
isoleucine 506, isoleucine 507, phenylalanine 508, glycine 509. The allele
reads `ATC ATT GGT`: isoleucine 507 is still coded, by a different codon, and
phenylalanine 508 is gone. That is why the disease allele is called a deletion
of one residue and not of three bases of one codon.

## Step 1 — open the allele

**Home ▸ Open FASTA**, `human_CFTR_F508del.fa`.

![The allele open](images/cf-pegrna/01-open-allele.png)

## Step 2 — ask for a pegRNA

**Design ▸ Editing ▸ Prime editing**, position 292, `to` = CTT, `top` = 3.

![The prime-editing button](images/cf-pegrna/02-prime-editing-button.png)

![The insertion as the window takes it](images/cf-pegrna/03-insert-form.png)

![Three designs](images/cf-pegrna/04-pegrnas.png)

> pegRNAs at 292 — 3 row(s) — the PBS is 15 nt and GC-poor; try 15–17 nt as
> well

The best design nicks three bases from the edit, with a **15 nt primer binding
site** and a 16 nt reverse-transcriptase template — the published length, from
a different starting point. The warning beside it is the one the window always
gives for a GC-poor primer binding site: a short, AT-rich site may not prime,
and the published work's answer to the same problem was to try several lengths,
which is what the window is suggesting.

Among the second nicks the window offers for the best design is one marked
`pe3b`, with the note *covers the edit, so it nicks only after the edit is
written*. That is the version of PE3 that does not nick both strands at once,
and it is the one the organoid work used to avoid indels at the target.

## Step 3 — reading the third design as a warning

The third design nicks 87 bases from the edit and needs a 100-nucleotide
template. The window says so plainly: published efficiencies fall away past
about 30 nucleotides, and a template that long needs the stabilising motif at
the pegRNA's 3′ end. It is listed because it exists, not because it is
advisable; a design list that hid it would hide that the position of the only
available motif can make prime editing impractical.

## What this project does not settle

* **No editing efficiency.** The organoid work's numbers are measurements in
  patient-derived cells, and the swelling assay is what settled that the
  channel worked.
* **Delivery is a different project.** Prime editors are large, and getting one
  into airway epithelium is the unsolved part of this disease, not the design.
* **One allele at a time.** Most patients carry F508del on both alleles; the
  application designs the edit, and whether both alleles are edited in one cell
  is measured, not calculated.
