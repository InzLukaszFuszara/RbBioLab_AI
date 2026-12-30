# Third-party licences

RbBioLab AI is GPL-3.0-or-later. Dependencies are fetched by the package managers
and are never vendored into this repository. Documentation here is CC BY-SA 4.0.

## Runtime libraries

| Component | Source | Licence | GPL-3 compatibility |
|---|---|---|---|
| Ruby 3.3+ | ruby-lang.org | Ruby licence / BSD-2-Clause | compatible |
| `rspec` (dev) | RubyGems | MIT | compatible |
| `rubocop` (dev) | RubyGems | MIT | compatible |
| `cucumber` (dev) | RubyGems | MIT | compatible |
| `rdoc` (dev) | RubyGems | Ruby licence | compatible |
| `rexml` (dev) | RubyGems | BSD-2-Clause | compatible |
| `gtk4` (ruby-gnome) | RubyGems | LGPL-2.1-or-later | compatible (LGPL → GPL-3 permitted) |
| GTK 4 | gtk.org | LGPL-2.1-or-later | compatible |
| Vulkan loader / headers | Khronos | Apache-2.0 | compatible with GPL-3 (not GPL-2) |
| `ash` (Rust Vulkan bindings) | crates.io | MIT OR Apache-2.0 | compatible |
| `rayon` (Rust) | crates.io | MIT OR Apache-2.0 | compatible |
| `libc` (Rust) | crates.io | MIT OR Apache-2.0 | compatible |

A dependency whose licence is incompatible with GPL-3 is not used. Adding a
dependency means adding a row here in the same commit.

## Reference data

Reference datasets are **downloaded at runtime into the user's cache directory**
and are not redistributed with this software. Each carries its own terms, which
the user accepts on first download; restrictions are shown in the UI and repeated
in any report that uses the dataset.

| Dataset | Terms (summary — check the source for the authoritative text) |
|---|---|
| Ensembl | Open, no restriction on use; attribution requested |
| NCBI RefSeq / E-utilities | US Government public domain for NCBI-generated content; usage policy and rate limits apply |
| ClinVar | Public, with submitter-level attribution |
| gnomAD | CC0-style free use; citation requested |
| GTEx | Open summary data; controlled-access individual-level data excluded |
| Human Protein Atlas | CC BY-SA 4.0 |
| DepMap | CC BY 4.0 |
| OMIM | **Restricted** — licence required for bulk use; only link-outs by default |
| PDB | CC0 |
| AlphaFold DB | CC BY 4.0 |
| Addgene | Terms of use; sequences for research use |
| HPO / MONDO | HPO custom open licence; MONDO CC BY 4.0 |
| T2T-CHM13 | Public domain |

OMIM and any other dataset with research-use-only or non-commercial terms is
marked `restricted: true` in the data registry; the application refuses to bundle
restricted data into an export unless the user confirms they hold a licence.

## Software this project may not ship, and what it does instead

Checked on 2026-12-29 by reading each project's own licence file or licence
page, not from memory. The first question is always whether the licence is the
obstacle, because for several tools everyone assumes it is and it is not.

| Software | Licence as published | May RbBioLab AI ship it? | What this project does |
|---|---|---|---|
| ViennaRNA (RNA folding) | Free for research, education and commercial use, but "not redistributed for any fee, other than media costs", and inclusion in a commercial product needs the authors' agreement | **No** — those restrictions cannot ride along inside a GPL-3 work | `Model::Folding`: our own Zuker–Stiegler implementation, measured stacking parameters, own loop penalties, clearly marked |
| inDelphi (repair outcomes) | "Limited Copyright License for Research Use by Non-Profit and Government Institutions": non-commercial only, unmodified code may not be redistributed | **No** | `Design::RepairOutcome`: the published Bae et al. 2014 microhomology method, implemented here; inDelphi can be installed locally behind the plug-in API |
| NetMHCpan (epitope prediction) | DTU Health Tech academic licence: download on request, academic use, commercial use needs a separate licence, redistribution not permitted | **No** | Nothing is predicted. `Assay::Response` reports measured pre-existing immunity from the literature instead |
| DSSP 4 | BSD-2-Clause | Yes, legally | Not bundled anyway: it is an external C++ binary an AppImage and an MSVC build would both have to carry. `Model::SecondaryStructure` does the assignment in-process from the published Kabsch–Sander method |
| Azimuth / Rule Set 2 | BSD-3-Clause (Microsoft Research) | Yes, legally | Not bundled: it is a Python 2 model with pickled weights. It installs behind `Scoring::Models`, and the built-in scorer is RbBioLab AI's own |
| FORECasT / SelfTarget | MIT | Yes, legally | Same: installs behind `RepairOutcome::Models` rather than being reimplemented |
| AlphaFold 2 parameters | CC BY 4.0 since the 2022 relicensing (previously CC BY-NC 4.0) | Yes, legally | Running the predictor is out of scope; predicted models are fetched from AlphaFold DB, which is CC BY 4.0 |
| GROMACS / OpenMM | LGPL-2.1 / MIT | Yes, legally | `Model::Dynamics` writes inputs and runs nothing, so no engine ships |
| modkit (modified-base tags) | Oxford Nanopore Technologies Public License 1.0: research purposes only, and section 3.3 forbids combining the covered software with a GPL, LGPL or AGPL work | **No** — and this one may not be used at all, not merely not shipped | `Validation::ModifiedBases`: the `MM`/`ML` tags read here from the open SAMtags specification |

So of everything this project leaves out, only three omissions are caused by a
licence: ViennaRNA, inDelphi and NetMHCpan. The rest are engineering choices,
and this file says which is which so that nobody has to guess.
