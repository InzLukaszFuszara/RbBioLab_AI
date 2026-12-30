<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
# Five crop projects, run through the window

Five published genome-editing projects on diseases of agricultural crops, each
run through RbBioLab AI from the first button to the last, and each showing a
different way of using the application.

They are written against **real loci**, fetched in the run that produced them
by `tools/fetch_crop_examples.rb` from Ensembl Plants and NCBI and recorded in
`examples/crops/provenance.json`. Every screenshot is a frame of a visual
scenario that drove the real GTK window — the buttons were pressed, the fields
typed into, the answers photographed — and every tutorial has Cucumber
scenarios behind it in `features/crop_projects.feature`.

| # | Crop and disease | Strategy it shows | Paper |
|---|---|---|---|
| [1](01-rice-bacterial-blight.md) | Rice, bacterial blight | Editing a promoter, not a gene | Oliva 2019, *Nat Biotechnol* 37:1344 |
| [2](02-wheat-powdery-mildew.md) | Wheat, powdery mildew | Specificity in a hexaploid | Wang 2014, *Nat Biotechnol* 32:947 |
| [3](03-tomato-deletion.md) | Tomato, powdery mildew | A deletion between two cuts | Nekrasov 2017, *Sci Rep* 7:482 |
| [4](04-cassava-brown-streak.md) | Cassava, brown streak disease | What a cut actually leaves | Gomez 2019, *Plant Biotechnol J* 17:421 |
| [5](05-banana-endogenous-virus.md) | Banana, streak disease | A target the reference does not contain | Tripathi 2019, *Commun Biol* 2:46 |

## What every one of them ends with

The same four refusals, in the application and in the writing:

* **No field performance and no yield claim.** The resistance in each paper was
  measured by its authors in their conditions. Nothing here predicts it.
* **No assurance that a line is safe to release.** That is a regulator's
  decision in a jurisdiction, and this application files nothing with anyone.
* **No efficiency and no rate.** A spacer that matches is a site that can be
  cut, not a site that was.
* **Nothing was written from memory.** Every sequence came from a named source
  in the run that produced the file, and the element and guide sequences the
  windows work on are the ones the user supplies from the paper.

## Running them yourself

```sh
bundle install
ruby tools/fetch_crop_examples.rb          # the loci, from Ensembl Plants and NCBI
bundle exec cucumber features/crop_projects.feature
xvfb-run -a --server-args="-screen 0 1280x800x24" \
  bundle exec rake visual SCENARIO=crop-rice-promoter
bundle exec rbbiolab gui                   # and press the buttons yourself
```
