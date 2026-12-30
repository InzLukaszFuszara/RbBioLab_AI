<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 15. Duchenne muscular dystrophy — putting the reading frame back

**Strategy this tutorial shows:** arithmetic as a design decision. Nothing is
sequenced, nothing is scored, and the answer that decides the whole project is
whether a sum is divisible by three.

**The published work.** The reading-frame rule is Monaco *et al.* 1988,
*Genomics* 2:90: deletions in *DMD* that keep the frame give the milder
Becker's dystrophy, and deletions that break it give Duchenne's. Exon 51 is the
exon most often taken out on purpose, because skipping it returns the frame to
the commonest deletions — the principle behind the antisense oligonucleotides
licensed for exon 51 skipping and behind the editing work of Amoasii *et al.*
2018, *Science* 362:86, which edited the splice acceptor of the equivalent exon
in a dog model and saw dystrophin come back.

**What the application is checked against here:** that the window reports a
deletion of exons 48 to 50 as out of frame, that taking exon 51 out as well
reads through, that it names the junction this makes, and that a deletion
which already reads through is broken by the same treatment.

## The data this project needs

Exon lengths, from the annotation of the transcript being worked on. For
*DMD*'s canonical transcript, exons 45 to 53 are 176, 148, 150, 186, 102, 109,
**233**, 118 and 212 bases. The 233 of exon 51 is the number the whole field
turns on: 233 leaves a remainder of two, and the deletions that need it leave a
remainder of one, so the two together come back to zero.

```sh
ruby tools/fetch_human_examples.rb DMD
```

also fetches the exon itself, `NC_000023.11:31773800-31774350`, so that its
splice acceptor and donor can be looked at with the splice-site window; the
frame arithmetic needs only the lengths.

## Step 1 — the patient's deletion

**Home ▸ Open FASTA**, then **Design ▸ Splicing ▸ Reading frame**, with the
lengths, the number of the first exon, and the exons the deletion removed.

![The exon open](images/dmd-frame/01-open-exon.png)

![The deletion as the window takes it](images/dmd-frame/02-deletion-form.png)

![One base out of frame](images/dmd-frame/03-frame-shifted.png)

> 397 b left out of 1434 b in 9 exons: the exons left out shift the frame by 1
> base
>
> exon 47 joins exon 51, 3 exon(s) between them gone

Exon 47 now runs into exon 51 one base out of register. Everything downstream
is read in the wrong frame, a stop arrives quickly, and what the transcript
does next is the subject of the consequence windows of v2.7.0.

## Step 2 — take exon 51 out as well

The same form with `skip exons` = 51.

![Exon 51 skipped as well](images/dmd-frame/04-skip-form.png)

![The frame reads through](images/dmd-frame/05-frame-restored.png)

> 630 b left out of 1434 b in 9 exons: the exons left out are a whole number of
> codons, so the frame reads through
>
> exon 47 joins exon 52, 4 exon(s) between them gone

That is the entire logic of exon 51 skipping, in two presses. The same answer
comes back for deletions of 49–50, of 50 alone and of 52 alone, which is why
this one exon covers the largest group of patients.

## Step 3 — the case the treatment would harm

Run it again with exons 45 to 47 missing. The window answers that this
deletion already reads through — and that skipping exon 51 on top of it
**shifts the frame by two**. A treatment that restores one patient's frame
breaks another's, and the arithmetic is the only thing that tells them apart.

## What this project does not settle

* **The frame reading through is not a working protein.** The window says so on
  every answer. An internally shortened dystrophin can work; that is known from
  patients who carry such deletions and have milder disease, not from the sum.
* **Whether the exon is skipped at all.** Measured on RNA from the treated
  cells. No window here gives a share of transcripts.
* **Which exon's splice site to edit, and where.** Once a site is chosen, the
  splice-site window of this version will show what the consensus there reads,
  and the comparison window will show what an edit does to it.
