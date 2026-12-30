<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 16. Haemophilia B — writing one codon of the Padua variant

**Strategy this tutorial shows:** homology-directed repair that installs a
variant rather than reverting one. The aim is not to put the patient's own
sequence back; it is to write a different, naturally occurring codon that makes
the protein work harder.

**The published work.** Simioni *et al.* 2009, *New England Journal of
Medicine* 361:1671, described a thrombophilic family whose factor IX carried
arginine 338 to leucine — "Padua" — with about eight times the normal clotting
activity. Every modern factor IX gene therapy carries that variant rather than
the ordinary sequence, which is how a small dose of transgene does the work of
a large one. In the numbering of the full precursor the change is p.Arg384Leu,
`NM_000133.4:c.1151G>T`.

**What the application is checked against here:** that the derived allele
differs from the reference in exactly one base at the position the variant
database gives; that the codon reads arginine before and leucine after; and
that the donor the window writes carries the changed codon.

## The locus and the allele

```sh
ruby tools/fetch_human_examples.rb F9
```

fetches `NC_000023.11:139561500-139562200` — 701 bases inside exon 8, the last
and largest coding exon of *F9*, which matters for a second reason: a premature
stop in the last exon escapes nonsense-mediated decay, so a mistake here makes
a protein rather than silence.

## Step 1 — open the exon and find a guide near the codon

**Home ▸ Open FASTA**, then **Design ▸ Guides ▸ Find guides**, `top` = 40.

![The exon open](images/hemb-padua/01-open-exon.png)

![Candidates, with their cut sites](images/hemb-padua/02-guides.png)

The codon is at position 335 to 337 of this extract. What a homology-directed
repair needs is a cut close to the change: the further the cut, the lower the
chance the repair tract reaches the edit at all.

## Step 2 — the donor

**Construct ▸ Donors ▸ Donor**, with that spacer, position 336 and `to` = T.

![The donor form](images/hemb-padua/03-donor-form.png)

![What the window writes](images/hemb-padua/04-donor-answer.png)

> Single-stranded oligo (ssODN), plus strand — 139 bp (arms 91/36)

The arms are deliberately unequal, which is the finding of Richardson *et al.*
2016, *Nature Biotechnology* 34:339, that the window cites: an asymmetric
donor on the strand the guide leaves free is taken up several times as often as
a symmetric one. The sequence the window prints reads `…CATGTCTTCTATCTACAAAG…`
where the reference reads `…CATGTCTTCGATCTACAAAG…`: one base, the codon now
leucine.

The window also proposes two blocking changes in the motif, so that the donor
is not re-cut once it has been used, and says of each whether it falls in
coding sequence. Here it reports them as outside the coding sequence — which is
true only because no coding range was declared. Declare one with the `cds`
field and the window will tell you what each blocking change does to the
protein. **In a project that installs a variant, that field is not optional.**

## What this project does not settle

* **No repair rate.** Whether a cell uses the donor at all depends on the cell
  cycle, the cell type and the delivery, and the window gives no number for it.
* **No clotting activity.** The eightfold figure is the family's measurement,
  not a prediction about this design.
* **Nothing about the alternative.** Most factor IX gene therapy adds the Padua
  complementary DNA on a vector rather than editing the gene; this project is
  the editing route, and the two are not compared here.
