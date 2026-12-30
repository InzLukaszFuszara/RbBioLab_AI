<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 1. Rice, bacterial blight — editing a promoter instead of a gene

**Strategy this tutorial shows:** target context and promoter editing. The gene
is left intact; what is broken is the place the pathogen's effector docks.

**The published work.** Oliva *et al.* 2019, *Nature Biotechnology* 37:1344–1350,
"Broad-spectrum resistance to bacterial blight in rice using genome editing"
([PMC6831514](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6831514/)). *Xanthomonas
oryzae* pv. *oryzae* injects TAL effectors that bind defined elements in the
promoters of the sugar transporters *SWEET11*, *SWEET13* and *SWEET14* and turn
them on; the plant then feeds the bacterium. The authors broke those binding
elements and left the genes alone. Line 11.1.3 resisted all eleven strains they
tested in the field.

**What the application is checked against here:** that it finds the published
binding elements at the published positions in the promoter it fetched itself,
and that it reports a promoter edit as a regulatory change rather than as a
knockout.

## Before you start

The locus comes from Ensembl Plants, not from this repository's imagination:

```sh
ruby tools/fetch_crop_examples.rb rice
```

That writes `examples/crops/rice_SWEET14_promoter.fa` — the *SWEET14* gene
region (`Os11g0508600`, IRGSP-1.0) with 1500 bases of upstream sequence, which
is where the binding elements are — and records the request in
`examples/crops/provenance.json`.

## Step 1 — open the promoter

**Home ▸ Open FASTA**, and choose `examples/crops/rice_SWEET14_promoter.fa`.
The status line says what was opened and the pane below shows the bases.

![The rice SWEET14 promoter open in the window](images/rice/01-open-promoter.png)

## Step 2 — find the Crops group

**Design** tab. The Crops group is at the right-hand end of the ribbon; the
window scrolls it into view when a command in it is chosen from the search box
(Ctrl+K).

![The Crops group of the Design tab](images/rice/02-crops-group.png)

## Step 3 — ask what the application knows about the rice genome

Press **Crop genomes**. Rice is IRGSP-1.0, `AA`, one copy of the gene, twelve
chromosomes — and the window says that rice gene identifiers here are RAP-DB
locus ids, which is why the file is named for `Os11g0508600` and not for an
`ENS…` accession.

![The crop reference genomes](images/rice/03-crop-genomes.png)

## Step 4 — give it the published binding elements

Press **Promoter elements**. The window asks for the elements by name and
sequence, because **no element sequence ships with the application**: one
written from memory would look right and point at the wrong twenty bases.
These two are from the paper's Table 1:

| Element | Sequence |
|---|---|
| TalC EBE | `CATGCATGTCAGCAGCTGGTCAT` |
| AvrXa7 EBE | `ATAAACCCCCTCCAACCAGGTGCTAA` |

Type them as `name=sequence` pairs, and set **start site** to 1501 — the first
base of the gene in this file, so that offsets are reported the way a paper
reports them.

![The promoter-elements form](images/rice/04-elements-form.png)

## Step 5 — read the answer

![Both elements found, and the guides that cut inside them](images/rice/05-elements-answer.png)

Both elements are found:

* **TalC EBE** at 1409, which is **−91** from the start site;
* **AvrXa7 EBE** at 1470, which is **−30**.

Both sit just upstream of the transcription start site, where the published
elements are. Eight candidate guides cut inside one of them, and the table says
which element each one breaks.

The window then says what it will not say:

> An element broken is not a gene knocked out: the gene is intact and its
> promoter must still work for everything else it drives.
>
> No expression is predicted here. Whether the promoter still fires, and
> whether the effector still docks, are measurements in the plant.
>
> Breaking one binding element leaves the others: a pathogen population carries
> effectors for more than one, which is why the published work edited three
> promoters and not one.

That last sentence is the design. One edited promoter is not broad-spectrum
resistance; the paper edited three.

## Step 6 — ask what the edit does to the region

**Epigenome ▸ Elements** (the regulatory window) reads the edited region and
lists what else is in it. The answer ends with the sentence that matters for a
promoter edit: a consensus match is a place to look, not a bound factor.

![The regulatory consequence of the edit](images/rice/06-regulatory-consequence.png)

## The same run from the command line

```sh
rbbiolab ebe --fasta examples/crops/rice_SWEET14_promoter.fa \
  --elements "TalC EBE=CATGCATGTCAGCAGCTGGTCAT,AvrXa7 EBE=ATAAACCCCCTCCAACCAGGTGCTAA" \
  --start-site 1501
```

## What this tutorial does not show

No field performance, no yield, and no claim that an edited line is safe to
release. The resistance in the paper was measured by its authors, in their
conditions, by lesion length fourteen days after leaf-tip clipping. Nothing
here predicts it.

The tests behind this tutorial: `features/crop_projects.feature` (the first two
scenarios) and the visual scenario `crop-rice-promoter`, whose frames are the
screenshots above.
