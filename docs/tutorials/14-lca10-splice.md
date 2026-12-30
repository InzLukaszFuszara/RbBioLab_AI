<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 14. Leber congenital amaurosis 10 — a splice site that should not exist

**Strategy this tutorial shows:** a disease allele that changes no amino acid
at all. The variant sits 1,655 bases inside an intron, and what it does is
create a splice donor, so a cryptic exon with a premature stop goes into the
transcript. Every protein-level window in the application has nothing to say
about it; the question needs the splicing windows added in this version.

**The published work.** The allele is *CEP290* c.2991+1655A>G (rs281865192),
the commonest cause of Leber congenital amaurosis 10 in Europe and North
America, described by den Hollander *et al.* 2006, *American Journal of Human
Genetics* 79:556. EDIT-101, the editing approach taken into the BRILLIANCE
trial (Maeder *et al.* 2019, *Nature Medicine* 25:229), delivers *Staphylococcus
aureus* Cas9 and two guides in one AAV5 capsid, subretinally, and removes the
intronic region that carries the new site.

**What the application is checked against here:** that the fetched allele
differs from the reference in exactly one base; that the comparison window
reports exactly one splice donor gained and none lost; and that a nuclease
small enough to share a capsid with its own guides has sites on both sides of
the variant.

## The locus and the allele

```sh
ruby tools/fetch_human_examples.rb CEP290
```

fetches `NC_000012.12:88100500-88102000` read in the direction the gene is
transcribed, and derives the disease allele from it by that one base.

## Step 1 — look at the splice sites of the healthy intron

**Home ▸ Open FASTA**, `human_CEP290_intron26.fa`, then **Design ▸ Splicing ▸
Splice sites**.

![The intron open](images/lca10-splice/01-open-intron.png)

![Nine donors and eighteen acceptors](images/lca10-splice/02-splice-sites.png)

> 9 donor and 18 acceptor consensus matches — A consensus match is a place to
> look, not a splice site.

Twenty-seven matches in 1.5 kb is the honest number and the reason the first
note says what it says. The strongest donor, 8 of 9 consensus positions,
reading `GAGGTAAGT` on the minus strand, is the real one at the end of exon 26.

## Step 2 — put the allele beside it

**Design ▸ Splicing ▸ Sites an allele moves**, and choose
`human_CEP290_IVS26.fa`.

![Choosing the allele file](images/lca10-splice/03-allele-file.png)

![One donor gained](images/lca10-splice/04-donor-gained.png)

> 1 gained, 0 lost, 26 unchanged
>
> donor on the plus strand at 813: ATTGTGAGT, 7 of 9 consensus positions,
> invariant dinucleotide present

One line, and it is the published mechanism. The reference reads `ATTGTGAAT`
at the same place: 5 of 9, and the scan does not report it, because a GT
without its consensus is noise at this length. The one base the allele changes
takes the same position to 7 of 9 — and supplies a second GT dinucleotide
immediately after it. Either reading is a splice donor where there was none,
which is why a cryptic exon of 128 bases goes into the transcript with a stop
codon in it.

## Step 3 — the pair of cuts, and the capsid

A deletion that removes the new site has to be made by two cuts, and both
cuts, the enzyme and its two guides have to fit in one adeno-associated virus.
That rules SpCas9 out and is why the trial uses the *S. aureus* enzyme. With
`SaCas9` chosen, the window finds sites on both sides of the variant: the
excision the trial makes is available in the fetched sequence.

## What this project does not settle

* **How much of the transcript takes the new site.** That is measured on RNA,
  and the window says so on every answer.
* **Whether the photoreceptor recovers.** The trial's endpoint; nothing in a
  sequence answers it.
* **Whether the cryptic exon is in frame.** The application's splicing windows
  will do that arithmetic (tutorial 15) once the exon lengths are handed in; it
  does not look them up.
