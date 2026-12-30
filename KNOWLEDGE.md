# KNOWLEDGE.md — project rules and function reference

The single source of truth for how RbBioLab AI is built. It records the rules the
project follows and describes every function named in [ROADMAP.md](ROADMAP.md)
and [VISUAL.md](VISUAL.md).

---

## Part I — Project rules

### 1. Language and documentation

* Everything inside the project is written in **English**: code, identifiers,
  comments, documentation, commit messages, issue text, UI strings.
* Public API is documented with **RDoc**. Every public class, module and method
  carries a description, `:call-seq:` where the signature is not obvious,
  parameter and return documentation, and at least one example for anything a user
  calls directly. `rake rdoc` must produce no warnings.
* The five maintained documents are **KNOWLEDGE.md** (this file), **ROADMAP.md**,
  **VISUAL.md**, **CHANGELOG.md** and **README.md**. A change that adds or alters
  a function updates the roadmap entry and the function description here in the
  same commit.
* CHANGELOG follows *Keep a Changelog* with Semantic Versioning.

### 2. Technology rules

* The **main program is Ruby** (3.3+). Domain logic, workflow, persistence, CLI
  and GUI orchestration live in Ruby.
* **Rust** holds the compute kernels only: scans, alignment, scoring inner loops,
  and the Vulkan renderer. It is built as a `cdylib` with a flat C ABI and loaded
  through Ruby's `Fiddle`, so no Ruby C-extension build is required at install
  time.
* **Every native function has a pure-Ruby fallback** with identical semantics.
  The pair is covered by the same unit tests, run against both implementations.
* The **GUI is GTK4** through the `gtk4` gem. No GUI logic in the domain layer;
  the GUI calls the domain layer and never the other way round.
* **The menu is a ribbon.** RbBioLab AI has no menu bar: every command lives in
  a ribbon of tabs, each tab holding labelled groups of buttons. The workflow is
  wide — reference data, target, design, donors, cloning, delivery, validation,
  notebook, safety — and the ribbon keeps the commands of the current step in
  front of the user instead of nesting them in menus. The layout is declared as
  **data** in `Gui::Ribbon`, so one declaration drives the widgets, the
  shortcuts, the wizard and the tests. A command belonging to a later version is
  shown **disabled, not hidden**, so the shape of the workflow stays visible.
  A new feature adds its command to a ribbon group in the same commit.
* **A ribbon button must be connected, and every press must answer** [v1.1.0].
  Every command in `Ribbon::TABS` has an entry in `Gui::Commands`: either it
  runs with what the application already has, or it says what it needs and
  names the command line that does that work today. Each press writes on the
  status line, so no press is silent. The `ribbon-commands` visual scenario
  presses every button through the widget's own `clicked` signal — checking
  that a button was *drawn* is what let 79 dead buttons ship in 1.0.x.
* **A command no test runs is a command that ships broken.** `rbbiolab gui`
  was the only command the suites never ran — every other path builds the
  window through `Gui::MainWindow` — and 1.3.0 shipped with a
  `require_relative` naming a file that does not exist.
  `spec/rbbiolab/requires_spec.rb` now reads every `require_relative` and
  every `require "rbbiolab/…"` in the tree and checks the file is there, and
  `packaging/smoke.sh` starts the launcher as well as `capabilities`. A
  LoadError naming one of RbBioLab's own files is reported as a packaging
  fault, never as a missing gem.
* **Rendering is Vulkan.** Devices are enumerated and selected through the
  installed Vulkan loader from Ruby with `Fiddle` (`Render::Device`), so no Vulkan
  binding gem and no build step are needed to find out what the machine has. The
  renderer is headless-capable so that visual tests run without a display server,
  and the deterministic CPU rasteriser stays as the fallback and as the reference
  the visual baselines are compared against. **A report never says a GPU drew a
  frame the CPU rasteriser drew**: `Render::Vulkan#device` states both the device
  selected and what actually drew.

### 3. Testing rules

* **Unit tests (RSpec)** and **linters (RuboCop for Ruby, Clippy + rustfmt for
  Rust)** run **once per function increment** — that is, once per added or changed
  function, not once per file and not once per commit batch. The increment is not
  finished until both are green.
* **Behavioural tests** are written in **Gherkin** and executed with **Cucumber**.
  Every user-visible capability has a scenario in `features/`. Scenarios are
  written from the user's point of view and name no implementation detail.
* **Visual tests** follow [VISUAL.md](VISUAL.md). GUI scenarios drive a real
  GTK4 window and photograph it; a scenario that cannot open a window is
  reported as skipped, never as passed.
* A failing run is re-run narrowly: only the failing examples, until they pass.
* Scientific functions are tested against published, cited reference cases; the
  citation goes in the spec file.

### 4. Licensing rules

* **Code: GPL-3.0-or-later.** Every source file carries an SPDX header
  `SPDX-License-Identifier: GPL-3.0-or-later`.
* **Documentation and content: CC BY-SA 4.0** (`SPDX-License-Identifier:
  CC-BY-SA-4.0` in the document's front matter or footer).
* Third-party libraries are fetched through the normal package managers
  (`bundler`, `cargo`, system packages) and are **never vendored** into this
  repository. Each dependency is recorded in `THIRD_PARTY_LICENSES.md` with its
  licence and GPL-3 compatibility note. A dependency whose licence is incompatible
  with GPL-3 is not used.
* Reference datasets (Ensembl, RefSeq, ClinVar, gnomAD, GTEx, HPA, DepMap, OMIM,
  PDB, AlphaFold, Addgene) are **downloaded at runtime into the user's cache** and
  not redistributed. Each has a licence record and an attribution string shown in
  the report that uses it. Datasets with research-use-only or non-commercial terms
  are marked and the restriction is surfaced in the UI.

### 5. Safety rules

* The safety module is a **gate inside the workflow**: a design cannot advance to
  construct design, delivery planning or export without passing it.
* **Germline (heritable) editing is a hard conceptual block.** A target context of
  zygote, embryo, gamete, germ cell, or any design declared heritable is refused;
  the refusal cannot be overridden by configuration, CLI flag, or project file.
  It is refused in the domain layer, so the CLI, the GUI and the API all refuse it.
* Enhancement and heritable-trait gene lists are curated; a hit flags the design
  for oversight and records the flag in the audit trail.
* Every report, export and GUI window carries the research-use-only statement.
* Genetic data is treated as GDPR special-category data: patient variant files
  stay in the local project store, are never sent to a network service, and are
  excluded from crash reports and telemetry.

### 6. Release rules

* The release is an **AppImage** (Linux x86_64) and nothing else [v1.2.1]. It
  carries its own Ruby interpreter, its standard library, the GUI gems, the
  native library and the GTK4 libraries, and its launcher runs the bundled
  interpreter by its path — **never `exec ruby`** [v1.0.2]: a host with no Ruby
  is the normal case, not the exception. The Windows installer was withdrawn in
  v1.2.1; the code still runs on Windows from a source checkout, but no package
  is built, signed or promised for it. The graphics stack (glibc, Mesa, libGL, Vulkan ICDs, X11,
  Wayland) stays the host's, because bundling a driver breaks rendering on a
  newer machine.
* `packaging/smoke.sh` runs the staged tree with no interpreter on `PATH` and
  with the build machine's own interpreter hidden in a private mount namespace
  [v1.0.3], in CI and before a release is published. Both halves matter: a Ruby
  built without `--enable-load-relative` looks for its standard library under
  the prefix it was built in, so without hiding that prefix the test passes on
  the build machine and the image still fails everywhere else. A packaging bug
  of this kind is invisible to every unit test in the project.
* **Every launcher names the bundled standard library on `RUBYLIB`** — the
  interpreter cannot be trusted to find it from its own location.
* A release is cut only when unit tests, linters, Cucumber and the mandatory
  visual scenarios are green on both platforms, and CHANGELOG has a dated entry.
* Project files carry a schema version and an upgrade path.
* **A release is built by CI from a tag, not on a laptop** [v1.0.1]. The tag has
  to match `lib/rbbiolab/version.rb` or the run fails. The workflow builds both
  artefacts, checks the Linux build twice over for reproducibility, and leaves a
  **draft** release; a person publishes it.
* **Signing is never faked.** A key comes from the repository's secrets, and a
  build without one says it is unsigned in the job summary and in the release
  notes. The AppImage script verifies the signature it just wrote. The secrets
  and settings only the owner can add are listed in `RELEASING.md`.

### 7. Code rules

* Immutable value objects for biological entities (`Sequence`, `Guide`,
  `OffTarget`); mutable state only in project, GUI and cache layers.
* Coordinates are **0-based, half-open** internally and rendered 1-based inclusive;
  every function that takes or returns coordinates says which.
* Strand is `:plus` / `:minus`, never `+1`/`-1`.
* No network access in the domain layer: data arrives through the cache layer.
* Errors are typed (`RbBioLab::Error` subclasses); the GUI never shows a raw backtrace.

---

## Part II — Function reference

Descriptions of the functions named in ROADMAP.md. A function is listed here
before it is implemented; the roadmap version in brackets says when it lands.

### Domain 1 — Reference data and knowledge base

* `Assembly.registry` **[v0.2]** — known assemblies (GRCh38, T2T-CHM13) with
  chromosome names, lengths and alias maps; resolves a user's chromosome spelling.
* `Data::Source.registry` **[v0.2]** — every external dataset with its base URL,
  licence, attribution line, rate limit and `restricted` flag. `Source#attribution`
  is what a report prints to credit the data it used.
* `Data::Cache#fetch(source, key)` **[v0.2]** — on-disk cache keyed by source and
  key; returns cached bytes, calls the fetcher on a miss, writes atomically with
  metadata, and in offline mode refuses the miss **by name** rather than reaching
  for the network. `#attributions` lists what the local data must credit.
* `Data::Ensembl`, `Data::NCBI`, `Data::UniProt` **[v0.2]** — cache-first REST
  clients; the only network callers in the project. The transport is injectable,
  so the suite exercises them with no network. `Ensembl#sequence_region` returns a
  Sequence carrying its genomic offset, which is what lets a variant overlay line
  up with the reference.
* `IO::Gff3.read(path)` **[v0.2]** — genes, transcripts, exons, CDS, UTRs and
  regulatory elements, converted from 1-based inclusive to 0-based half-open.
* `IO::Vcf.read(path)` **[v0.2]** — patient variants with genotypes, zygosity and
  allele frequencies; used by `GuideFinder#apply_variants`.
* `Data::Assembly[name]` **[v0.2]** — GRCh38 and T2T-CHM13 with chromosome lengths
  and `#resolve`, which maps `chr11`, `11` and `NC_000011` onto one canonical name
  and refuses a name that belongs to no chromosome, instead of matching nothing.
* `Annotation.expression(gene)` / `.essentiality(gene)` **[v0.2]** — GTEx and HPA
  tissue expression; DepMap essentiality, used to warn when a knockout target is
  pan-essential.
* `Variant.pathogenicity(id)` **[v0.2]** — ClinVar significance, gnomAD allele
  frequency (population-stratified, the figure that decides whether a patient's
  own variant invalidates a guide), OMIM and HPO/MONDO disease terms.

### Domain 2 — Target selection

* `Design::Mechanism.classify(gene:, consequence:, inheritance:, …)` **[v0.3]** —
  loss of function, gain of function, dominant negative, or `:uncertain`, from the
  variant consequence, the inheritance pattern, the zygosity, whether a truncating
  variant escapes nonsense-mediated decay, and any functional evidence supplied,
  which outranks the heuristics. Returns a `Finding` carrying the rationale and the
  next steps. **It reports `:uncertain` rather than guessing**: a dominant missense
  variant can act three ways and the variant alone does not say which.
* `Design::Mechanism.phrase(consequence)` **[v0.3]** — the consequence with its
  article, so a rationale reads as English.
* `Design::Target.context(cell_type)` **[v0.3]** — the target context: tissue,
  `:ex_vivo` or `:in_vivo`, cell cycle, HDR competence, the delivery formats that
  reach these cells, and the share of the population that must carry the edit.
  A germline cell type is refused here by the safety gate, not reported as unknown.
* `Design::Target.somatic_sufficiency(context, cell_autonomous:)` **[v0.3]** —
  whether somatic editing can achieve the therapeutic goal here. A negative answer
  never unlocks germline work; it ends the design or sends it to another target.
* `Design::Strategy.plan(gene:, consequence:, cell_type:, …)` **[v0.3]** — the whole
  plan: mechanism, target, ranked strategies, somatic sufficiency and the safety
  verdict. The gate runs **before** any strategy is produced.
* `Design::Strategy::CATALOGUE` **[v0.3]** — the strategies as data: point
  correction, exon skipping, gene addition, upregulation, regulatory edit,
  allele-specific knockout, silencing, knockout, RNA targeting. Each declares the
  mechanisms it treats, the chemistries that carry it out, what it requires, its
  risks and the version that designs it.
* `Design::Strategy.rank(finding, context, allele_difference)` **[v0.3]** — scores
  each strategy against the mechanism and the cells, drops homology-directed repair
  where the cells cannot perform it, and attaches a caution for every reason the
  strategy may not work here. An uncertain mechanism is planned for both ways.

### Domain 3 — Nuclease and guide design

* `Nuclease.registry` **[v0.1]** — SpCas9 (`NGG`), VQR (`NGA`), VRER (`NGCG`),
  SpRY (near-PAMless), SaCas9 (`NNGRRT`, AAV-sized), Cas12a (`TTTV`, staggered
  cut, multiplexing from one transcript), Cas13 (RNA), high-fidelity variants and
  nickases. Each entry carries PAM grammar, PAM side, spacer length, cut offset,
  end chemistry and a literature reference.
* `GuideFinder#candidates(sequence, nuclease:)` **[v0.1]** — scans both strands for
  PAM matches, extracts spacers, returns `Guide` values with 0-based half-open
  coordinates, strand, PAM, cut site and GC content.
* `Scoring.on_target(guide, model:)` **[v0.1, plug-in in v0.4]** — heuristic composite
  from GC window, homopolymer runs, poly-T terminator and the U6 start preference,
  or any model registered in `Scoring::Models`.
* `Scoring.cfd(guide, offtarget)` **[v0.1]** — CFD-style mismatch penalty,
  position- and substitution-weighted, with a PAM factor.
* `OffTarget.scan(guide, reference, max_mismatches:)` **[v0.1]** — mismatch-tolerant
  search over a reference slice; native kernel when available, identical pure-Ruby
  fallback otherwise. **[v0.4.1]** adds `max_bulge:`, which finds sites that carry an
  extra base or are missing one — invisible to a mismatch-only scan and real
  off-targets — and `OffTarget.scan_file`, which reads a whole FASTA genome in
  overlapping windows so memory stays flat and each hit carries its record.
  `OffTarget.aligned_site` rewrites a bulged site against the guide so it can be
  scored like any other, before the bulge penalty is applied.
* `GuideFinder#apply_variants(guides, variants)` / `Design::VariantOverlay` **[v0.2]**
  — overlays the patient's own variants. A variant in the **PAM** or in the **seed
  region**, and any variant that changes the **length** of the site, invalidates the
  candidate; a PAM-distal variant marks it `altered`. An invalidated candidate is
  **reported as invalidated, never silently dropped**, and a heterozygous hit is
  flagged as an allele-specific opportunity. `Guide#pam_range` and `Guide#seed_range`
  give the coordinates the overlay compares against.
* `Design::BaseEditor.plan(sequence, position:, from:, to:)` **[v0.4]** — every base
  editor whose **editing window**, counted from the PAM-distal end of the protospacer,
  reaches the target base, with the **bystander** bases it would also change. The
  planner works out the strand for itself: a T→C on the plus strand is an adenine
  editor reading the minus strand. A change no editor can make returns **nothing**,
  which is the answer, and the command line sends the user to prime editing.
* `Design::PrimeEditor.design(sequence, edit:)` **[v0.4]** — pegRNAs for a
  substitution, an insertion or a deletion: PBS tuned by the GC content before the
  nick, RT template covering the edit plus homology, the epegRNA 3' motif, and the
  **PE3** nicking guides 40–90 nt away. A nicking guide whose protospacer covers the
  edit is reported as **PE3b** and offered first, because it only matches once the
  edit has been written. The arithmetic is done once, in `PrimeEditor::Frame`, on the
  strand the pegRNA primes from.
* `Design::Modulator.plan(sequence, tss:, effector:)` **[v0.4]** — CRISPRa, CRISPRi
  and epigenome editing: VPR, SAM, KRAB, KRAB-MeCP2, p300, DNMT3A, TET1, each with
  the window and the optimum it works in, measured along the gene's own direction of
  transcription. `tiling_panel` spreads the guides out, because these experiments are
  run as a tiling series and six guides on one spot test one hypothesis.
* `Design::Integrase.plan(sequence, position:, cargo_length:)` **[v0.4]** — the
  PASTE-style two-step protocol: a prime editor writes the attB landing site, then
  Bxb1 or PhiC31 recombines the cargo into it. `pseudo_sites` scans for near-matches
  to attP, because that is where an unwanted cassette ends up.
* `Design::RepairOutcome.predict(sequence, cut_site:)` **[v0.4]** — the repair
  spectrum from the **microhomology score of Bae et al. (2014)** plus the one-base
  blunt insertion, with the **frameshift probability** that decides whether a knockout
  knocks out. Nested repeats describing the same product are counted once, by
  left-normalising the junction as an indel is normalised for a VCF.
* `RepairOutcome::Models` **[v0.4.1]** — the same plug-in registry for repair
  models: a callable takes the sequence and the cut site and returns outcomes with
  their scores, and the frequencies, the frameshift probability and the notes are
  worked out from them. inDelphi and FORECasT are installed this way rather than
  reimplemented here.
* `Scoring::Models` **[v0.4]** — the scoring plug-in registry. A model is anything
  answering `call(guide)` with a number between 0 and 1, registered with the version
  string that goes into every report. This is how a licensed or locally trained model
  (Rule Set 2/3, DeepSpCas9) is used **without this project shipping its weights**;
  the published CFD matrix is passed to `Scoring.cfd` the same way.

### Domain 4 — Donors and repair templates

* `Donor.design(locus, guide:, edit:, format:, cds:, splice_sites:, arm:)` **[v0.5]** —
  a repair template for one edit at one cut site. The format is picked from the
  size of the edit unless the caller names one: `:ssodn`, `:dsdna`, `:plasmid` or
  `:aav`, each with the homology arm length and the synthesis ceiling its
  literature supports. An oligo gets the asymmetric arms of Richardson et al.
  2016 (36 bases PAM-distal, 91 PAM-proximal) and is ordered in the sense that
  anneals to the non-target strand; every other format gets symmetric arms.
* `Donor.substitution` / `.insertion` / `.deletion` **[v0.5]** — the edit to
  install, as a half-open span of the locus and what replaces it.
* `Donor::Blocking` **[v0.5]** — how the repaired allele is kept from being cut
  again: the PAM first, because a changed PAM abolishes binding, and otherwise
  the six PAM-proximal seed bases, which only slow re-cutting and are reported
  as the weaker block they are. Inside a coding sequence only changes that leave
  the protein untouched are offered; an edit that already destroys the site asks
  for no block at all.
* `Donor::Plan#warnings` **[v0.5]** — a frameshift inside the coding sequence, an
  edit within three bases of an exon boundary, a donor past the format's
  synthesis ceiling, arms the locus is too short for, and a GC content that will
  make synthesis hard. A selection cassette is still a v0.5.1 item: the donor
  carries an insert of any sequence, but the cassette library is not written yet.

### Domain 5 — Constructs and in-silico cloning

* `Cloning::Enzyme` **[v0.5]** — 26 restriction enzymes with their cut offsets on
  both strands, end chemistry, and whether they cut outside their site. IUPAC
  codes are matched, so a degenerate recogniser needs no expansion.
* `Cloning::Plasmid` **[v0.5]** — a circular or linear construct. Sites are found
  on both strands and across the origin, which matters for a Type IIS enzyme
  whose site is not palindromic; `#digest` returns fragments with the ends they
  carry, `#orfs` reports the longest frame per stop codon rather than one per
  internal ATG, and `#rotate` moves the origin with the features.
* `Cloning::Elements.annotate` **[v0.5]** — the short, unambiguous signatures a
  construct can be recognised by: T7, SP6 and T3 promoters, the lac operator, M13
  priming sites, loxP and FRT, a Kozak sequence, the polyA signal, the TATA box,
  the U6 transcription start and the sgRNA scaffold. A signature under eight
  bases is marked as one that may be chance. Long elements — a WPRE, an AAV ITR,
  a tissue-specific promoter — are annotated from the GenBank record they came
  with, never guessed from a motif.
* `Cloning::CodonOptimiser.optimise(cds, avoid:, usage:, keep:)` **[v0.5]** — moves
  codons towards human usage, removes named restriction sites, and breaks up
  homopolymer runs. The protein is the invariant: a rewrite that would change it
  is rejected, and a site no synonym can remove is reported rather than left
  silently. `keep:` protects codons a caller chose deliberately.
* `Cloning::Primer` **[v0.5]** — melting temperatures from the unified
  nearest-neighbour model (SantaLucia 1998) with the salt correction, and primer
  pairs for `:pcr`, `:qpcr`, `:sanger` and `:ngs`, each with its own length,
  temperature and product window. Each primer is picked from the 40 bases either
  side of its ideal start, because moving a primer a little is what turns a poor
  one into a good one.
* `Cloning::Assembly.restriction` / `.golden_gate` / `.gibson` **[v0.5]** — virtual
  cloning on the real sequences. Junctions are checked end by end; a fragment
  whose ends only match the other way round is flipped, and the flip uses the
  bottom strand, because the two strands' ends sit four bases apart and ignoring
  that loses the overhang. An assembly that cannot work returns no product and
  says why.
* `IO::Genbank.dump` / `IO::Sbol.dump` / `IO::OrderSheet.dump` **[v0.5]** — export
  as a GenBank flat file that reads back unchanged, as SBOL 3 with Sequence
  Ontology roles where the mapping is unambiguous, and as the synthesis order
  sheet a vendor is sent. Nothing is uploaded: the sheet is written to the
  project store and the person sends it.
* `Render::PlasmidMap` **[v0.5]** — the construct drawn as tracks: origin,
  features, reading frames, restriction sites and the GC-rich stretches, cut at
  the origin. `#circular` **[v0.5.1]** draws the ring a plasmid map usually is,
  read clockwise from twelve o'clock, which `Scene#ring` and the arc rasteriser
  behind it make possible.
* `Cloning::Structure.assess` **[v0.5.1]** — what will make a sequence hard to
  synthesise: hairpins (the loop is anchored and the stem grown outwards, so each
  is reported once at its longest), maximal direct repeats, GC windows and
  homopolymer runs, scored easy, moderate or hard. An inverted repeat is a
  hairpin and is reported there, with the loop that decides whether it forms.
  On the command line it is `rbbiolab synthesis` **[v1.1.1]**: it was `structure`
  until then, where `Model`'s own `structure` command shadowed it and made it
  unreachable.
  This is a sequence-level check; it computes no free energy, because that needs
  a folding model RbBioLab AI does not have.
* `Cloning::Parts` **[v0.5.1]** — the catalogue of construct parts: what each is,
  how long it should be, where it comes from and what its licence says. **No part
  sequence ships with RbBioLab AI**: a promoter written from memory would look
  right and be wrong, so the bases come from the user's own file and a sequence
  of the wrong length is refused as a different part. `Parts.attribution` gives
  the lines that go out with a construct.
* `Cloning::Cassette.build` / `.selection` **[v0.5.1]** — a cassette planned from
  the catalogue alone: layout, size, which payload it fits (an AAV budget counts
  both ITRs and both homology arms), the linker a marker needs after a coding
  sequence, and what it will cost to synthesise once assembled.

### Domain 6 — Delivery

* `Delivery::Payload.build(format)` **[v0.6]** — what the editor is made of: an
  RNP, mRNA + sgRNA, or a plasmid. The answer carries how fast the format acts,
  how long it lasts and what that costs, because the cost of a long-lived editor
  is more off-target editing, not a slower experiment. The guide chemistry that
  made synthetic guides work in primary cells (2′-O-methyl and phosphorothioate
  at both ends, Hendel et al. 2015) is attached to the formats that use a
  synthetic guide and left off the ones that transcribe their own.
* `Delivery::Aav.plan(cargo, tissue:)` **[v0.6]** — serotype tropism and route,
  the packaging limit worked out as 4,700 bases less both ITRs, and the strategy
  that follows: one vector, split inteins, or a refusal. An oversized genome is
  packaged truncated rather than failing, which is why the plan says how many
  bases over the limit the cargo is instead of rounding it off. Seroprevalence
  per serotype is stated, because pre-existing antibodies decide who can be
  dosed at all.
* `Delivery::Lnp.compose(target)` **[v0.6]** — the four-lipid composition
  (ionisable / helper / cholesterol / PEG, 50 / 10 / 38.5 / 1.5), N/P ratio,
  particle size and route per target. The composition is kept at a hundred per
  cent when the PEG fraction changes, and a non-hepatic target is told plainly
  that a fifth charged lipid, not a plan, is what moves a particle off the
  liver: apolipoprotein E adsorbs to the standard particle and carries it to
  hepatocytes whatever the target says.
* `Delivery::Gold.compose(tissue, donor:)` **[v0.9.1]** — the CRISPR-Gold
  particle (Lee et al. 2017, Nat Biomed Eng 1:889): a 15 nm gold core,
  thiol-linked DNA, the donor hybridised to it, the Cas9 RNP, a silicate shell
  and the PAsp(DET) polymer that breaks the endosome. Editor and repair
  template arrive on one particle, which is what gives HDR in tissue. The
  formulation carries no viral genome and no GMO (`viral?`, `gmo?`), and the
  published limits travel with it: the particle goes only where it is
  injected, the rates are mouse rates, no human study is published, and the
  polymer is what limits the dose. A tissue with no study is marked plausible
  and unproven rather than offered as a route.
* `Delivery::Gold.animal_dose(species, weight_kg:)` **[v0.9.1]** — the 6 mg/kg
  Cas9 the founding study injected, scaled to one animal. Refuses a person,
  and refuses a species no CRISPR-Gold study has dosed rather than scaling
  between species.
* `Delivery::Integrating.assess(vector, cell_type:)` **[v0.6]** — lentivirus,
  gammaretrovirus, transposon or integrase: where each inserts, what the
  clinical history showed, and the monitoring that history made standard
  (vector copy number, insertion-site profile, clonal abundance, 15-year
  follow-up). The tier rises in a cell that renews itself, and at the top tier
  the assessment names a non-integrating route rather than only warning.
* `Delivery::Dose.electroporation(cell_type, cells:)` **[v0.6]** — protein and
  guide per million cells for five cell types, from published protocols, with
  the programme, the cuvette volume and the viability each figure was measured
  with. The safety gate runs before any figure is returned.
* `Delivery::Dose.systemic` **[v0.6]** — **always refuses.** A systemic dose for
  a person is a clinical decision with a regulatory file behind it; a number
  here would be used, and that is the harm.
* `Delivery::Animal.vector_dose(species, vector:)` **[v0.6]** — the systemic
  vg/kg ranges published studies used in mouse, rat, macaque and pig, scaled to
  one animal's weight, with the primate ceiling marked where studies reported
  liver injury, thrombocytopenia and complement activation. A species is a row
  in the table or it is refused: scaling between species is what a toxicology
  package exists to answer. A human is refused by any of the names a person goes
  by, and the refusal says why the conversion is not RbBioLab AI's to make.
* `Delivery::Biodistribution` **[v0.11.1]** — the lookup of published animal
  biodistribution studies; deferred through v0.6 to v0.11.0 because the build
  environment's automated permission check refused the file. See Domain 11 for
  what it does.

### Domain 7 — Validation and data analysis

* `IO::Fastq.read(path)` **[v0.7]** — reads of an amplicon, Phred+33 only. A file
  whose scores cannot be Phred+33 is refused by name: guessing the encoding from
  the score range is how a run is analysed against the wrong quality scale.
* `Assay::Alignment.global(reference, query)` **[v0.7]** — Needleman–Wunsch with a
  linear gap penalty, which keeps one long deletion whole rather than splitting
  it into several short ones. It is not a genome read aligner; `Assay::Amplicon`
  collapses identical reads first, so a large run is a few thousand alignments.
* `Assay::Amplicon.analyse(reads, amplicon:, cut_site:)` **[v0.7]** — the editing
  rate, the indel spectrum, the allele table and the HDR / end-joining split. A
  change counts as editing only inside the quantification window around the cut
  site, which is what keeps a sequencing error at the far end of the amplicon or
  a natural variant from being read as editing. **Every rate carries the number
  of analysed reads**, and a run too small to support one says it is a pilot.
* `Assay::Sanger.read(path)` **[v0.7]** — an ABIF (.ab1) trace, or a
  `scan,G,A,T,C` table for an instrument export or a fixture. The reader takes
  the entries it needs and names the one a file does not carry, rather than
  claiming to understand a format it only partly parses.
* `Assay::Tide.decompose(control:, sample:, cut_base:)` **[v0.7]** — indel
  fractions as the non-negative weights that best explain the sample trace from
  the control shifted by each indel size (Brinkman et al. 2014). Two checks
  travel with the numbers: the region **upstream** of the cut must be explained
  by the control alone, or the traces are misaligned and no downstream fraction
  means anything; and the fit quality is reported with the fractions, because a
  decomposition that explains a third of the signal is not a measurement.
* `Assay::MismatchCleavage.quantify(parent:, cleaved:)` **[v0.7]** — T7E1 or
  Surveyor from band intensities, through the binomial reannealing model
  (1 − √(1 − cleaved)). It is a yes-or-no bench check: it cannot see an indel
  shared by every allele, saturates above about 40 %, and does not tell an
  insertion from a deletion. Anything quantitative goes to `Assay::Amplicon` or
  `Assay::Tide`.
* `Assay::EmpiricalOffTarget.import(assay, path)` **[v0.7]** — GUIDE-seq,
  CIRCLE-seq / CHANGE-seq, DISCOVER-seq and rhAmpSeq. A predicted site and a
  measured one are different kinds of claim and are kept apart; `.compare` says
  which predictions the assay confirmed, which it did not support, and **which
  measured sites no prediction named** — the last being the ones that matter,
  since design cannot see them.
* `Assay::Structural.detect(alignments, cut_sites:)` **[v0.7]** — large deletions,
  translocations, inversions, chromosome loss and vector integration from split
  alignments. These are the events the usual readout hides: an amplicon of 250
  bases cannot show a deletion of 5 kb, so **an amplicon rate measured on such a
  sample is an underestimate**, and the report says so. Chromothripsis needs
  copy-number data across a chromosome and is not called here.
* `Assay::Response.p53(expression)` **[v0.7]** — whether the pathway answered the
  cut. An intact pathway responds, so **no response in a pool that edited well is
  the finding**: the cells that edit best can be the cells whose p53 is already
  broken, and the report says to sequence TP53 before expanding the pool.
* `Assay::Response.immunity(nuclease)` **[v0.7]** — the measured fractions of
  adults with antibodies and with reactive T cells to each nuclease, and whether
  the route makes it matter. No MHC epitope is predicted: that needs a licensed
  binding predictor, and RbBioLab AI reports the measured fractions instead.
* `Assay::Response.mosaicism(alleles)` **[v0.7]** — how mixed a pool or founder
  is. Below 90 % of one genotype, a phenotype belongs to the mixture and not to
  the edit, and the report says that rather than attributing it.
* `Assay::Functional.summarise(edited:, control:)` **[v0.7]** — group means and
  spread, fold change, Welch's t (the groups rarely share a variance) and
  Hedges' g with the small-sample correction. Below three replicates no p-value
  is reported and the effect size is what the summary points at. Editing
  efficiency is not a result: a pool can be 90 % edited and change nothing.

### Domain 8 — Modelling and simulation

* `Model::Structure.read(path)` / `.parse(text)` **[v0.8]** — PDB or mmCIF,
  chosen by what the file holds. Atoms, residues, chains, per-residue
  confidence (which in a predicted model is pLDDT, not a temperature factor),
  and `#contacts`, the interface between two chains. **Secondary structure is
  taken from the file's own HELIX and SHEET records and never computed**: a
  DSSP-style assignment from coordinates is separate work, and a guess at it
  would be invisible in the output.
* `Data::Rcsb#structure(id)` / `Data::AlphaFold#structure(accession)` **[v0.8]** —
  cache-first fetches, with the coordinate licences in the source registry.
* `Model::Complex.assemble(structure)` **[v0.8]** — which chain is the protein,
  which the guide and which the two DNA strands, worked out from what the
  residues are; the interface measured; the PAM-reading residues (Anders et al.
  2014) and the catalytic centres named, which is what tells a nuclease
  structure from a dead-Cas9 one. **RbBioLab AI does not build a complex from
  nothing**: threading a new spacer onto a solved structure changes the letters
  shown and not the coordinates, and the model says so, because that is useful
  for reasoning about contacts and useless for predicting affinity.
* `Model::Energetics.hybridisation(spacer)` **[v0.8]** — the guide:target free
  energy on the **RNA:DNA** table (Sugimoto et al. 1995). Which table applies
  matters: a DNA:DNA table, as a primer calculator uses, is wrong here by
  several kcal/mol.
* `Model::Energetics.fold(sequence)` **[v0.8]** — the most stable single
  hairpin on the RNA:RNA table (Xia et al. 1998), with a loop penalty. It is
  not a partition function and the output says so; a guide that folds below
  about −5 kcal/mol loads poorly, and that is the warning it carries.
* `Model::SecondaryStructure.assign(structure)` **[v0.12]** — secondary
  structure from the coordinates, by the Kabsch and Sander 1983 hydrogen-bond
  energy implemented here: helices (H, G, I), strands and bridges (E, B) and
  turns (T), with segments and per-chain code strings. Bonds between chains
  count, so an inter-chain sheet is found. `agreement` compares it with the
  file's own HELIX or SHEET records and calls a difference a difference, not an
  error. DSSP is BSD-2-Clause — the licence was never the obstacle, carrying a
  C++ binary in two installers was.
* `Model::Folding.mfe(sequence, stacks:)` **[v0.12]** — minimum-free-energy
  folding by the Zuker and Stiegler 1981 recursion. ViennaRNA may not be
  shipped inside a GPL-3 work (its terms forbid redistribution for a fee and
  restrict commercial inclusion), so the algorithm is implemented here.
  Stacking and hairpin initiation are measured values already in the project;
  bulge, internal and multibranch penalties are RbBioLab AI's own and are
  marked `own`. Every fold says the absolute free energy is this parameter
  set's, not a measurement.
* `Model::Dynamics.prepare(structure, engine:, directory:)` **[v0.8]** —
  **RbBioLab AI does not run molecular dynamics.** A trajectory needs a force
  field, a solvated box, an equilibration protocol and hours of GPU time, and a
  Ruby application pretending otherwise would produce numbers no one should
  trust. This writes what GROMACS or OpenMM needs — coordinates, a run
  configuration, and a README naming the engine, the force field assumed and
  the command — then stops. The solvation, ions, equilibration and any missing
  loop are listed as warnings, because they are the engine's job and not this
  tool's.
* `Model::Kinetics.simulate(species, vector:)` **[v0.8]** — a one-compartment
  vector curve and a first-order product curve, with the half-lives published
  animal studies measured. It is a planning sketch for a protocol — when to
  bleed the animal, when to expect a plateau — and says that rather than
  claiming to be a pharmacokinetic model. **A human species is refused**, as in
  `Delivery::Animal` and `Delivery::Dose`. QSP and population-pharmacology
  models are deliberately absent for the same reason: a population model of
  human patients would be that refusal undone by another name.
* `Render::MolecularView.png(structure, mode:)` **[v0.8]** — the structure as an
  orthographic projection with depth shading, coloured by chain, by element or
  by prediction confidence in the AlphaFold bands. An alpha-carbon trace by
  default, because every atom of a 1,400-residue protein tells a reader
  nothing. Drawn by the CPU rasteriser behind `Render::Vulkan`, which
  `#device[:drawn_by]` states.

### Domain 9 — Laboratory layer (ELN / LIMS)

* `Lab::Protocol.build / .revise / .diff` **[v0.9]** — versioned protocols. A
  version is frozen and identified by the SHA-256 of its content; a revision
  names the digest it supersedes, and an experiment records the digest it
  followed, so an edit cannot change what was done at the bench.
* `Lab::Inventory` **[v0.9]** — plasmids, cell lines, oligos, strains and
  reagents. Stock is the sum of an item's movements and never goes negative;
  lots are recorded on a restock, low stock and expired reagents are reported,
  and a reagent with no date is reported as undated, not as fine.
* `Lab::Sample::Lineage` **[v0.9]** — passages and the doublings behind them,
  derived from the split ratios rather than the passage count. The supplier's
  limit is reported and never enforced; STR and mycoplasma results carry their
  own validity windows.
* `Lab::Register.summary / .gaps / .verify_data` **[v0.9]** — the register over
  project → construct → experiment → raw data → conclusion: the counts, the
  gaps (open experiment, unused construct, missing checksum, unknown protocol
  digest) and a re-read of every checksummed file.
* `Lab::Pipeline.plan / .write` **[v0.9]** — Nextflow and Snakemake workflows
  with their configuration and README. Images are pinned by digest, a tag is
  refused, and `executed?` is `false`: writing a pipeline is not running one.
* `Lab::Audit.seal / .verify / .correction` **[v0.1, extended v0.9]** —
  append-only record, chained entry by entry. A break is named by index; a
  correction is an entry, never an edit. Sealing shows a later change and does
  not say who wrote the file.
* `Lab::Report.build / .html / .pdf` **[v0.9]** — the chain as a report. A
  section with nothing behind it says so. `Lab::Pdf` writes the PDF with no
  third-party library, so an archive copy opens without one.

### Domain 10 — Safety, ethics and law

* `Safety::Gate.evaluate(design)` **[v0.1]** — the gate. Returns `:pass`,
  `:flagged` or `:refused` with reasons; `:refused` stops the workflow.
* `Safety::Germline.refuse?(context)` **[v0.1]** — detects germline context and
  heritable intent; always refuses, never configurable.
* `Safety::SensitiveGenes.flag(gene)` **[v0.1, curated v0.10]** — enhancement and
  heritable-trait lists; flags for oversight.
* `Safety::Biosafety.classify(design)` **[v0.1]** — BSL-1/2 classification and GMO
  obligations; committee submission packets in **[v0.10]**.
* `Safety::Jurisdiction.path(code, design:)` **[v0.9.1]** — the instruments a
  somatic design travels through in the EU and in Poland, with the body that
  decides each step. A germline design gets no path: Article 90(2) of
  Regulation (EU) 536/2014, enforced by the gate before a jurisdiction is read.
  It is a map of the statutes, never a compliance opinion.
* `Safety::Jurisdiction.non_viral_note(formulation)` **[v0.9.1]** — what a
  formulation with no GMO in it changes about the path, and what it does not.
* `Safety::Gmo.classify(delivery:, host:, release:)` **[v0.10]** — contained
  use or deliberate release, the category, the steps and the authority. A viral
  vector is a modified organism; an RNP, an LNP and a CRISPR-Gold particle are
  not, and either way the clinical-trial regime applies in full. Edited human
  cells are not a GMO under these acts.
* `Safety::Consent.review(record, protocol:)` **[v0.10]** — the elements a
  consent record must carry and what each is for; a use outside the consented
  purpose, an ageing consent and open-ended retention are reported, never
  assumed away.
* `Safety::DataProtection.check(project, consent:)` **[v0.10]** — genetic data
  as special-category data under Article 9(1) GDPR, the Article 9(2) ground the
  record supports, the obligations that follow, and the local-store guarantees.
  Explicit consent is only claimed while the record is complete.
* `Safety::Ethics.review(study, provided:)` **[v0.10]** — the committee, its
  basis, the documents and what each is for. No answer is not an approval.
* `Safety::Programme.plan(route)` **[v0.10]** — GLP toxicology, GMP
  manufacturing, CMC with a potency assay that measures editing, the EU trial
  application or a US IND with RMAT, first-in-human and long-term follow-up.
  Not a schedule and not an assurance that a package suffices.
* `Safety::Packet.assemble(project, design:, consent:)` **[v0.10]** — the
  submission packet, written section by section, with what only the
  investigator can write left visibly missing. A refused design gets no packet.
* `SensitiveGenes.kind(gene)` **[v0.10]** — which kind of oversight a listed
  gene calls for: enhancement, trait, heritable pressure, oncogenic, risk of
  loss, or therapeutic but watched.

* `Delivery::Biodistribution.report(vector, route:, species:)` **[v0.11.1]** —
  the tissues a published animal study found the vector in, strongest first,
  with the species, route, time point and citation. No quantitative tissue
  value is printed, because it belongs to the study that measured it; a person
  is refused; an unpublished combination gets an error, never an inferred
  pattern.
* `Delivery::Biodistribution.measured(rows, species:)` **[v0.11.1]** — your own
  tissue measurements with their denominator: the share each sampled tissue
  holds, and the statement that a tissue you did not sample is absent from
  every share.

### Domain 11 — Translational path

* `Translate::Milestone.path / .find / .next_after / .blocked_by` **[v0.11]** —
  the seven milestones from target selection to a first dose in a person, as a
  dependency chain rather than a schedule. Each names what it needs, the
  criteria it has to meet and the evidence its gate is judged on. The last one
  says that RbBioLab AI does not calculate the starting dose.
* `Translate::AnimalModel.find / .for / .gaps` **[v0.11]** — each model with
  both lists: what it answers and what it cannot. NSG and NBSGW answer
  engraftment and nothing about immunity; a macaque answers immunity and
  explicitly no human dose; Townes, mdx and Fmr1 answer a phenotype. `gaps`
  reports the questions a programme's models leave unanswered.
  `refuse_person!` refuses a person as a model, through the delivery layer's
  own refusal.
* `Translate::Toxicology.plan(delivery:, cells:, expanded:, systemic:)`
  **[v0.11]** — the safety studies a first dose rests on, derived from the
  delivery and the cells: insertional mutagenesis where the vector integrates,
  tumorigenicity where the cells are expanded or self-renewing, gonadal
  sampling for a systemic product, and always a measured off-target assay and a
  search for large deletions, translocations and chromosome loss. It names the
  studies; the regulator decides when enough has been done.
* `Translate::Decision.judge(milestone, evidence:)` **[v0.11]** — three
  outcomes, not two. Missing evidence returns `insufficient_evidence` and
  outranks a recorded failure, so silence is never read as a pass. A gate is a
  record of a decision, never a permission.
* `Translate::Estimate.duration / .cost` **[v0.11]** — planning ranges in
  months, the longest dependency path where milestones run in parallel, and the
  statutory clocks cited to their articles (Articles 5 to 8 of Regulation (EU)
  536/2014; 21 CFR 312.40). No cost is invented: quotes are added up, unpriced
  stages are named, and the total stays empty while any stage is unpriced.
* `Translate::Dossier.assemble / .write` **[v0.11]** — the clinical-trial
  application in the Common Technical Document's five modules, filled from the
  project's records and with everything only the sponsor can write listed as
  outstanding. A refused design gets no dossier, and module 5 states that no
  human starting dose is calculated here.

### Domain 12 — Technical architecture

* `Plugins.points / .describe / .check! / .manifest` **[v1.0]** — the frozen
  plug-in API. Four extension points, each with what `register` takes, what
  the callable receives, what it must return and what happens when it does
  not. Within API version 1.0 a point may gain optional arguments and nothing
  else. Built-in scores, the wording of notes and the private methods behind a
  registry are deliberately outside the promise.
* `Project::Upgrade.apply(data)` **[v1.0]** — the project-file upgrade path.
  Schema 1 migrates to 2 on open, the migration goes into the audit trail, and
  nothing on disk changes until the project is saved. A file from a later
  version is refused, because opening it would drop what this release does not
  know about.
* `rake bench` **[v1.0]** — the performance harness: a floor for every
  measurement, the machine printed beside the numbers, and the application's
  own code paths rather than a simulation.
* `packaging/verify.sh` **[v1.0]** — builds twice and compares `SHA256SUMS`,
  so "reproducible" is a check and not a claim. Signing is a separate explicit
  step and an unsigned build says so. CI runs it on every pull request without
  `appimagetool`, where the build stops after staging — the part the manifest
  covers.
* `.github/workflows/release.yml` **[v1.0.1]** — the release: a version tag
  builds the AppImage, checks reproducibility,
  signs each artefact where its key is configured, and attaches the artefacts
  and their digests to a draft release. What it will not do is publish by
  itself, sign with a key that is not there, or let a tag and the source
  disagree about which version this is.

* `RbBioLab.capabilities` **[v0.1]** — which native kernels, GPU devices and
  optional gems are active.
* `Native.bind(symbol, signature)` **[v0.1]** — Fiddle binding with a pure-Ruby
  fallback registry.
* `Plugin.register(kind, name, callable)` **[v0.4]** — plug-ins for editing systems
  and scoring models.
* `Format::*` **[v0.1 → v0.7]** — FASTA, GenBank, SBOL, VCF, BAM/CRAM, GFF3, FASTQ.
* `Report.render(project, format:)` **[v0.9]** — PDF / HTML reports for
  documentation and publication.

### Domain 13 — User interface

* `Gui::Application` **[v0.1]** — GTK4 application, window, research-use-only banner.
* `Gui::ProjectDashboard` **[v0.1]** — project cards, counts, recent activity.
* `Gui::SequenceView` **[v0.1]** — annotated sequence browser with coordinates.
* `Gui::GuideTable` **[v0.1]** — candidate table with filtering and sorting.
* `Gui::OffTargetView` **[v0.1]** — off-targets with per-position mismatches.
* `Gui::Ribbon` **[v0.2]** — the ribbon layout as data: tabs, groups, commands,
  their GTK action names and whether each is live in this version. `Ribbon.widget_id`
  gives the widget id a visual scenario names.
* `Gui::Commands` **[v1.1]** — what each ribbon command does: `run` carries one
  out and returns the line the window shows, `runnable` lists the ones that need
  nothing first, `described?` is what the spec uses to refuse a command with no
  answer. `Gui::CommandHost` is the window's side of it: the button registry,
  `click_command` and the status line.
* `Gui::MainWindow` **[v0.2]** — the window contents, built from that declaration and
  usable without an application lifecycle, which is what lets the visual harness open,
  drive and photograph a real window. `#show_safety_refusal` is the germline refusal
  panel; `#texts` is the record of everything the window displayed, which the visual
  harness checks a promise against.
* `Render::GenomeTracks` **[v0.2]** — the genome browser scene: annotation lanes,
  candidate lanes coloured by patient status, and patient variants.
* `Gui::Wizard` **[v0.3]** — the wizard steps as data, in the order the decisions
  have to be made: target, mechanism, strategy, then editor, guide and delivery,
  which later versions implement and which are shown disabled. `Wizard.rationale`
  builds the panel that says why the top strategy is recommended and what is still
  open; `Wizard.strategy_rows` lays the candidates out as a table.
* `Gui::MainWindow#show_wizard` / `#select_wizard_step` **[v0.3]** — the wizard panel
  and its steps, which the `wizard-strategy` visual scenario drives.
* `Gui::PlasmidEditor` **[v0.5]** — plasmid maps.
* `Gui::FileDialog` **[v2.0.1]** — the real chooser behind Open and Save,
  installed by `Gui::Application`. **Lesson worth keeping: a seam that every
  test fills in is a seam no test checks.** The window asks a chooser it
  holds so that scenarios can drive the code behind the choice; every
  scenario set a chooser, the application set none, and for five versions
  every Open and Save answered "cancelled" with no dialog on screen. The
  `file-dialog` scenario now uses the application's own chooser, and a spec
  reads `application.rb` for the line that installs it.
* `Gui::RibbonIcons` **[v2.0.1]** — one Unicode character per command, drawn
  before the label. Monochrome symbols, never emoji: an emoji needs a colour
  font the desktop may not have, and a missing one is a tofu box where the
  icon should be, so a spec fails on any character above U+1F000. Every glyph
  was rendered in a real GTK4 button and looked at before it was chosen, and
  the label stays beside the icon, so nothing depends on the icon being
  understood.
* `Gui::SystemWindows` **[v2.0]** — the windows of the application itself (the
  reference-data cache with every source's licence, the capabilities report,
  the preferences, About) and the four that write the project's own record
  (applying a patient's variants, adding a construct, adding an experiment,
  reading the audit trail). Adding a construct goes through
  `Project#add_construct`, so the safety gate refuses a germline design here
  as everywhere; preferences reach this session and the project and nothing
  else; capabilities reports what was found when it looked, not what is
  supported in principle; and an invalidated guide candidate is shown, never
  dropped.
* `Gui::Windows::COVERS` **[v2.0]** — which CLI command each window carries
  out. This is the parity contract: `gui_parity_spec.rb` holds it against
  `CLI::COMMANDS`, against the ribbon and against the roadmap's inventory, so
  a command added to the CLI without a window fails a test rather than
  quietly existing only in the terminal.
* `Gui::Shortcuts` **[v2.0]** — keyboard access. A ribbon has no menu bar to
  walk and eighty-four accelerators would collide, so there are eleven named
  accelerators and Ctrl+K for the rest: the search matches a label, an id or
  the command line's own name for the command, and Enter presses the button a
  mouse would press. GTK lesson: `Gtk::CallbackAction.new` segfaults in this
  binding, so an accelerator is bound to a `Gio::SimpleAction` of the window's
  own action group through `Gtk::NamedAction`, and `Gtk::Shortcut.new` takes
  its trigger and action positionally, not as keywords.
* `Gui::SafetyWindows` **[v1.9]** — the windows of the Safety and Programme
  tabs. These are the easiest windows in the application to make dishonest, so
  what they refuse to do is written in the module and tested: a germline design
  is refused by `Safety::Gate` and no field in any of these windows could turn
  that refusal off; none of them gives a compliance opinion, a legal opinion or
  an assurance that a package suffices, and none files anything with anyone; a
  missing document is named, not written; the genetic record stays in the local
  project store and nothing here offers to send it; a milestone with no evidence
  answers `insufficient_evidence`, so silence is never a pass; the estimate
  answers in a range with no unquoted cost, and the dossier states that no human
  starting dose is calculated. The GMO window adds, on every answer, that it
  answers the GMO question alone and the clinical-trial regime applies in
  addition — an AAV's "contained use, category 1" must not read as the whole
  duty.
* `Gui::NotebookWindows` **[v1.8]** — the windows of the Notebook tab. Five
  statements travel with these answers and must stay: a protocol version is
  its content's digest and an experiment records it; stock is the sum of its
  movements; passages are doublings from the split ratios; a seal shows a
  change but never who made it; and nothing is executed from a window.
* `Gui::ModelWindows` **[v1.7]** — the windows of the Model tab. The model is
  kept on `Gui::Document#structure`, so one read serves every window. Three
  statements travel with the answers and must stay: a fold's absolute ΔG is
  not a measurement, the dynamics window simulates nothing, and kinetics
  refuses a person. Fetching, the secondary-structure assignment and the
  dynamics hand-off leave the main loop.
* `Gui::ValidationWindows` **[v1.6]** — the windows of the Validation tab. No
  rate is shown without what it rests on: reads analysed and discarded for an
  amplicon, R² and upstream aberrance for a decomposition, the cleaved share
  of a lane, the alignment count for a structural share. `read_trace` takes an
  ABIF file or the scan table some sequencers export instead, decided by the
  file. The amplicon window is the only one here that leaves the main loop.
* `Gui::DeliveryWindows` **[v1.5]** — the windows of the Delivery tab and the
  regulatory path. The no-human-dose refusal is raised in the domain layer and
  shown in the window as a refusal, never as a dialog; biodistribution adds no
  quantitative value of its own; the regulatory answer carries the "map of the
  statutes, not legal advice" line every time.
* `Gui::Windows` **[v1.4]** — which group holds a command's window. Whoever
  opens one asks here rather than naming a group. A command that has a window must
  have no hand-written `do_<id>` in `Gui::Commands`: the metaprogrammed
  handlers are defined first, so a later definition wins and the window never
  opens. Seven commands were shadowed that way until v1.9.0, and a spec now
  fails on it.
* `Gui::ConstructWindows` **[v1.4]** — the windows of the Construct tab, built
  exactly as the design ones are. The cassette window shows the parts
  catalogue as what it is: length, source and licence, with the bases coming
  from the user's own file.
* `Gui::DesignWindows` **[v1.3]** — the windows of the Home and Design tabs:
  `ASKS` says what each asks for and what it cannot run without, `form` prefills
  one from what the window has open, `run` carries it out and answers with a
  `Gui::Result`, and `long?` says which command leaves the main loop (only a
  genome scan does). Each runner calls the domain code the command line calls,
  so the two front ends cannot answer differently, and every ranked answer
  carries `Design::Scoring::MODEL_VERSION`. `MainWindow#ask_command` is the
  window's side of it.
* `RbBioLab::Parameters` **[v1.2]** — every input the application takes, declared
  once: `all`, `group`, `fetch`, `defaults` and `convert`, which turns what was
  typed into the value a command reads and refuses a word where a number belongs,
  naming the flag either front end showed. `CLI::Options` builds the parser and
  the help text from it; `Gui::Form` builds the fields.
* `Gui::Document` **[v1.2]** — what the window has open: `open(kind, path)` for
  FASTA, GenBank, GFF3, VCF, a reference, a genome and a project, `save_project`,
  `set` for a choice, `options` (the same keys a flag would set) and `summary`.
  It holds no widgets, so it loads and is tested without a display.
* `Gui::Form` **[v1.2]** — a command's parameters as a model: `fields`, `set`,
  `value`, `choices` (from the domain's own lists), `values`, `missing` and
  `needs`. A cleared field is not given rather than empty.
* `Gui::Result` **[v1.2]** — a command's answer as a model: `table`, `report`,
  `sequence` and `refusal`, each carrying the rationale sentences beside the rows,
  with `to_json` so the window and `--json` render one description.
* `Gui::Work` **[v1.2]** — a long command on its own thread with a token it is
  expected to look at: `start`, `cancel`, `state`, `value`. `Gui::WorkHost` is the
  window's side: it polls, so every widget is still touched from the main loop.
* `Gui::FileHost`, `Gui::FormHost`, `Gui::WorkAreaHost` **[v1.2]** — the window's
  side of opening files, showing a form and its answer, and the work area's panes.
  The file chooser is a callable the window holds, because a native dialog cannot
  be driven by a visual scenario.
* **The complete-GUI plan** **[v1.1.1]** — ROADMAP.md's window inventory maps every
  command the CLI understands to the window that will cover it. Three pieces carry
  all of them: `Gui::Document` (what the window has open, so one window's answer is
  the next one's input), `Gui::Form` (a parameter form generated from the flag
  declarations in `CLI::Options`, so a flag is declared once for both front ends)
  and `Gui::Result` (table, report, sequence, map, structure, chart and the JSON the
  `--json` flag prints). `spec/rbbiolab/gui_plan_spec.rb` reads the inventory back
  against `CLI::COMMANDS`, so a command with no planned window fails the suite.
* **A splice site is made of consensus, not of its dinucleotide**
  **[v3.6.0]** — a GT at the start of an intron is necessary and nowhere near
  sufficient, and a kilobase of intron holds many unused ones. The allele that
  causes the commonest form of Leber congenital amaurosis 10 takes one
  position from five of nine consensus matches to seven, and that is what puts
  a cryptic exon into the transcript. The application scans the consensus,
  counts the matches and calls none of them a splice site, because the
  published predictors are trained models and this is a motif scan.
* **A guide chosen for where it cuts will rank badly on sequence**
  **[v3.6.0]** — the enhancer guide behind an approved sickle cell therapy
  comes 958th of the 991 candidates in its own locus on the application's
  on-target heuristic. The score ranks guides against each other on sequence
  features and knows nothing about the transcription-factor seat the guide was
  chosen to destroy. A score is a tie-breaker between guides that are already
  in the right place.
* **The editing window is where most editing happens, not a boundary**
  **[v3.6.0]** — the published design for taking the sickle codon to Hb
  G-Makassar has no substrate inside the catalogued window and two just
  outside it, at protospacer positions 9 and 12, both of which the authors
  tracked. A bystander list that stopped at the window's edge read as a
  promise that nothing else changes, so designs now name the substrates four
  positions either side as well.

* **A farm animal is a population, not a cell line** **[v3.5.0]** —
  `Livestock::Breeds` records whose genome each farm assembly is: ARS-UCD2.0 is
  one Hereford cow, Sscrofa11.1 one Duroc sow, the ovine reference one
  Rambouillet ewe, and GRCg7b one haplotype of one bird from a broiler ×
  White Leghorn cross. That matters because at a segregating locus the
  reference can already carry the allele a project means to install: the ovine
  reference carries **R171 in _PRNP_**, the residue associated with resistance
  to classical scrapie, where the RefSeq transcript the scrapie literature
  numbers from carries Q171, and the two differ at that one base and nowhere
  else in the reading frame. `Livestock::Haplotype` therefore asks what the
  animal in front of the user carries: it places each variant they genotyped
  against one guide and answers **breaks the PAM** (that haplotype is not cut
  at all), **in the seed**, **in the PAM-distal tail** (the cut is usually
  unaffected, the codon is not) or **outside**, and it says that the seed
  boundary is a convention rather than a threshold. `Livestock::Founder` holds
  the three routes into an animal and the rule that **a founder is not a line**:
  a zygote injection gives a mosaic whose ear, tail and gametes can disagree,
  edited germ cells give a chimaera that carries nothing itself, and a cell
  line gives a clone whose culture artefacts are in every cell; each plan lists
  what is still owed — more than one tissue genotyped, the whole region
  sequenced rather than a junction, the reagents shown gone, transmission,
  segregation as one locus, the off-target list checked in the transmitting
  offspring — and gives no efficiency, no number of founders and no timetable.
  `Livestock::Carriers` reports published carrier surveys **one by one**, with
  the breed, the country and the number of animals behind each, because a
  frequency belongs to the population it was measured in; a carrier frequency
  and an allele frequency are different numbers and each entry says which it
  is; and the Hardy-Weinberg figures computed from the user's own counts carry
  the sentence that random mating is the first assumption to be wrong in a
  breed served by a few sires. Any species that is not one of the five farm
  species is refused by name, so this module is no route to a human design and
  the germline refusal is untouched. The five tutorials in `docs/tutorials/`
  run these windows against Burkard 2017, Koslova 2020, Shuster 1992, the
  ovine PRNP haplotypes and Thomsen 2006, and say in each case whether an
  edited animal was published or the design is the application's own.
* **A crop locus asks three questions a human locus does not** **[v3.4.0]** —
  `Crop::Genomes` holds the five crop assemblies the tutorials use with the
  ploidy of each and, as a field of its own, what the assembly does not contain:
  the banana entry says that no karyotype is published for it and that the B
  genome carrying the integrated badnavirus is not in it, because an assembly's
  gaps decide what a design can be checked against. `Crop::Homoeologs` compares
  one spacer against every copy a polyploid carries and answers per copy —
  cuts, mismatched, no PAM, absent — with the position always reported on the
  forward strand of that copy, however the match was found; a copy the user did
  not hand in is reported as not handed in, never as absent, and a mismatch is a
  reason to check the copy, not a prediction that it survives.
  `Crop::Excision` prices a pair of cuts as geometry alone: the bases between
  them, whether the remainder stays in frame, the junction the two ends would
  make, and the outcomes a pair produces with **inversion named first**, since
  the fragment turning round is as likely as its loss. No rate is attached to
  any of them and the window says to sequence the junction. `Crop::Elements`
  locates the promoter elements the user names in a promoter they loaded,
  reports positions relative to the start site the way the papers do (negative,
  upstream), and separates a guide whose protospacer merely overlaps an element
  from one whose cut site falls inside it. A broken element is not a knocked-out
  gene, nothing about expression is predicted, breaking one element leaves the
  others, and **no element sequence ships with the application** — the user's
  own file supplies them, as for every other sequence in the project.
  The five tutorials in `docs/tutorials/` drive these four windows end to end on
  loci fetched through the reference-data layer, each one checked against a
  published study, and the Cucumber feature `features/crop_projects.feature`
  and five visual scenarios run the same projects.
* **Modified bases from the reads themselves** **[v3.3.0]** — a long-read
  basecaller records what it thought of each base in the `MM` and `ML` tags of
  the alignment, and those tags are in the open SAMtags specification, so
  `IO::Sam` and `Validation::ModifiedBases` read them here. The skip counts are
  walked along the read's own bases — a reverse alignment stores them
  reverse-complemented, so the counting happens on the strand the basecaller
  read — and the calls are projected onto the reference through the CIGAR. A
  base between the thresholds is **no call, not unmodified**; a base the tag
  never mentions is unmodified only under the `.` flag, because `?` means the
  caller gave no opinion; a hard-clipped read is refused, since the counts are
  over bases the file no longer holds. `ModifiedBases.pattern` feeds the v3.0.0
  methylation map, so the map can be drawn from measured calls. modkit does
  this job elsewhere and may not be used here at all: the ONT Public License
  allows research use only and forbids combining the software with a GPL work.
* **The ensemble of RNA structures** **[v3.2.0]** — `Model::Ensemble`
  implements McCaskill's partition function with the outside pass for base-pair
  probabilities, using the same energy functions as the Zuker recursion in
  `Model::Folding`, so the ensemble and the best single structure can be
  compared. It answers with the ensemble free energy, every pair's probability,
  the probability each base is unpaired, the centroid structure, and how much
  of the ensemble takes the best structure at all — a guide scaffold whose best
  fold looks settled turns out to take it less than a third of the time.
  `Ensemble.opening` gives the probability and the free energy of holding a
  window unpaired, which is the accessibility a target site offers an incoming
  strand and is never reported as a binding affinity. It is written here
  because ViennaRNA's licence forbids redistribution for a fee, including by
  derived works, so a GPL-3 application cannot carry it; the recursion is
  checked against every structure of short RNAs, enumerated one by one.
* **What an untouched dropdown sends** **[v3.1.0]** — a list always shows
  something, so an optional one with no declared default answers for the user.
  Every optional choice field now declares the value it will send, that value
  is the one the window's own code already used for an empty field, and where
  no value is a safe answer the field offers `Parameters::NOT_STATED` and the
  command is given nothing. Three fields had been offering the wrong list
  entirely: biodistribution asked for the assembly route, the pipeline window
  for a molecular-dynamics engine, and the LNP window for payloads the
  formulation does not take.
* **The genome browser** **[v3.0.0]** — six views on one ruler:
  `Browser::Tracks` (accessibility, marks, per-CpG methylation, ChromHMM states
  and cCREs with guides and predicted dCas9 sites over them),
  `Browser::MethylationMap` (amplicon methylation read by read),
  `Browser::Contacts` (matrix, boundaries, loops as arcs, and the genes within
  reach), `Browser::StructureView` (variants on a structure),
  `Browser::ProteinView` (domains, PTMs, epitopes and peptide coverage) and
  `Browser::Spectrum` (b and y ions matched within a stated tolerance). The
  rules: **the table is the answer and the frame is a way of reading it**, so
  every view prints what it draws; **one biosample per frame**, because an
  average of two is a picture of neither; **an uncovered position is not a
  zero**, so an uncalled CpG and an uncovered residue are drawn as background
  and named as unmeasured; **a position is not an effect**, said of a variant
  on a structure, a guide over a track and an annotated ion alike; **an
  annotation is a mass match, not an identification**; and **no frame claims a
  GPU drew it** — the deterministic CPU rasteriser draws every one and the
  window says so.
* **Multi-omic integration** **[v2.12.0]** — one causal chain through the
  application (binding or edit → chromatin → methylation → transcript →
  protein → phenotype). `Integration::Chain` places the user's measurements on
  the six levels, `Integration::Disagreement` applies seven rules and writes
  one actionable sentence each, `Integration::Allelic` reads per allele,
  `Integration::Verification` measures durability at three levels in parallel,
  and `Integration::Threshold` fits the protein level a readout turned at. The
  rules: **a gap is shown as a gap** and no level is inferred from the one
  above it; **a disagreement is a finding, not a mistake**, and the application
  never decides which of two measurements is wrong; **an arrow is not a
  mechanism**, said even when every level agrees, because agreement is also
  what a third thing moving both would produce; **a per-allele reading is a
  phasing result first**, with reference-mapping bias named as the pattern that
  looks identical; and **no threshold, dose or exposure is fitted for a
  person** — `Threshold.fit` refuses a human system however it is spelled,
  because a model whose subject is a patient is the no-human-dose refusal under
  another name.
* **Product characterisation and biomarkers** **[v2.11.0]** —
  `Product::Attributes` (ten quality attributes of the RNP, the AAV and a cell
  product), `Product::Impurities` (five, each with the blind spot of its own
  assay), `Product::Stability` (a sequence scan for five liabilities, and what
  a study records), `Product::Biomarkers` (seven markers across five panels,
  with their sample handling and evidence levels) and `Product::Durability`
  (the five questions that decide whether an epigenetic effect holds). The
  rules: **no limit, no specification, no release** — every measurement is
  shown with what it was compared against, which here is nothing, because a
  limit is the sponsor's to propose and the regulator's to accept; **an
  attribute nobody measured is missing, not passing**; **an impurity assay's
  blind spot travels with its result**, since what an antiserum does not see is
  not reported as absent; **a motif is not a rate** and no shelf life is
  calculated; **a methylation clock is not a biological age**, a prognosis or a
  health claim; and **durability is the interval it was measured over**, with
  nothing called permanent and an effect with no interval carrying no claim
  rather than a weak one.
* **Analysis pipelines, and the search database** **[v2.10.0]** —
  `Analysis::Tools` (twenty-two programs, each with its licence and whether a
  workflow may name it), `Analysis::VariantFasta` (the search database holding
  the user's own reference download, the patient's own alleles and every
  predicted edit product), `Analysis::Epigenetics` (six workflows, each with
  the decisions that change its answer), `Analysis::Proteomics` (the route for
  DDA, DIA, PRM and TMT, with false discovery control at three levels) and
  `Analysis::Provenance` (what a run records, with an image named by tag
  rejected). The rules: **a peptide absent from the search database cannot be
  identified**, which is why the database is treated as part of the method and
  not as a setting — the peptides spanning an edit are exactly the ones a
  reference database does not hold, and their absence reads as the protein not
  being there; **no program needing somebody else's licence is on a default
  path**, so MSFragger (academic use only), DIA-NN (paid since 1.9.2) and
  modkit (Oxford Nanopore's own licence) are named only where the user says
  they have them, with the open route beside them; **nothing is bundled,
  installed or run**; **the variant database is the patient's own genetic
  data** and stays in the local project store; and **an image named by tag is
  not pinned**, so a record naming one is incomplete.
* **Multi-omic validation** **[v2.9.0]** — `Validation::Catalogue` (twelve
  assays, each with what it settles and what it cannot settle however well it
  is done, and the material that usually decides the plan),
  `Validation::LongRead` (the nanopore or PacBio run that puts sequence and methylation on
  one molecule, with coverage counted per allele), `Validation::Proteotypic`
  (an in-silico digest with one of four proteases, and whether any usable
  peptide covers the edited region at all) and `Validation::Mosaic` (the
  distributions a bulk mean is consistent with). The rules: **an assay's
  silence is not an answer to a question it does not address**, which is why
  every entry carries its "cannot" beside its "measures"; **short reads cannot
  phase an edited allele with its epigenetic state**, and a short-read assay is
  never offered as an alternative for that; **the protease decides what a
  targeted assay can see**, so a digest covering none of the edited region is
  reported as an assay that would report the edited and the unedited protein
  identically, with the proteases that would see it; **a population mean is not
  a statement about any cell**, and an edited population is a mosaic until it is
  shown not to be. ChIP-seq against dCas9 is named as the direct map of where
  the effector bound, which is the measurement v2.4.0's binding module says it
  is not making. Nothing here runs an instrument or analyses raw data: the
  analysis side is v2.10.0.
* **Immunogenicity and immunopeptidomics** **[v2.8.0]** —
  `Immunogenicity::PriorImmunity` (the published anti-Cas9 and anti-AAV figures,
  each with its assay, cut-point and cohort), `Immunogenicity::Epitopes` (class
  I and II peptide maps and the characterised epitopes of an IEDB export the
  user downloaded), `Immunogenicity::Predictors` (the registry for a locally
  installed binding predictor, and a new `epitope_prediction` plug-in point),
  `Immunogenicity::Neoantigens` (the peptides of an edited product that occur in
  no reference proteome), `Immunogenicity::Deimmunisation` (conservative
  substitutions inside one epitope, each reported with what it does to the
  protein's own properties) and `Immunogenicity::Peptidomics` (the HLA
  immunoprecipitation experiment that tests all of it). The rules: **no binding
  score of this application's own** — MHCflurry is Apache-2.0 and may be
  installed, NetMHCpan is a DTU academic licence and is not redistributable, and
  where neither is installed the answer is the peptide list and the
  characterised epitopes rather than a filled gap; **no prevalence, only
  studies**, because two careful studies of anti-SpCas9 antibodies differ
  twentyfold and the assay decides the number; **no clinical immune response is
  predicted from a binding score** and **no construct is called safe for a
  patient**; **a titre is not an eligibility rule**, which belongs to the
  protocol and the clinician; **the HLA type stays in the local project store**,
  like every other genetic datum here; and **a peptide not found in a ligandome
  run is not reported as absent** — only a heavy-labelled synthetic spike makes
  a negative result an answer, and then only for that peptide.
* **What an edit leaves behind** **[v2.7.0]** — `Consequence::Protein`
  (translation, reading frame, the new stop and nonsense-mediated decay by the
  50–55 nucleotide rule, with the last-exon, reinitiation and intronless
  escapes named), `Consequence::Truncation` (which domains survive and whether
  what survives can interfere), `Consequence::Bystander` (a base editor's
  window read as synonymous, missense, nonsense, start-lost or stop-lost
  changes), `Consequence::Regulatory` (CpG islands, CTCF and silencer motifs,
  annotated elements removed in whole or in part, and the imprinting warning),
  `Consequence::Position` (integration site, promoter, the cassette's own CpG
  density, insulators and opening elements) and `Consequence::Alleles` (the
  repair products ranked by consequence beside the ranking by frequency). The
  rules: **decay is a rule applied to the junctions given, not a
  measurement**, and an allele that escapes it is shown as making a protein;
  **a good knockout score can be the wrong answer** — where the surviving
  product keeps its binding or oligomerisation domain with the catalytic domain
  gone, the window says a dominant-negative is in play, in the title;
  **interference is measured, never scored**; **both allele rankings are shown**
  because they disagree and which one matters is the user's judgement; **an
  imprinted locus is a hard warning with the parental allele named**, since
  every assay that reads both alleles together looks normal there; and **no
  probability of silencing is given**, because nobody can give one for a
  particular construct in particular cells.
* **Engineering the effector protein** **[v2.6.0]** — the editor stops being a
  name and becomes a construct: `Effector::Domains` (enzymes, effectors,
  localisation signals, tags, control domains and the three linkers, each with
  a length, a source and a licence), `Effector::Fusion` (the arrangement and
  what it costs against each delivery route's cargo budget), `Effector::Split`
  (an intein split checked against the domain architecture),
  `Effector::Control` (degrons, anti-CRISPRs, inducible and dimerised systems),
  `Effector::Properties` (isoelectric point, charge and hydrophobic windows)
  and `Effector::Coding` (the v0.5 codon optimiser applied to the editor, plus
  splice-motif and Kozak checks). The rules: **no protein sequence of anyone's
  editor ships**, so the catalogue holds a length and the sequence comes from
  the user's own file; **domain order is stated on every layout**, because a
  deaminase N-terminal to the nickase is a different editor; **the AAV budget
  has the promoter and polyA taken out of it before anything is called a fit**;
  **a split point inside a functional domain is a warning**, while a published
  point is trusted over the application's own boundary table, and
  reconstitution is left as something measured; **an editor being off is a
  measurement, not a setting** — a ligand withdrawn is not a protein degraded,
  which is what a persistence claim from v2.4.0 actually rests on; and **no
  ΔΔG and no aggregation prediction is calculated**, because that needs a
  structure and a trained model, neither of which ships here.
* **The proteome as reference data** **[v2.5.0]** — thirteen proteome sources in
  the registry, `Proteome::Catalogue` (which source for which kind of data, and
  its terms, **before** a fetch), `Proteome::Features` (UniProt domains,
  modifications, variants and isoforms), `Proteome::Abundance` (PaxDb, Human
  Protein Atlas localisation) and `Proteome::Interactions` (STRING, BioGRID,
  CORUM). The rules: **nothing is redistributed and a restricted source is
  never fetched for the user or put in an export**; **a STRING score is an
  association, not a measured interaction**, so edges keep their channels and
  take the level of the strongest one; **no copies per cell** from parts per
  million; **a protein missing from a file was not measured**, which is not
  absence; and the isoform warning travels with every entry, because an edit
  lands in one isoform and not another.
* **Writing and erasing a mark** **[v2.4.0]** — `Epigenome::Writers`
  (DNMT3A-3L, CRISPRoff, CRISPRon, TET1-CD, LSD1, HDAC3, EZH2),
  `Design::MarkEdit` (CpG density in reach, how many sites the effect would
  need, guides around the aim, the durability choice), `Epigenome::Neighbourhood`
  (the genes inside a mark's spread and inside a contact domain) and
  `Epigenome::Binding` (where dCas9 binds, which is not where a nuclease cuts).
  The rules: **durability is the interval it was measured over, never
  permanence**; **heritable means mitotic**, never inherited by anyone's
  children, and transgenerational claims are carried as contested; **the genes
  inside the intervention are listed without being asked for**, because a mark
  spreads and a boundary is shared by its whole domain; **the CpG-count rule of
  thumb is reported as inferred** with the sentence saying what it rests on;
  and **binding gets no specificity score**, because a number there would be
  read as the nuclease score, which is the model this module replaces.
* **Epigenome editing, repression and activation** **[v2.3.0]** —
  `Epigenome::Effectors` catalogues nine effector domains with what each was
  shown to do and in what system, `Epigenome::Promoter` reads start sites from
  annotation and CAGE, and `Design::EpigenomeEdit` places an effector inside the
  window measured from the start site. The rules: **no fold-change is ever
  promised**; **no double-strand break is not no risk**, and every answer says
  so and names the risks that remain; **the safety gate runs in front of the
  plan**, before the biosample is looked up, so a germline context is refused as
  germline — imprinting and epigenetic inheritance are among the reasons that
  refusal exists, never a route round it; **a gene with several start sites is
  handed back to the user**, because the window is measured from whichever site
  their own cells use; and **an activator is offered at a distal element only if
  it was shown to work from one** (p300), while a repressor is, because it
  blocks what the element does.
* **Chromatin-aware guide design** **[v2.2.0]** — `Design::Chromatin` reads
  accessibility, nucleosome occupancy, repressive marks and CpG methylation at
  each candidate's own position and answers with a term between 0 and 1, the
  claims behind it and the alternatives for a flagged target. The rules: the
  term is **a column of its own beside the sequence score**, never folded into
  it on screen, because the two disagree often; the designer **refuses to rank
  for chromatin without a cell type**; a flagged candidate **stays in the
  table** with its reason; no efficiency in percent is given for a cell type
  nobody measured, and the term says in words that it is a heuristic of this
  project's own with the weights declared in `Design::Chromatin::COMPONENTS`.
  Methylation moves the term only for a nuclease whose recognition is
  methylation-sensitive — for SpCas9 it is reported, with what it does affect:
  cloning, where a methylation-sensitive restriction enzyme will not cut what
  the map says it will.
* **Chromatin and the epigenome** **[v2.1.0]** — `RbBioLab::Epigenome` reads
  histone marks and ChromHMM states, accessibility, per-CpG methylation with
  islands, shores, shelves and differentially methylated regions, contact
  domains and CTCF sites with motif orientation, candidate regulatory elements
  and their links, repeat families, and methylation clocks. The rules it holds
  to: the cell type is required everywhere and a missing one is refused by name
  rather than defaulted; a track measured in another biosample is refused, not
  averaged in; every claim goes out as an `Evidence::Claim` with one of five
  levels; a methylation level is never shown without the CpG count and the
  coverage behind it, and a region the assay did not cover is reported as not
  measured rather than unmethylated; a CTCF site without its strand is refused,
  because a convergent pair and a divergent pair are not the same site; an
  imprinting control region is flagged wherever one is touched, with the
  germline refusal repeated beside it; and a methylation clock is reported as
  the model's output, never as a biological age, a prognosis or a health
  claim. No track and no motif matrix ships with the application: the
  catalogue holds the source, its licence and where to fetch it.
* **The extended scope, modules 14 to 25** **[v2.0.2]** — ROADMAP.md plans
  thirteen further versions (v2.1.0 to v3.0.0) that add chromatin and the
  epigenome, the proteome, epigenome editing as a second modality, and the
  pipelines and interface they need. None of it is built. Two rules apply to
  all of it and are read back by `spec/rbbiolab/gui_plan_spec.rb`. First, the
  **cell type is the axis of every answer**: a chromatin or expression state is
  reported with the cell type it was measured in, and a query without one is
  refused by name rather than defaulted, because an answer from the wrong cell
  type looks exactly like the right one. Second, **every claim carries its
  evidence level** (`Evidence::Level`), so that molecular epigenetics is
  distinguishable in the interface and in every report from consumer
  "epigenetic biohacking". The existing refusals are carried in unchanged: the
  gate refuses a germline context for an epigenome edit exactly as it does for
  a nuclease — imprinting and epigenetic inheritance are described as a reason
  the refusal exists, never as a route around it — no human dose and no
  population pharmacology model of human patients is calculated, no sequence or
  licensed model is redistributed, and nothing is uploaded anywhere.
* `Render::Vulkan` **[v0.1]** — track renderer with headless PNG capture; the
  instanced GPU pipeline in **[v0.3.1]**, molecular viewer in **[v0.8]**.
* `Render::Device` **[v0.3]** — Vulkan device enumeration and selection through the
  installed loader with `Fiddle`: `available?`, `enumerate`, `select(prefer:)` and
  `diagnosis`, which says in one sentence why the renderer is where it is.
  Enumeration is read-only: it creates no logical device and no queue.

### Visual-test functions (see VISUAL.md)

* `Visual::Reporter#capture(kind, description, expected:)` — records one step of a
  sequence: writes the PNG, appends the entry to `sequence.json`.
* `Visual::Reporter#finding(severity, text)` — attaches an INFO / WARNING / ERROR
  finding to the current step.
* `Visual::Reporter#significant_frame_interval=` — *n* for render steps.
* `Visual::Reporter#describe_for_ai(step)` — renders the step as the review block
  specified in VISUAL.md §4.
* `Visual::Reporter#finish` — writes `report.md` and returns the run status; any
  ERROR makes the status `:failed`.
* `Visual::Diff.compare(baseline, actual, critical_regions:)` — perceptual
  comparison with the thresholds in VISUAL.md §5.
* `Visual::GuiHarness` **[v0.2]** — opens a real GTK4 window, performs the unit
  operations on it and photographs the display after each; adds an automatic ERROR
  finding for a blank frame or a failed capture, so a scenario cannot pass by
  photographing nothing.
