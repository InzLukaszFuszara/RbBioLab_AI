<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 20. X-linked severe combined immunodeficiency — the cassette a vector has to carry

**Strategy this tutorial shows:** adding a working copy of a gene instead of
editing the broken one. No nuclease appears anywhere in this project. The
questions are what the vector has to carry, whether it fits, and what the
sequence itself will do once it is in a vector.

**The published work.** Mamcarz *et al.* 2019, *New England Journal of
Medicine* 380:1525, treated infants with X-linked severe combined
immunodeficiency using a self-inactivating lentiviral vector carrying *IL2RG*
under its own promoter, with insulators, after low-exposure busulfan. T, B and
natural killer cells came back. The earlier trials of the same disease, with
vectors whose strong enhancers acted at a distance, caused leukaemia in several
children — which is why vector design, not the gene, is the subject of this
project.

**What the application is checked against here:** that the fetched transcript's
reading frame is the 1,110 bases and 369 residues of the common gamma chain;
that a cassette of that size fits one capsid; and that the coding review
reports what it found without calling any of it a splice site.

## The sequence

```sh
ruby tools/fetch_human_examples.rb IL2RG
```

fetches the reference transcript `NM_000206.3` and takes its reading frame out
as a record of its own — 1,110 bases from the first base of the open reading
frame through the stop codon, checked for being whole codons and for ending on
a stop before it is written. The derivation is in `provenance.json`.

## Step 1 — open the coding sequence and check the budget

**Home ▸ Open FASTA**, then **Delivery ▸ Viral ▸ AAV**, cargo 1110, tissue
`liver`.

![The coding sequence open](images/scidx1-cassette/01-open-cds.png)

![The cargo form](images/scidx1-cassette/02-aav-form.png)

![It fits](images/scidx1-cassette/03-aav-answer.png)

> AAVrh10 by systemic — cargo 1110 bp, limit 4410, single_vector

The limit the window uses is 4,410 bases, not the 4.7 kb of the genome: the
inverted terminal repeats, a promoter and a polyadenylation signal come out of
the budget first. At 1,110 bases this gene is small, which is why it was one of
the first ever attempted and why it fits whichever vector is chosen. The
clinical work used a lentivirus rather than an AAV, because the cells to
correct are blood stem cells and the correction has to be inherited by their
progeny — a capsid that does not integrate would be diluted away.

## Step 2 — what a vector does to the sequence it carries

**Epigenome ▸ Editor engineering ▸ Coding sequence**, with the same file.

![Choosing the file](images/scidx1-cassette/04-coding-file.png)

![The review](images/scidx1-cassette/05-coding-review.png)

> 1110 bases, 193 codon(s) changed, 6 splice-motif match(es)

Three findings worth reading one at a time.

**193 codons changed, protein unchanged.** The window's codon optimiser treats
the protein as the invariant and reports how many codons it would rewrite — a
fifth of them here. Whether to use a rewritten sequence in a therapeutic vector
is a real decision and not an obvious one: optimisation raises expression and
removes the native sequence's own regulatory elements, and the clinical vector
in this disease deliberately used the gene's own promoter.

**Six splice-motif matches, and the sentence that follows them.** Branch-point
consensus at six positions inside the coding sequence. The window says, in as
many words, that *a motif match is a place to look, not a splice site*, and
that what settles it is sequencing the messenger RNA from cells that express
the construct. Six matches in 1.1 kb is roughly what chance gives.

**65 per cent GC, and eleven windows outside the range vendors ask for.** A
synthesis problem rather than a biology one, and the window separates the two.

## What this project does not settle

* **No probability of silencing.** The position window will list everything
  known to matter about a cassette's site and promoter, and refuses to turn it
  into a number — expression per cell over the time the therapy has to work is
  the measurement, and a pool holding its mean while half the cells go silent
  looks stable.
* **Nothing about insertional oncogenesis for this design.** The application
  names the hazard and the vector features that bear on it, and the history of
  this disease is why; it gives no risk estimate.
* **No conditioning, no dose, no schedule.** Busulfan exposure is the part of
  this therapy that most affects the child, and it is a human dose, which the
  application refuses at every window.
