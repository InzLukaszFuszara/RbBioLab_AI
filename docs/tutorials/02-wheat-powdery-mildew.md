<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 2. Wheat, powdery mildew — one gene that is three genes

**Strategy this tutorial shows:** specificity in a polyploid. The question is
not "is this guide good?" but "does this guide reach every copy?"

**The published work.** Wang *et al.* 2014, *Nature Biotechnology* 32:947–951,
"Simultaneous editing of three homoeoalleles in hexaploid bread wheat confers
heritable resistance to powdery mildew" (doi
[10.1038/nbt.2969](https://doi.org/10.1038/nbt.2969)). Bread wheat is
allohexaploid: *MLO* exists as *TaMLO-A1*, *-B1* and *-D1*, one per subgenome.
Knocking out one of them does nothing for the plant. Resistance needed all
three. Later work on the same locus: Li *et al.* 2022, *Nature* 602:455–460.

**What the application is checked against here:** that a spacer it reports as
cutting all three copies really is present, with a PAM, in all three
homoeologs of the IWGSC reference, and that a spacer that reaches only one is
reported with the copies it misses rather than as a design.

## Which three genes are the three homoeologs

This had to be settled before any design, and it was settled from the data
rather than from the names. UniProt lists forty-odd wheat MLO proteins. The
three that are each other's closest relatives *and* closest to barley Mlo
(P93766, the susceptibility gene the wheat work is modelled on) are:

| Copy | Gene | Chromosome | Identity to barley Mlo |
|---|---|---|---|
| A | `TraesCS5A02G494800` | 5A | 89 % |
| B | `TraesCS4B02G322700` | 4B | 87 % |
| D | `TraesCS4D02G319100` | 4D | 89 % |

They are 94–96 % identical to one another, and the next-closest wheat MLO
proteins are below 75 %. The neighbouring genes on the same chromosomes
(`…494400`, `…322100`, `…318600`) are a *different* MLO triad and are not this
one; picking them by name alone would have designed against the wrong locus.

```sh
ruby tools/fetch_crop_examples.rb wheat
```

writes the three gene regions as `examples/crops/wheat_TaMLO_{A1,B1,D1}.fa`.

## Step 1 — open one copy, and keep the other two to hand

**Home ▸ Open FASTA**, `wheat_TaMLO_A1.fa`. The other two are given to the
homoeolog window as files, because the point of the window is to compare them.

![The A copy open in the window](images/wheat/01-open-homoeolog.png)

## Step 2 — let the application say how many copies there are

**Design ▸ Crop genomes**. Wheat is `AABBDD`, twenty-one chromosomes, and the
copies column says **3**:

![Wheat is three copies](images/wheat/02-crop-genomes.png)

The notes under the table add the two things this costs:

> One gene is three homoeologs, one per subgenome; a knockout phenotype
> usually needs all three.
>
> The assembly also carries an unplaced-sequence region (Un), so a scan
> restricted to the 21 chromosomes is not a whole-genome scan.

## Step 3 — one spacer, three copies

**Design ▸ Homoeologs**. Give it the spacer and the three files as
`label=path` pairs:

```
spacer       CAAGCGGCACAAGAACGCGC
gene copies  5A=…/wheat_TaMLO_A1.fa,4B=…/wheat_TaMLO_B1.fa,4D=…/wheat_TaMLO_D1.fa
```

![The homoeolog form](images/wheat/03-homoeolog-form.png)

![Three of three copies cut](images/wheat/04-three-of-three.png)

```
CAAGCGGCACAAGAACGCGC: cuts 3 of 3 copies — every copy given is cut
COPY  VERDICT  MM  POSITION  STRAND  PAM
5A    cuts      0  672       plus    TGG
4B    cuts      0  412       plus    TGG
4D    cuts      0  666       plus    TGG
```

Forty-nine spacers in this locus are exact in all three copies with an NGG PAM,
which is why a single-guide design is possible at all. The positions differ
because the three genes are not the same length; the window reports each
position on the forward strand of the copy it was given, so the three can be
read side by side.

## Step 4 — what a one-genome design looks like

Run it again with a spacer taken from the A copy alone:

![A spacer that reaches nothing](images/wheat/05-one-genome-spacer.png)

```
GTCGCAGAACAGCAAGTTCG: cuts 0 of 3 copies — misses 5A, 4B, 4D
5A: the spacer is present at 1700 but the PAM is ACT, which this nuclease does not read
```

The window separates the three ways a copy can fail: **mismatched**, **no PAM**
(the sequence is there, the nuclease cannot cut it), and **absent**. The first
is the one that catches people out in a polyploid: a guide that is perfect on
A and carries two mismatches on D is a guide that may knock out two thirds of
the locus and leave the plant susceptible.

## What the window refuses to turn into a number

> A copy that was not handed in is not a copy that does not exist: this answers
> only for the sequences given.
>
> No editing efficiency is given here. Whether a matched site is cut in a plant
> depends on delivery, chromatin and the plant.
>
> A mismatched copy can still be cut, and an exact copy can still fail; the
> mismatch count is a reason to check a copy in the plant, not a prediction.

## The same run from the command line

```sh
rbbiolab homoeologs --spacer CAAGCGGCACAAGAACGCGC \
  --gene-copies 5A=examples/crops/wheat_TaMLO_A1.fa,\
4B=examples/crops/wheat_TaMLO_B1.fa,\
4D=examples/crops/wheat_TaMLO_D1.fa
```

## What this tutorial does not show

The published guide sequences of Wang 2014 are not in an open-access copy of
the paper, so this tutorial does not claim to reproduce their guide. What it
reproduces is the locus — the three homoeologs, identified from sequence — and
the question their work turns on. The resistance they measured is theirs; none
of it is predicted here.

The tests behind this tutorial: the three wheat scenarios of
`features/crop_projects.feature` and the visual scenario
`crop-wheat-homoeologs`.
