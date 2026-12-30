<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 5. Banana, streak disease — a target that is not one of the plant's genes

**Strategy this tutorial shows:** working on a sequence that is in the genome
but is not the plant's own gene, and being told plainly that the reference
genome you can reach does not contain your target.

**The published work.** Tripathi *et al.* 2019, *Communications Biology* 2:46,
"CRISPR/Cas9 editing of endogenous banana streak virus in the B genome of
*Musa* spp. overcomes a major challenge in banana breeding"
([PMC6355771](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6355771/)). The B
genome of plantain carries integrated copies of banana streak virus (eBSV)
that can come out of the genome under stress and start an infection. The
authors cut three sites in the integrated virus of plantain Gonja Manjaya
(AAB). Their three guides, from the paper:

| Target | Spacer |
|---|---|
| ORF1 | `TTGAGCAAAGAAGACGTTG` |
| ORF2 | `GCTGGAACAACTGGTGACT` |
| ORF3 | `ATGGAGTTCATATGATCAT` |

Mutation efficiency was 95 % across the three sites. Of eight events put under
two weeks of water stress and watched for 60 days, six stayed asymptomatic and
two showed moderate symptoms, with episomal virus found only in the
symptomatic plants.

**What the application is checked against here:** that the three published
guides are found, each with an NGG PAM, in the reference genome of the virus
fetched from NCBI — and that the application says the plantain's B genome is
not something it can reach, rather than scanning the A genome and calling it an
answer.

## The sequence

```sh
ruby tools/fetch_crop_examples.rb banana
```

fetches `NC_003381.1`, the 7389-base reference genome of banana streak OL
virus. This is the virus whose integrated copy is the target; the integration
itself is in *Musa balbisiana*, which is the point of step 2.

## Step 1 — open it

![The BSOLV genome open](images/banana/01-open-genome.png)

## Step 2 — ask what genome the application has

**Design ▸ Crop genomes**:

![What is missing for banana](images/banana/02-genomes-missing-b.png)

```
CROP                 ASSEMBLY            GENOME                                      COPIES  CHROMOSOMES  SEQUENCE
banana and plantain  Musa_acuminata_v2   AAB in plantain; the assembly is an A …     3       not stated   missing: B genome (Musa balbisiana)
```

and in the notes:

> banana and plantain: NOT HERE — B genome (*Musa balbisiana*)
>
> banana and plantain: NOT HERE — the eBSV integrations themselves, which are
> absent from the A genome
>
> The reference is an A genome. A plantain such as Gonja Manjaya is AAB, so
> neither its B genome nor its copy number is in the reference.
>
> This assembly's Ensembl record publishes no karyotype, so the chromosome
> count is not stated here.

This is the whole value of the step. Ensembl Plants has *Musa acuminata*; the
target is in *Musa balbisiana*. An off-target scan against the A genome would
run, finish, and mean nothing about the plant being edited, and the window says
so before the scan rather than after it.

## Step 3 — find the published guides in the reference

**Design ▸ Promoter elements** takes any named sequence, so the three published
guides go in as three named elements:

![All three published guides found](images/banana/03-published-guides.png)

```
3 of 3 elements found; 8 guide(s) cut inside an element
ORF1 guide: at 894 on the plus strand, 19 bp
ORF2 guide: at 1091 on the plus strand, 19 bp
ORF3 guide: at 4820 on the plus strand, 19 bp
```

All three are in the reference genome, each followed by an NGG PAM (AGG, GGG,
AGG). That is the check: the published design and the fetched sequence agree
without anything being typed from memory.

## Step 4 — scan one of them

**Design ▸ Off-targets**, spacer `TTGAGCAAAGAAGACGTTG`, three mismatches:

![The off-target scan](images/banana/04-offtargets.png)

The hits are reported with their bulges as well as their mismatches. Read the
scan for what it is: a scan of the sequence that is open, which is the virus —
not of the triploid plant genome around it, which the application does not
have.

## Step 5 — what a readout can and cannot settle

**Validation ▸ Which assay settles what**, with the aim "confirm the edit":

![The assay catalogue](images/banana/05-assays.png)

Twelve assays, each carrying what it cannot settle, under the sentence:

> An assay's silence is not an answer to a question it does not address. A
> validation plan built from the assays that were easiest to get working will
> answer the questions those assays happen to ask, and leave the one that
> mattered untouched.

For this project the untouched question is the one the paper itself leaves
open: a PCR for episomal virus that comes back negative says the virus was not
detected under those conditions, not that every integrated copy is gone.

## The same run from the command line

```sh
rbbiolab genomes --crop banana
rbbiolab ebe --fasta examples/crops/banana_BSOLV_genome.fa \
  --elements "ORF1 guide=TTGAGCAAAGAAGACGTTG,ORF2 guide=GCTGGAACAACTGGTGACT,ORF3 guide=ATGGAGTTCATATGATCAT"
```

## What this tutorial does not show

No claim that a plant is virus-free, and no field performance. The paper's own
result is that six of eight events stayed asymptomatic over 60 days of
stress — not that the genome was cleared. Nothing here changes that, and the
application reports the remaining copies as an open question.

The tests behind this tutorial: the banana scenario of
`features/crop_projects.feature` and the visual scenario `crop-banana-ebsv`.
