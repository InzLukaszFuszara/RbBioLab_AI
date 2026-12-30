<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 7. Chicken, avian leukosis J — removing one amino acid

**Strategy this tutorial shows:** a donor, not an indel. The edit is three
bases: one tryptophan out of a receptor, nothing else changed, the reading
frame intact. That is a homology-directed repair design, and the design problem
is the donor rather than the cut.

**The published work.** Koslová *et al.* 2020, *PNAS* 117(4):2108–2112,
"Precise CRISPR/Cas9 editing of the NHE1 gene renders chickens resistant to the
J subgroup of avian leukosis virus" (doi
[10.1073/pnas.1913827117](https://doi.org/10.1073/pnas.1913827117)). The
receptor the virus uses to enter the cell is the chicken Na⁺/H⁺ exchanger
chNHE1, and tryptophan 38 in its first extracellular loop is the residue the
virus needs. The authors edited primordial germ cells in culture, bred birds
from them, and challenged them: **ΔW38 homozygotes were resistant, ΔW38
heterozygotes were not.** Resistance is recessive, which is a breeding fact as
much as a molecular one.

**What the application is checked against here:** that residue 38 of the
fetched chicken exchanger really is a tryptophan, and that the donor the
application writes reads through the locus with that codon gone and nothing
else altered.

## The locus

```sh
ruby tools/fetch_livestock_examples.rb chicken
```

fetches `NC_052554.1:2255600-2257100` on the reverse strand and writes
`examples/livestock/chicken_SLC9A1_W38.fa`, 1,501 bases of the 5′ end of
*SLC9A1* on chromosome 23.

The codon is found in the file rather than counted from a paper: the
application looks for the exonic context around it and reads what is there.
At offset 454 the file carries `TGG`, and `TGG` is tryptophan. Residue 38 of
RefSeq `NP_001038108.1` is also W, and its neighbourhood reads
`VSEPT**W**EQPWG` — the tryptophan the paper names, in the sequence that was
fetched.

## Step 1 — open the locus

**Home ▸ Open FASTA**, `chicken_SLC9A1_W38.fa`.

![The chicken SLC9A1 locus open](images/chicken/01-open-locus.png)

## Step 2 — whose bird is the reference?

**Design ▸ Farm genomes**:

![Farm genomes, with the chicken reference named](images/chicken/02-farm-genomes.png)

The chicken row is the one worth reading twice. `bGalGal1.mat.broiler.GRCg7b`
is **not a breed**: it is the maternal haplotype of one bird, a cross of a
broiler mother and a White Leghorn father, and the paternal haplotype is a
separate assembly, GRCg7w. So:

> GRCg7b is one haplotype of one bird: the paternal White Leghorn haplotype is
> the separate assembly GRCg7w, so the two parents are two references.

The window also notes that the 21 days for the chicken are incubation, not
gestation, and that editing in the bird goes through primordial germ cells —
which is the route this project used.

## Step 3 — the donor that removes one codon

**Construct ▸ Donor**, with the guide whose cut falls at the codon and the
deletion written as three bases:

| Field | Value |
|---|---|
| spacer | `TCCCCACGGCTGCTCCCAGG` (minus strand, PAM `TGG`, cut at 455) |
| position | 454 |
| delete | 3 |

![The donor window, filled in](images/chicken/03-donor-form.png)

The answer:

> **Single-stranded oligo (ssODN), plus strand — 129 bp (arms 91/36)**

![The donor the application writes](images/chicken/04-donor-answer.png)

The sequence it offers reads

```
…CGCTTGCAGGCCGACGCCACGCGTGTCTCCGAGCCCACC|GAGCAGCCGTGGGGAGAGCCC…
```

where the reference reads `…GAGCCCACC**TGG**GAGCAGCCG…`. The `TGG` is gone and
nothing else is: 129 bases of real sequence with a three-base hole in it. The
arms are deliberately asymmetric (91 and 36), which is the published
observation the window cites — Richardson *et al.* 2016, *Nat Biotechnol*
34:339 — and it warns that the locus is 69 % GC, so the oligo wants checking
for structure before it is ordered.

An ssODN is what the paper used too. The application does not know that; it
offers the cheapest format that fits a three-base edit, and the two agree.

## Step 4 — what the founder is, when the route is germ cells

**Design ▸ Founder plan**, route `primordial_germ_cells`, species `chicken`:

![Edited germ cells, then a bird](images/chicken/05-germ-cells.png)

> chicken, edited primordial germ cells: the first animal is a mosaic, not a
> genotype; 7 things are still owed

The route's own entry says what makes it different from a zygote injection:

> The cells are genotyped, cloned and characterised before any animal exists,
> so the intended genotype is known in advance.

and what it costs:

> The founder is a germ-line chimaera: it does not carry the edit itself and
> has to be bred to show anything.

For this project that is the central fact. The paper's resistance was only in
homozygotes, so the programme is: edited cells → chimaeric cockerels → ΔW38
heterozygous offspring → intercross → homozygotes → challenge. Four
generations, each 21 days of incubation plus months to sexual maturity, before
there is anything to test.

## What this tutorial does not claim

* **No resistance is predicted.** The challenge was the authors'. The
  application does not model virus entry, and the receptor's other jobs — NHE1
  is a pH regulator in every cell — are not assessed here either.
* **No claim that three bases is a safe edit.** The paper reports no visible
  side effect in its birds; that is their measurement in their birds.
* **Nothing is said about whether such a bird may be reared or sold.** The
  application files nothing with anyone.

## Repeating it

```sh
ruby tools/fetch_livestock_examples.rb chicken
bundle exec cucumber features/livestock_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=stock-chicken-donor
```
