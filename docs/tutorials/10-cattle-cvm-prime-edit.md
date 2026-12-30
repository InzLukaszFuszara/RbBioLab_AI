<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 10. Cattle, complex vertebral malformation — the change base editing cannot make

**Strategy this tutorial shows:** knowing when a tool does not apply. The
correction here is a transversion, base editors make only transitions, and the
right answer from a design window is "not with this; try the other thing".

**The published work.** Thomsen *et al.* 2006, *Genome Research* 16:97–105, "A
missense mutation in the bovine SLC35A3 gene, encoding a UDP-N-acetylglucosamine
transporter, causes complex vertebral malformation" (doi
[10.1101/gr.3690506](https://doi.org/10.1101/gr.3690506)). CVM is a recessive
defect of Holstein cattle: homozygous calves are aborted or born with fused and
misshapen vertebrae around the cervico-thoracic junction. The cause is a G→T
change in *SLC35A3* that turns **valine 180 into phenylalanine**; the paper
showed complete cosegregation, abnormal glycosylation in affected tissue, and
that the mutated gene cannot rescue a yeast mutant that the wild-type gene
rescues. Carrier surveys the application carries: **2.9 %** in 342 Holsteins in
south China (Wang *et al.* 2011, *Genet Mol Res* 10:2443–2448 — 2.3 % of cows,
4.0 % of bulls) and **3.2 %** in Holsteins in Thrace, Turkey (Avanus and
Altınel 2017, *J Vet Sci* 18:465–470, who also give the allele frequency as
0.016).

**What the application is checked against here:** that codon 180 of the fetched
bovine *SLC35A3* really is valine, that no base editor in the registry can
restore it, and that prime editing can.

## The files

```sh
ruby tools/fetch_livestock_examples.rb cattle_SLC35A3
```

fetches `NC_037330.1:43261364-43262564` from the reverse strand of the Hereford
reference — codon 180 reads `GTT`, valine — and derives the disease allele from
it by changing the first base of that codon to T, giving `TTT`, phenylalanine.
The derivation is one base and is recorded in `provenance.json`.

A note on numbering: the literature on this allele is usually written
`c.559G>T`, counted on the transcript the authors used. In the coding sequence
of the current RefSeq the first base of codon 180 is **c.538**. The residue is
the same residue — valine 180, as both the paper and the fetched protein say —
and the tutorial uses the codon rather than the nucleotide count for that
reason. The application never guesses between two numberings: it finds the
codon in the sequence and reports where it is in the file.

## Step 1 — open the allele

**Home ▸ Open FASTA**, `cattle_SLC35A3_CVM_allele.fa`.

![The derived CVM allele open](images/cattle-cvm/01-open-allele.png)

## Step 2 — ask the base-editor window, and get told no

**Design ▸ Base editor**, position 619, from `T`, to `G`:

![No base editor makes this change](images/cattle-cvm/02-no-base-editor.png)

> **no base editor makes T>G; try prime editing instead**

The table is empty and the status line says why. Deaminase base editors convert
C•G to T•A and A•T to G•C — transitions. T→G is a transversion, and no editor
in the registry claims it. (CGBE1 is in the registry and makes C→G; it does not
help here, because the base that would have to change is not a C on either
strand of this codon.)

This is the answer the tutorial is about. An empty table with a sentence is
worth more than a ranked list of designs that cannot work, and the application
points at the tool that can rather than leaving the user to work it out.

## Step 3 — prime editing, at the same position

**Design ▸ Prime editor**, same position, same change:

![The pegRNA window, filled in](images/cattle-cvm/03-pegrna-form.png)

![Three pegRNAs where base editing had none](images/cattle-cvm/04-pegrna-answer.png)

> **pegRNAs at 619 — 3 rows — model rbbiolab-heuristic-0.1**

Each row carries the three things a pegRNA actually is: the spacer, the primer
binding site that the nicked strand anneals to, and the reverse-transcription
template that carries the correction. The best-ranked design nicks 16 bases
from the edit, with a 13-base PBS and a 27-base template, and the window also
prints the 3′ extension as one string ready to order and the PE3 nicking guide
beside it.

The model name is printed on purpose: the ranking is this application's own
heuristic, not a published efficiency predictor, and a design ranked first is
first in that heuristic and nothing more.

## Step 4 — who is actually carrying this

**Design ▸ Carrier surveys**, allele `cvm`:

![Two populations, reported separately](images/cattle-cvm/05-carriers.png)

> **complex vertebral malformation (CVM): 2 published surveys**

Two Holstein populations, one in China and one in Turkey, 2.9 % and 3.2 %
carriers — close to each other and reported separately all the same, with a
note on the Turkish entry that the same study gives the allele frequency as
0.016, "which is the other way of reporting the same population". The window
says, every time:

> A carrier frequency and an allele frequency are different numbers; each
> survey says which one it gives.

For a recessive lethal in a breed served by a few bulls, that distinction is
the difference between a number that sounds small and a mating plan that
produces dead calves.

## What this tutorial does not claim

* **No edited animal exists for this allele**; the designs here are the
  application's.
* **No efficiency.** Prime editing at a given site varies by orders of
  magnitude; the score is a heuristic ranking and says so.
* **No breeding recommendation.** Genotyping and mating decisions are the
  breeder's, and nothing here is about an individual animal.
* **No claim that correcting an allele is preferable to selecting against it.**
  The surveys in this very window are the record of a defect being removed from
  a population by testing and selection alone.

## Repeating it

```sh
ruby tools/fetch_livestock_examples.rb cattle_SLC35A3
bundle exec cucumber features/livestock_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=stock-cattle-pegrna
```
