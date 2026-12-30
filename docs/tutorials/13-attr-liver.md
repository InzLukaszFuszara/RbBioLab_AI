<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# 13. Transthyretin amyloidosis — a particle for the liver, and the dose the application will not give

**Strategy this tutorial shows:** editing in the body rather than in a dish,
and what the application does when the next question is a human dose. The edit
itself is the simplest of all ten — knock the gene out — and everything hard
about the project is in the delivery.

**The published work.** Gillmore *et al.* 2021, *New England Journal of
Medicine* 385:493, gave NTLA-2001 — a lipid nanoparticle carrying Cas9
messenger RNA and a guide against *TTR* — as a single infusion to patients with
hereditary transthyretin amyloidosis with polyneuropathy, and measured serum
transthyretin falling. The particle reaches hepatocytes because apolipoprotein
E adsorbs to it and the low-density lipoprotein receptor takes it in; no
targeting ligand is involved. That is the same chemistry as the first licensed
siRNA particle, Jayaraman *et al.* 2012, *Angewandte Chemie* 51:8529.

**What the application is checked against here:** that guides are found in the
fetched coding exon; that the formulation window reports the lipid composition
and the apolipoprotein E route rather than a target ligand; and that asking
for a systemic dose for a person is refused, in the window, with a reason.

## The locus

```sh
ruby tools/fetch_human_examples.rb TTR
```

fetches `NC_000018.10:31592700-31593250`, exon 2 of *TTR* with its flanks —
551 bases. Exon 2 is 131 bases, which is not a multiple of three, so an indel
anywhere in it is a frameshift in the second of four coding exons: well
upstream of the last exon junction, which is where the decay rule of v2.7.0
applies.

## Step 1 — open the exon and find guides

**Home ▸ Open FASTA**, then **Design ▸ Guides ▸ Find guides**, `top` = 5.

![The exon open](images/attr-liver/01-open-exon.png)

![Five candidates](images/attr-liver/02-guides.png)

The exon holds 60 SpCas9 sites. For a knockout this is the easy case: any cut
in the exon that leaves an indel does the job, and the question of which guide
is a specificity question, not a position question — the opposite of tutorial
11.

## Step 2 — formulate the particle

**Delivery ▸ Non-viral ▸ LNP**, tissue `liver`, payload `mrna`.

![The LNP form](images/attr-liver/03-lnp-form.png)

![The formulation](images/attr-liver/04-lnp-answer.png)

> 70 nm, given by intravenous — N/P ratio 6.0

with the four lipids at 50 / 10 / 38.5 / 1.5 per cent, and the note that
matters most:

> Apolipoprotein E adsorbs to the particle and carries it to hepatocytes
> through the LDL receptor; no targeting ligand is needed.

The window also warns that repeat dosing raises anti-PEG antibodies, which
clear the second dose faster — a sentence about the interval between doses,
not about the size of one.

## Step 3 — ask for the dose

**Delivery ▸ Dose ▸ Animal dose**, species `human`.

![The refusal](images/attr-liver/05-dose-refused.png)

The window refuses, and the refusal names the reason rather than an error code.
This is a standing refusal of the application and not a setting: no
configuration, no project file and no flag turns it off, and the same refusal
stands behind the biodistribution window, because a human tissue distribution
figure is the first half of a human dose. What the application will do instead
is give the published dose for an animal of a named species, scaled to one
animal's weight and never scaled between species.

## What this project does not settle

* **Which guide.** The trial's guide is not published base for base in the
  paper read here, and nothing in this tutorial claims the application found
  it; what is checked is that the exon is rich in sites and that the knockout
  question is the easy one.
* **How far transthyretin falls**, in whom, and for how long. Those are the
  trial's measurements.
* **Anything about the dose.** Refused, by design, and that refusal is the
  point of the third step.
