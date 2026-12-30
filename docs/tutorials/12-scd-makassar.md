<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 12. Sickle cell disease — editing the sickle codon to a benign variant

**Strategy this tutorial shows:** changing one base instead of cutting. The
same disease as tutorial 11, approached at the mutation itself, and the
protospacer adjacent motif — not the window, not the score — is what decides
which editor can be used at all.

**The published work.** Newby *et al.* 2021, *Nature* 595:295, converted the
sickle allele of *HBB* to haemoglobin G-Makassar with an adenine base editor
carrying a Cas9 variant that reads NRCH motifs, ABE8e-NRCH (the motif
engineering is Miller *et al.* 2020, *Nature Biotechnology* 38:471). Hb
G-Makassar is a benign variant: β6 is alanine instead of glutamate, and the
polymer does not form. Li *et al.* 2024, *Molecular Therapy* 32:103 (PMC11638829)
describes the same edit delivered in vivo and states the design exactly: the
guide has a **CACC** motif, the intended A sits at **position 7** of the
protospacer, the conversion reads **GTG → GCG** on the complementary strand,
and the bystanders at **positions 9 and 12** are silent.

**What the application is checked against here:** that the fetched allele
reads GTG at codon 6 and differs from the reference in exactly one base; that
the window offers an adenine editor on an NRCH motif with the published motif
and the target at position 7; that it names the substrates at 9 and 12; and
that the edited codon reads alanine.

## The locus and the allele

```sh
ruby tools/fetch_human_examples.rb HBB
```

fetches `NC_000011.10:5226500-5227500` read in the direction the gene is
transcribed, and derives the sickle allele from it by the one base rs334
changes. Both files are in `examples/human`, and the derivation is in
`provenance.json`: no patient's sequence is in this repository.

## Step 1 — open the sickle allele

**Home ▸ Open FASTA**, `human_HBB_sickle.fa`. Codon 6 sits 18 bases after the
start codon and reads `GTG`.

![The sickle allele open](images/scd-makassar/01-open-allele.png)

## Step 2 — ask which base editor reaches it

**Design ▸ Editing ▸ Base editor**.

![The base-editor button](images/scd-makassar/02-base-editor-button.png)

The question the window takes is a plus-strand change. The edit the paper
makes is an A→G on the strand opposite the T of `GTG`, which on the plus
strand is **T→C at position 498**; the window works out for itself that this
means an adenine editor on a minus-strand guide.

![Position, from and to](images/scd-makassar/03-position.png)

## Step 3 — the designs

![Three designs, two editors](images/scd-makassar/04-editors.png)

> Base editors for T>C at 498 — 3 row(s)

| Editor | Spacer | PAM | Strand | Position | Outside |
|---|---|---|---|---|---|
| ABE8e-NG | TTCTCCACAGGAGTCAGATG | CAC | minus | 7 | 2 |
| ABE8e-NRCH | TTCTCCACAGGAGTCAGATG | CACC | minus | 7 | 2 |
| ABE8e-NG | TCCACAGGAGTCAGATGCAC | CAT | minus | 4 | — |

The second row is the published design, base for base: the same spacer, the
**CACC** motif, the target adenine at **position 7**. The first row is the
same spacer reached by a near-motifless editor instead, which is the honest
alternative when the motif-specific enzyme is not to hand and costs
specificity.

The **Outside** column is where this project changed the application. The
window used to report bystanders inside the catalogued window, 4 to 8, and
this design has none there — which reads as a promise that nothing else is
edited. The paper tracked two further adenines at positions 9 and 12. The
window now counts substrates four positions either side of the window as well
and says, in as many words, that the window is where most editing happens and
not a boundary. The two it names here are exactly those the paper tracked.

## Step 4 — what the edited codon reads

`GTG` with the central base changed is `GCG`: alanine, haemoglobin G-Makassar.
Both bystanders are silent, as the paper reports, which is why the design is
usable at all — this is a case where the bystanders decide, and they happen to
fall kindly.

## What this project does not settle

* **No efficiency, no product purity for this guide.** The catalogue's purity
  figure is the editor's, measured elsewhere.
* **Hb G-Makassar is benign as a homozygous human variant**, which is evidence
  from people who carry it, not from this design.
* **Nothing here is a dose or a delivery plan.** The in vivo work used a
  helper-dependent adenoviral vector; the application will formulate a
  particle, but it refuses a dose for a person at every window.
