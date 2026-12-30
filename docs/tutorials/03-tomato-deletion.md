<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 3. Tomato, powdery mildew — a knockout made by deleting a piece

**Strategy this tutorial shows:** a pair of guides, a defined deletion, and the
readout that has to follow it.

**The published work.** Nekrasov *et al.* 2017, *Scientific Reports* 7:482,
"Rapid generation of a transgene-free powdery mildew resistant tomato by genome
deletion" ([PMC5428673](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC5428673/)).
Two sgRNAs on opposite strands, 42 bp apart, in *SlMlo1*
(`Solyc04g049090`). The line they called Tomelo carries a homozygous **48 bp
deletion**, is fully resistant to *Oidium neolycopersici*, and carries no
T-DNA — which they showed by mapping whole-genome reads against the vector.

**What the application is checked against here:** that the locus it fetched is
the right one (the first exon translates to the N-terminus of the tomato MLO1
protein, residue for residue), and that two cuts a given distance apart are
reported as a deletion of that size with the junction they would leave — and
with the three other things a pair of cuts does.

## The locus

```sh
ruby tools/fetch_crop_examples.rb tomato
```

fetches 2901 bases of chromosome 4 (`NC_090803.1`, assembly SLM_r2.1, reverse
strand) around the 5′ end of MLO1, NCBI Gene 778228. The start codon is at
position 491 of the file and the first exon encodes `MEATPTWAIAVVCFILLAISIFIEQIIHHIGE`
— the first 32 residues of `NP_001234814.1`, exactly. That is the check that
the right piece of the right chromosome was fetched; the published work edited
this exon.

## Step 1 — open it

![The SlMlo1 locus open](images/tomato/01-open-locus.png)

## Step 2 — ask for pairs of guides inside the first exon

**Design ▸ Paired deletion**. Four fields: the deletion sizes to look for, and
the region both cuts must lie in.

```
deletion  40-60
start     480
stop      620
top       8
```

The region matters. Without it, the closest pair of cuts anywhere in a
three-kilobase locus is usually in an intron, where a deletion does nothing.

![Pairs of guides 40 to 60 bases apart in exon 1](images/tomato/02-pairs.png)

Each row is a pair, with the bases it removes and whether that is a whole
number of codons.

## Step 3 — plan one pair

Run the window again with the two spacers of the pair you want:

![The chosen pair](images/tomato/03-chosen-pair-form.png)

![What the pair leaves](images/tomato/04-deletion-plan.png)

```
58 bp removed between cuts at 518 and 576, a frameshift if it is in coding sequence
Cuts: 518 and 576
Protospacers 38 bp apart, on the same strand
Junction after a clean join: CGTGGGCAATTG|CATTGGAGAGGT
Fragment lost: 58 bp
```

Compare that with the paper: two guides 42 bp apart, 48 bp removed. The
geometry is the same shape — the distance between the cuts is the deletion, and
it is not the distance between the protospacers.

Then the window lists what else the same pair of cuts does:

> The fragment is re-joined in the opposite orientation: an inversion of the
> same size, which an amplicon of the right length does not distinguish from
> the wild type.
>
> One cut repairs and the other does not: a short indel at one site only, and
> no deletion.
>
> The ends are chewed back before they join: a deletion larger than the window,
> running into sequence that was not meant to be removed.
>
> The fragment is retained: an insertion at either junction.

and what it will not do:

> The size here is geometry, not a measurement: it is what two cuts and a clean
> join would leave.
>
> No rate is given. How often the deletion allele is recovered depends on the
> plant, the delivery and the screen.
>
> **Sequence the junction.** An amplicon of the expected length is consistent
> with the deletion and also with an inversion of the same fragment.

That last line is why the authors sequenced, and why a gel alone would not have
settled what Tomelo carries.

## Step 4 — the primers that read it out

**Construct ▸ Primers**, position 600, purpose `sanger`: a pair that amplifies
across the junction with enough room before it for a readable trace.

![Primers across the junction](images/tomato/05-primers.png)

## The same run from the command line

```sh
rbbiolab excise --fasta examples/crops/tomato_SlMlo1.fa \
  --deletion 40-60 --start 480 --stop 620
rbbiolab excise --fasta examples/crops/tomato_SlMlo1.fa \
  --left-spacer CCCTACGTGGGCAATTGCTG --right-spacer GAACAAATTATTCATCACAT
```

## What this tutorial does not show

The sgRNA sequences the authors used are in the paper's supplementary material
rather than in its open-access text, so this is their locus and their geometry,
not their guides. Nothing here says a deletion will be recovered, how often, or
that a line carrying it is resistant: resistance was measured by the authors in
their glasshouse.

The tests behind this tutorial: the tomato scenario of
`features/crop_projects.feature` and the visual scenario
`crop-tomato-deletion`.
