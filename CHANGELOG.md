# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Documentation in this file is licensed under CC BY-SA 4.0
(`SPDX-License-Identifier: CC-BY-SA-4.0`).

## [Unreleased]

## [0.3.0] - 2026-12-26

Target selection: what the variant does, which cells are edited, and which kind
of edit treats it — decided and explained before any guide is designed.

### Added

* **Disease-mechanism classifier** — `Design::Mechanism.classify` reads the
  variant consequence, the inheritance pattern, the zygosity and any functional
  evidence, and reports loss of function, gain of function, a dominant negative,
  or `uncertain`. A dominant missense variant returns `uncertain` with the assay
  to run, because a confident wrong mechanism sends the user to the bench with
  the wrong construct.
* **Target model** — `Design::Target` declares eight cell types (HSPC, T cell,
  iPSC, hepatocyte, CNS neuron, RPE, airway epithelium, skeletal muscle) with
  tissue, ex vivo or in vivo mode, cell cycle, HDR competence, delivery formats
  and the share of the population that has to carry the edit.
  `Target.somatic_sufficiency` says whether a somatic edit can be enough here.
* **Strategy planner** — `Design::Strategy.plan` ranks nine strategies against
  the mechanism and the target cells, dropping homology-directed repair where
  the cells cannot perform it, cautioning when an allele-specific plan has no
  difference to aim at, and planning for both mechanisms while the mechanism is
  uncertain. Every candidate carries its risks and the version that designs it.
* **Wizard** — `Gui::Wizard` declares the steps as data, like the ribbon, and
  `MainWindow#show_wizard` builds the panel: numbered steps, the ranked
  strategies and a rationale panel. The ribbon's Home tab gained a Target group
  (Target cells, Mechanism, Strategy) and its Wizard command is now live.
* **Vulkan device selection** — `Render::Device` enumerates and selects physical
  devices through the installed Vulkan loader with Fiddle: no binding gem, no
  build step, and enumeration never creates a logical device.
  `RbBioLab.capabilities` and `rbbiolab capabilities` report what was found.
* **`rbbiolab strategy`** — the whole plan on the command line, as a table with
  its rationale or as JSON, with `--consequence`, `--inheritance`, `--zygosity`,
  `--cell-type`, `--evidence`, `--last-exon` and `--not-cell-autonomous`.
* **`wizard-strategy` visual scenario** — opens the wizard, walks steps 1 and 2
  and photographs each; it caught a column-alignment defect in the strategy
  table, which is fixed.

### Changed

* `Render::Vulkan#device` now reports the real device, its kind and its API
  version, and states in `drawn_by` that the CPU rasteriser drew the frame. The
  instanced GPU pipeline moves to v0.3.1; the roadmap says so rather than
  implying this version draws on the GPU.
* The renderer accepts `RBBIOLAB_VK_DEVICE` to prefer a device by name.

## [0.2.0] - 2026-12-26

Reference data with an offline cache, the patient-variant overlay, the ribbon,
and visual tests that drive a real GTK4 window.

### Added

* **Reference-data sources** — `Data::Source` registry: base URL, licence,
  attribution line, rate limit and a `restricted` flag for terms such as OMIM's.
  Nothing is redistributed; data is fetched into the user's cache under its own
  licence and every report can credit it.
* **Offline cache** — `Data::Cache` with time-to-live, atomic writes and
  metadata. `RBBIOLAB_OFFLINE=1` refuses a cache miss by name instead of going
  to the network, so a run without a network says exactly what it is missing.
* **REST clients** — `Data::Ensembl`, `Data::NCBI` and `Data::UniProt`:
  cache-first, rate-limited per source, with an injectable transport so the
  suite tests them with no network. `Ensembl#sequence_region` returns a Sequence
  carrying its genomic offset.
* **Assembly registry** — GRCh38 and T2T-CHM13 with chromosome lengths and name
  resolution across `chr11`, `11` and RefSeq accessions; an unknown name is
  refused rather than silently matching nothing.
* **Annotation and variant formats** — GFF3 reader (genes, transcripts, exons,
  CDS, UTRs, regulatory elements) and VCF reader (genotypes, zygosity, allele
  frequencies), both converting to 0-based half-open coordinates.
* **Patient-variant overlay** — `Design::VariantOverlay` and
  `GuideFinder#apply_variants`: a variant in the PAM or the seed region, or any
  variant that changes the length of the site, invalidates a candidate; a
  PAM-distal variant marks it altered. Invalidated candidates are reported and
  ranked last, never dropped, and heterozygous hits are flagged as
  allele-specific opportunities. `Guide#pam_range` and `Guide#seed_range` give
  the coordinates it compares against.
* **Ribbon** — the application's only top-level menu, replacing the menu bar.
  `Gui::Ribbon` declares eight tabs and their command groups as data, and the
  GTK4 window is built from that declaration; commands belonging to later
  versions are shown disabled rather than hidden.
* **Window** — `Gui::MainWindow` holds the window contents (dashboard, numbered
  sequence listing, sortable candidate table with a patient-status column,
  off-target panel with mismatch positions, germline refusal panel) and works
  without an application lifecycle, so a harness can open and drive it.
* **Genome browser scene** — `Render::GenomeTracks` draws annotations,
  candidates coloured by patient status, and patient variants in one view.
* **Visual testing against a real window** — `Visual::GuiHarness` opens a GTK4
  window, performs the unit operations and photographs the display after each,
  adding an automatic ERROR finding for a blank frame or a failed capture. Nine
  scenarios: `app-startup`, `ribbon-tabs`, `project-dashboard`,
  `sequence-view-scroll`, `guide-table-sorting`, `offtarget-mismatch-view`,
  `germline-block-dialog`, `vulkan-track-render` and `genome-track-render`.
* **Command line** — `rbbiolab cache`, and `--variants`, `--chromosome`,
  `--sample`, `--assembly` and `--offline` on the existing commands; the
  candidate table gains a patient column and lists the reasons a candidate was
  invalidated.

### Changed

* Germline refusals are worded for people: the reason now names the wording that
  triggered it ("the design description mentions heritable, which is germline
  editing") instead of printing the regular expression that matched — a defect
  the new `germline-block-dialog` visual scenario made visible.
* Vulkan device selection moves to v0.3; v0.2 still renders through the
  deterministic CPU rasteriser, and the visual report says so in a WARNING.

## [0.1.0] - 2026-12-26

First foundation release: the architecture, the documentation set, and a working
guide designer with a safety gate.

### Added

* **Documentation** — `KNOWLEDGE.md` (project rules and a function reference for
  every roadmap and visual-test function), `ROADMAP.md` (v0.1 → v1.0),
  `VISUAL.md` (visual-test rules), `README.md`, this changelog, GPL-3.0 and
  CC BY-SA 4.0 licence texts and `THIRD_PARTY_LICENSES.md`.
* **Sequence core** — `RbBioLab::Sequence` with alphabet validation, reverse
  complement, GC content, melting temperature and coordinate-preserving slices.
* **Formats** — FASTA reader and writer; minimal GenBank reader (LOCUS, FEATURES,
  ORIGIN).
* **Nuclease registry** — SpCas9, SpCas9-VQR, SpCas9-VRER, SpRY, SaCas9, Cas12a,
  eSpCas9 1.1 and HiFi Cas9 with PAM grammar, spacer length, cut offset and end
  chemistry.
* **Guide design** — `GuideFinder` (both-strand PAM scan, spacer extraction,
  0-based half-open coordinates), heuristic on-target score, CFD-style
  mismatch off-target score, and a mismatch-tolerant off-target scan.
* **Native extension** — Rust `cdylib` with a flat C ABI: reverse complement, PAM
  scan and a multi-threaded off-target scan, loaded through `Fiddle`, with a
  pure-Ruby fallback for every kernel and a shared test suite over both.
* **Safety gate** — germline editing refused unconditionally in the domain layer,
  sensitive-gene flagging, BSL classification, append-only audit trail and the
  research-use-only statement on every report and window.
* **Project model** — project → construct → experiment → data → conclusion graph
  with versioned JSON persistence.
* **GUI** — GTK4 application shell, project dashboard, sequence view, sortable
  guide table and off-target view; required lazily, so the library, the CLI and
  the test suite run with no GTK4 installed.
* **Rendering** — track scene model behind `RbBioLab::Render::Vulkan` with a
  deterministic CPU rasteriser and a dependency-free PNG encoder, so visual
  tests capture frames headlessly on a machine with no GPU and no display
  server. Vulkan device selection and the instanced GPU pipeline are v0.2.
* **Visual testing** — `Visual::Reporter` writing numbered PNG sequences,
  `sequence.json` and `report.md` with INFO / WARNING / ERROR findings as
  specified in `VISUAL.md`.
* **CLI** — `bin/rbbiolab` with `guides`, `offtargets`, `safety`, `capabilities`
  and `version` commands.
* **Quality** — RSpec unit tests, RuboCop and Clippy configuration, Cucumber
  feature suite, RDoc task, GitHub Actions CI.
* **Packaging** — AppImage build script (Linux x86_64) and MSVC build script
  (Windows x86_64).

[Unreleased]: https://github.com/InzLukaszFuszara/RbBioLab_AI/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/InzLukaszFuszara/RbBioLab_AI/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/InzLukaszFuszara/RbBioLab_AI/releases/tag/v0.1.0
