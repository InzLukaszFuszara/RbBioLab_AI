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
