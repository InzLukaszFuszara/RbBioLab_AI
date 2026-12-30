<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 6. Pig, PRRS — taking out the exon that encodes one domain

**Strategy this tutorial shows:** a knockout that is not a knockout. Two guides
in the flanking introns remove one exon, the reading frame survives, and the
protein keeps every job except the one the virus uses.

**The published work.** Burkard *et al.* 2017, *PLoS Pathogens* 13(2):e1006206,
"Precision engineering for PRRSV resistance in pigs: Macrophages from genome
edited pigs lacking CD163 SRCR5 domain are fully resistant to both PRRSV
genotypes while maintaining biological function" (doi
[10.1371/journal.ppat.1006206](https://doi.org/10.1371/journal.ppat.1006206)),
and the challenge study that followed it, Burkard *et al.* 2018, *Journal of
Virology* 92:e00415-18. CD163 is the fusion receptor the virus needs; its fifth
scavenger-receptor cysteine-rich domain, SRCR5, is encoded by exon 7 alone. Two
guides either side of that exon took it out of the genome of live pigs, which
grew normally and whose macrophages the virus could not enter.

**What the application is checked against here:** that the two guides the paper
names are present, with a PAM, exactly where the paper says they are in the
fetched pig locus; and that the deletion between them is a whole number of
codons, which is the reason the rest of CD163 is still made.

## The locus, and why the file is a region rather than a gene

```sh
ruby tools/fetch_livestock_examples.rb pig
```

fetches `NC_139387.1:70114100-70115800` and writes
`examples/livestock/pig_CD163_exon7.fa` — 1,701 bases spanning intron 6, exon 7
and the start of exon 8. Everything this project needs is inside that window:
both guides sit in introns, so a transcript file would not contain them at all.

## Step 1 — open the region

**Home ▸ Open FASTA**, `pig_CD163_exon7.fa`. The status line answers with the
length, which is the first check that the file is the one the provenance
record describes.

![The pig CD163 region open](images/pig/01-open-locus.png)

## Step 2 — ask whose genome this is

**Design ▸ Farm genomes**. The new group sits beside the Crops group on the
Design tab:

![The Livestock group on the Design tab](images/pig/02-livestock-group.png)

The table answers with the breed, not just the assembly:

![Farm reference genomes, by breed](images/pig/03-farm-genomes.png)

`Sscrofa11.1` is **one Duroc female**. The note under the table says what that
costs here:

> Commercial pigs are crossbred, so a commercial animal is not the Duroc in the
> assembly and may differ from it at the target site.

That is not pedantry in this project: the guides below were designed on a
reference and used in zygotes from commercial animals.

## Step 3 — the pair of cuts

**Design ▸ Paired deletion**, with the two published spacers typed in:

| Guide | Spacer | Where the paper puts it |
|---|---|---|
| sgSL26 | `GAATCGGCTAAGCCCACTGT` | 121 bp upstream of exon 7 |
| sgSL28 | `CCCATGCCATGAAGAGGGTA` | 30 bp downstream of exon 7 |

![Both spacers typed into the paired-deletion window](images/pig/04-excise-form.png)

Both are found in the fetched region, each followed by an NGG PAM (`AGG` and
`GGG`), and the distances in the paper hold base for base: from the end of
sgSL26, 121 bases of intron, then 315 bases of exon 7, then 30 bases, then
sgSL28. The spec `spec/rbbiolab/livestock_spec.rb` asserts that arithmetic, so
if the assembly moves, the suite fails rather than the tutorial lying.

![What the two cuts would leave](images/pig/05-excise-answer.png)

The window answers:

> **486 bp removed between cuts at 388 and 874, a whole number of codons**

486 is divisible by three, and exon 7 is 315 bases — also divisible by three.
That is the whole design: the transcript loses 315 bases, the protein loses 105
residues, and the reading frame of everything downstream is untouched. The
paper confirmed exactly this in the animals, by amplifying exons 4 to 9 from
cDNA: 1,686 bases from an intact allele, 1,371 from an edited one, a difference
of 315.

The paper's own gel-based prediction for the genomic PCR was a ~450 bp
deletion, 36 bases less than the geometry of its own stated distances gives.
The window reports the geometry; the difference is worth noting rather than
smoothing over, and it is the kind of thing a junction sequence settles.

Beside the deletion the window lists what the same pair of cuts also does —
the inversion first:

> The fragment is re-joined in the opposite orientation: an inversion of the
> same size, which an amplicon of the right length does not distinguish from
> the wild type.

The paper's founders are the evidence for taking that seriously. Of four
edited piglets, one had a clean deletion, one had 9 bases inserted between the
cut sites, one had 66 bases inserted and a 2 bp truncation, and one had a 304
bp deletion running past the cut. A size check alone would have called several
of them the intended product.

## Step 4 — what the first animals actually are

**Design ▸ Founder plan**, species `pig`:

![What a zygote injection gives](images/pig/06-founder-plan.png)

> pig, injection into the zygote: the first animal is a mosaic, not a genotype;
> 7 things are still owed

Three of those seven are the ones this paper had to work through:

* genotype more than one tissue — the paper genotyped ear biopsies, tail
  clippings and buffy coat, and founder 310 was mosaic across them;
* sequence the whole target region — which is how the insertions above were
  found;
* breed the founder and genotype the offspring — the line began with the
  310 × 345 mating, where the edited alleles segregated as single loci.

## What this tutorial does not claim

* **No resistance is predicted.** The virus challenge was done by the authors
  in their animals. Nothing in the application tests tropism.
* **No efficiency.** The paper's own editing rate varied several-fold between
  days of the same protocol; the window gives none for that reason.
* **No welfare or release opinion.** The founder plan lists what is owed
  scientifically. Whether any of it may be done, and where, is not a question
  this application answers.

## Repeating it

```sh
ruby tools/fetch_livestock_examples.rb pig
bundle exec cucumber features/livestock_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=stock-pig-exon
```
