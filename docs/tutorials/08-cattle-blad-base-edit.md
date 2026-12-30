<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 8. Cattle, BLAD — one base, and the base beside it

**Strategy this tutorial shows:** base editing, where the design is decided by
the bystanders. The intended change is a single base; the question the window
has to answer is what else sits in the editing window with it.

**The published work.** Shuster *et al.* 1992, *PNAS* 89:9225–9229,
"Identification and prevalence of a genetic defect that causes leukocyte
adhesion deficiency in Holstein cattle" (doi
[10.1073/pnas.89.19.9225](https://doi.org/10.1073/pnas.89.19.9225)). Bovine
leukocyte adhesion deficiency is caused by `ITGB2` (CD18) **c.383A>G**, which
turns aspartate 128 into glycine; homozygous calves cannot recruit neutrophils
and die young. All twenty clinically affected calves in that paper were
homozygous, carrier frequency in US Holsteins was about **15 % of bulls and 6 %
of cows**, and every carrier traced back to one bull used by artificial
insemination in the 1950s and 1960s.

**What is and is not published here.** The allele and its consequence are
published and are what the application is checked against. **No base-edited
calf carrying this correction has been reported**, so the design in this
tutorial is the application's, not a reproduction of anyone's result. That is
said plainly rather than implied.

## The two files, and how the allele one was made

```sh
ruby tools/fetch_livestock_examples.rb cattle_ITGB2
```

fetches `NC_037328.1:144769499-144770699` from the reverse strand of the
Hereford reference and writes `cattle_ITGB2_D128.fa`. Codon 128 of that file
reads `GAC` — aspartate, the healthy residue, which is the first check that the
region is the right one.

There is no deposited sequence of the BLAD allele itself. So the tool derives
one: it takes the extract it just fetched and changes **one base**, the second
of codon 128, from A to G, exactly as c.383A>G says, and records that in
`provenance.json`:

> `position 621 (0-based) A>G, no other base changed`

The spec checks that the two files differ in exactly one position, so a
derivation that quietly did more would fail the suite. `GAC` becomes `GGC`:
aspartate becomes glycine, and the file is now the disease allele.

## Step 1 — open the allele

**Home ▸ Open FASTA**, `cattle_ITGB2_BLAD_allele.fa`.

![The derived BLAD allele open](images/cattle-blad/01-open-allele.png)

## Step 2 — how common is it, and in what?

**Design ▸ Carrier surveys**, allele `blad`, and — because the point of the
window is that a frequency belongs to a population — your own genotype counts
beside it: 184 reference animals, 16 carriers.

![The carrier window, filled in](images/cattle-blad/02-carriers-form.png)

![Published surveys, and your own counts](images/cattle-blad/03-carriers-answer.png)

> **bovine leukocyte adhesion deficiency (BLAD): 2 published surveys**

The two rows are the bulls and the cows of Shuster 1992, reported separately
because that is how the paper reports them, each with its breed, its country
and its source. There is deliberately **no third row averaging them**. Under
the table, the application works the user's own counts out over their own
denominator:

> Your own counts: 16 carriers in 200 animals: carrier frequency 8.0 %, allele
> frequency 0.04
>
> Hardy-Weinberg would expect 15.4 carriers in 200 animals and 1.6 homozygotes
> per thousand matings taken at random.

and then says why that last figure is a floor rather than a forecast:

> The Hardy-Weinberg figures assume random mating. In a breed served by a few
> sires that assumption is the first thing to be wrong.

Which is the history of this very allele: one bull, artificial insemination,
and a recessive defect at 15 % before anyone saw a sick calf.

## Step 3 — which editor can restore the base

**Design ▸ Base editor**, position 621, from `G`, to `A`.

![The base-editor window, filled in](images/cattle-blad/04-editors-form.png)

![Three cytosine editors, each with one bystander](images/cattle-blad/05-editors-answer.png)

> **Base editors for G>A at 621 — 3 rows — 1 bystander C in the window at
> protospacer position 6; check whether each one changes the protein.**

Two things in that answer are the tutorial:

**The strand.** Every design is on the **minus** strand, and every editor
offered is a **cytosine** editor — BE4max, evoAPOBEC1-BE4max, YE1-BE4. No
adenine editor appears. A G→A change on the strand we are reading is a C→T
change on the strand the editor deaminates, and the application works that out
rather than making the user do it.

**The bystander.** The guide is `CAGGCCGATGGGGTAGCCCT`, and its editing window
covers not only the base we want but the base immediately before it — the first
position of the same codon. Working the three possibilities through the codon
table:

| What is edited | Codon 128 | Residue |
|---|---|---|
| nothing | `GGC` | glycine — the disease allele |
| the intended base only | `GAC` | **aspartate — corrected** |
| the bystander only | `AGC` | serine |
| both | `AAC` | asparagine |

So the only guide a cytosine editor has here can produce a *third* and a
*fourth* allele at the same codon, neither of them the one anyone wants.
That is not a reason to stop; it is the reason the window reports bystanders
at all, and it is what decides whether this design is used or a prime-editing
design is written instead. The application says, in its own note:

> An editing window says where a base can be changed, not how often each
> position is. … A bystander and the intended edit on separate alleles are a
> different outcome from both on one.

## What this tutorial does not claim

* **No edited calf exists for this allele.** The correction here is a design.
* **No efficiency and no purity figure.** The product purity in the editor
  registry is the published characterisation of the editor, not a prediction
  for this site.
* **No claim that carriers should be culled or kept.** The application reports
  frequencies over their denominators. Breeding decisions are the breeder's.
* **Nothing here is about any individual animal.** Whether an animal carries
  the allele is a genotyping result.

## Repeating it

```sh
ruby tools/fetch_livestock_examples.rb cattle_ITGB2
bundle exec cucumber features/livestock_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=stock-cattle-baseedit
```
