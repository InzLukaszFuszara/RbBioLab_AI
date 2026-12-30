<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 19. Familial hypercholesterolaemia — silencing a gene without a break

**Strategy this tutorial shows:** epigenome editing. Nothing is cut, nothing is
written, and the sequence of the genome is the same afterwards; what changes is
the methylation and the chromatin over one promoter.

**The published work.** Cappelluti *et al.* 2024, *Nature* 627:416
(PMC10937395), silenced *Pcsk9* in mice with a triple of engineered
transcriptional repressors — the KRAB domain, the catalytic domain of DNMT3A
and its cofactor DNMT3L — aimed at the CpG island over the promoter. A single
dose of lipid nanoparticles carrying their messenger RNAs almost halved
circulating PCSK9 for nearly a year, and the repressive marks survived forced
liver regeneration. No double-strand break was made at any point. PCSK9 itself
is the target of two licensed antibodies and an siRNA, so what a lower level
does in people is already known.

**What the application is checked against here:** that the fetched promoter
holds exactly one CpG island by the standard criteria and that it covers the
transcription start site; that the repressor window designs against that site
for the cell type named; and that it says what no double-strand break does not
mean.

## The locus

```sh
ruby tools/fetch_human_examples.rb PCSK9
```

fetches `NC_000001.11:55038800-55040300` — from upstream of the human *PCSK9*
transcription start site at 55,039,445 into the first intron. The published
work was in mouse; this is the human locus, and the design here is the
application's own.

## Step 1 — find the island

**Home ▸ Open FASTA**, then **Epigenome ▸ Methylation ▸ CpG islands**, with the
chromosome and the start coordinate so that the answer is in genome
coordinates.

![The promoter open](images/fh-silence/01-open-promoter.png)

![The island form](images/fh-silence/02-cpg-form.png)

![One island](images/fh-silence/03-cpg-island.png)

> 1 CpG island(s) by the Gardiner-Garden and Frommer criteria

chr1:55,039,253–55,040,301: 67 per cent GC, observed CpG 0.77 of expected,
and it covers the start site. That is the island the published repressors were
aimed at, found from sequence alone by a 1987 rule the window names and cites —
over 200 bases, GC above half, observed CpG at least 0.6 of expected.

## Step 2 — design the repressor

**Epigenome ▸ Editing ▸ Repress a gene**, gene `PCSK9`, cell type
`hepatocyte`, start site 646 — the position of the start site in the open
sequence.

![The repressor form](images/fh-silence/04-repress-form.png)

![Guides, ranked, with their distance from the start site](images/fh-silence/05-repressor.png)

The window answers with ZIM3-KRAB as the effector and ranks guides by their
distance from the start site as well as by sequence, because for a repressor
the distance is the design: the window around a transcription start site is
where a KRAB domain works, and a guide 400 bases away is not a weaker version
of the same thing.

The cell type is not optional in this window, and that is deliberate across
the whole epigenome half of the application: a promoter's accessibility and its
methylation are properties of a cell type, and a request without one is refused
by name rather than answered for some default tissue.

## Step 3 — the sentences that come with the answer

The window says, as it always does, that **no double-strand break is not no
risk**, and names what remains: the effector binds elsewhere too, the silencing
spreads to neighbouring genes or does not depending on the locus, and
durability is the interval it was measured over and nothing longer. For this
project that last one carries the weight: the mouse work's claim is a year, in
mouse liver, and nothing in the application turns that into a claim about a
person.

## What this project does not settle

* **How much PCSK9 falls, if any.** Measured as protein in serum, and as
  transcript per cell.
* **Whether the state is inherited through division.** DNA methylation is
  maintained through mitosis; that is why this combination of domains was
  chosen, and it is still a measurement in each cell type.
* **A found bug, fixed here.** Naming a start site by position from the command
  line raised an error instead of answering, because the command line reached
  for a helper only the window had. Every run of `repress` or `activate` with
  `--start-site` was broken, and no suite had executed that path. It is fixed,
  with examples that drive it from both front ends.
