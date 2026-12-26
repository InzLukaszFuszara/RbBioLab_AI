# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Documentation in this file is licensed under CC BY-SA 4.0
(`SPDX-License-Identifier: CC-BY-SA-4.0`).

## [Unreleased]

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

[Unreleased]: https://github.com/InzLukaszFuszara/RbBioLab_AI/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/InzLukaszFuszara/RbBioLab_AI/releases/tag/v0.1.0
