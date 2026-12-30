<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# Twenty published projects, run through the window

Twenty published genome-editing projects — on diseases of agricultural crops,
of farm animals and of people — each run through RbBioLab AI from the first
button to the last, and each showing a different way of using the application.

They are written against **real loci**, fetched in the run that produced them
by `tools/fetch_crop_examples.rb`, `tools/fetch_livestock_examples.rb` and
`tools/fetch_human_examples.rb` from Ensembl Plants and NCBI and recorded in a
`provenance.json` beside each set. Every screenshot is a frame of a visual
scenario that drove the real GTK window — the buttons were pressed, the fields
typed into, the answers photographed — and every tutorial has Cucumber
scenarios behind it in `features/crop_projects.feature`,
`features/livestock_projects.feature` or `features/human_projects.feature`.

## The crops

| # | Crop and disease | Strategy it shows | Paper |
|---|---|---|---|
| [1](01-rice-bacterial-blight.md) | Rice, bacterial blight | Editing a promoter, not a gene | Oliva 2019, *Nat Biotechnol* 37:1344 |
| [2](02-wheat-powdery-mildew.md) | Wheat, powdery mildew | Specificity in a hexaploid | Wang 2014, *Nat Biotechnol* 32:947 |
| [3](03-tomato-deletion.md) | Tomato, powdery mildew | A deletion between two cuts | Nekrasov 2017, *Sci Rep* 7:482 |
| [4](04-cassava-brown-streak.md) | Cassava, brown streak disease | What a cut actually leaves | Gomez 2019, *Plant Biotechnol J* 17:421 |
| [5](05-banana-endogenous-virus.md) | Banana, streak disease | A target the reference does not contain | Tripathi 2019, *Commun Biol* 2:46 |

## The farm animals

| # | Animal and disease | Strategy it shows | Paper |
|---|---|---|---|
| [6](06-pig-prrs-exon.md) | Pig, PRRS | Removing one exon, keeping the frame | Burkard 2017, *PLoS Pathog* 13:e1006206 |
| [7](07-chicken-leukosis-donor.md) | Chicken, avian leukosis J | A donor that removes one amino acid | Koslová 2020, *PNAS* 117:2108 |
| [8](08-cattle-blad-base-edit.md) | Cattle, BLAD | Base editing, decided by the bystander | Shuster 1992, *PNAS* 89:9225 |
| [9](09-sheep-scrapie-haplotype.md) | Sheep, classical scrapie | Designing against a population | Migliore 2019, *J Vet Diagn Invest* 31:629 |
| [10](10-cattle-cvm-prime-edit.md) | Cattle, complex vertebral malformation | When base editing does not apply | Thomsen 2006, *Genome Res* 16:97 |

## The people

Every one of these ten is **somatic**. The germline refusal of the application
is untouched by all of them, no window in any of them gives a dose for a
person, and no patient's sequence is in this repository: each disease allele is
derived from the public reference assembly by the change its paper reports, and
the derivation is recorded beside the file.

| # | Disease | Strategy it shows | Paper |
|---|---|---|---|
| [11](11-scd-enhancer.md) | Sickle cell disease | Editing an enhancer, not a gene | Canver 2015, *Nature* 527:192 |
| [12](12-scd-makassar.md) | Sickle cell disease | The motif decides which editor | Newby 2021, *Nature* 595:295 |
| [13](13-attr-liver.md) | Transthyretin amyloidosis | A particle, and the refused dose | Gillmore 2021, *NEJM* 385:493 |
| [14](14-lca10-splice.md) | Leber congenital amaurosis 10 | An allele that changes no residue | Maeder 2019, *Nat Med* 25:229 |
| [15](15-dmd-frame.md) | Duchenne muscular dystrophy | Arithmetic as the design decision | Monaco 1988, *Genomics* 2:90 |
| [16](16-hemb-padua.md) | Haemophilia B | Installing a variant, not reverting one | Simioni 2009, *NEJM* 361:1671 |
| [17](17-cf-pegrna.md) | Cystic fibrosis | Prime editing, with no break | Geurts 2021, *Life Sci Alliance* 4:e202000940 |
| [18](18-hd-allele.md) | Huntington disease | A variant used as a switch | Monteys 2017, *Mol Ther* 25:12 |
| [19](19-fh-silence.md) | Familial hypercholesterolaemia | Silencing without cutting | Cappelluti 2024, *Nature* 627:416 |
| [20](20-scidx1-cassette.md) | X-linked SCID | Adding a gene instead of editing | Mamcarz 2019, *NEJM* 380:1525 |

The human tutorials carry the same distinction the farm-animal ones do.
Tutorials 11, 13, 14 and 17 follow work that reached patients or
patient-derived cells; 12 and 19 follow work published in animals or cells and
are run here on the human locus as the application's own design; 15, 16, 18 and
20 work on the genetics of a published therapy whose design detail is the
application's own. Each tutorial says which it is in its own words.

The farm-animal tutorials carry one extra distinction the crop ones do not
need. Tutorials 6 and 7 reproduce projects in which **animals were made and
tested by the authors**; tutorials 8, 9 and 10 work on alleles whose genetics
is published but for which **no edited animal has been reported**, so the
designs there are the application's own and each tutorial says so in its own
words.

## What every one of them ends with

The same four refusals, in the application and in the writing:

* **No field performance, no yield claim and no resistance prediction.** The
  resistance in each paper was measured by its authors in their plants or
  animals. Nothing here predicts it.
* **No welfare assessment and no claim about what may be done with an animal.**
  The founder plan lists what is owed scientifically before a founder is a line,
  and nothing else.
* **No assurance that a line is safe to release.** That is a regulator's
  decision in a jurisdiction, and this application files nothing with anyone.
* **No efficiency and no rate.** A spacer that matches is a site that can be
  cut, not a site that was.
* **No clinical claim, no eligibility rule and no construct called safe for a
  patient.** The human tutorials add nothing to that list: they take it as it
  stands.
* **Nothing was written from memory.** Every sequence came from a named source
  in the run that produced the file, and the element and guide sequences the
  windows work on are the ones the user supplies from the paper.

## Running them yourself

```sh
bundle install
ruby tools/fetch_crop_examples.rb          # the crop loci, from Ensembl Plants and NCBI
ruby tools/fetch_livestock_examples.rb     # the farm loci, from NCBI
bundle exec cucumber features/crop_projects.feature features/livestock_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=crop-rice-promoter
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=stock-sheep-haplotype
bundle exec rbbiolab gui                   # and press the buttons yourself
```
