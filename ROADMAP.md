# ROADMAP

Each version adds a coherent slice of function; every version is releasable as a
Linux x86_64 AppImage. The Windows package was withdrawn in v1.2.1 and nothing
is built for it. Function-level descriptions live
in [KNOWLEDGE.md](KNOWLEDGE.md); visual-test rules in [VISUAL.md](VISUAL.md).

Legend: **[R]** Ruby core · **[N]** Rust native · **[G]** GTK4 GUI · **[V]** Vulkan renderer

---

## v0.1.0 — Foundation *(released)*

Skeleton that every later version builds on, plus a usable guide designer.

* **[R]** Sequence model: alphabet validation, reverse complement, GC content, melting temperature, sub-ranges with coordinates
* **[R]** FASTA reader/writer, minimal GenBank reader (LOCUS, FEATURES, ORIGIN)
* **[R]** Nuclease registry: SpCas9, SpCas9-VQR/VRER, SpRY, SaCas9, Cas12a — PAM grammar, spacer length, cut offset, blunt vs staggered ends
* **[R]** Guide finder: PAM scan on both strands, spacer extraction, coordinate mapping
* **[R]** Heuristic on-target score and CFD-style mismatch off-target score
* **[R]** Off-target scan over a reference slice, with pure-Ruby fallback
* **[N]** Rust C-ABI kernels: reverse complement, PAM scan, mismatch-tolerant off-target scan, multi-threaded
* **[R]** Safety gate v1: germline hard block, sensitive-gene flagging, BSL classification, research-use-only banner
* **[R]** Project model: project → construct → experiment → data → conclusion links, JSON persistence
* **[G]** GTK4 shell: project dashboard, sequence view, guide candidate table with sort/filter
* **[V]** Render layer behind `Render::Vulkan`: track scene model, headless PNG capture
  through a deterministic CPU rasteriser; Vulkan device selection lands in v0.3
  and the instanced GPU pipeline in v0.3.1
* **[R]** Visual-test reporter: PNG sequences with INFO / WARNING / ERROR findings
* CLI (`bin/rbbiolab`), RSpec unit tests, RuboCop + Clippy, Cucumber features, RDoc, AppImage and MSVC packaging scripts, CI

## v0.2.0 — Reference data, offline cache and the ribbon *(released)*

* **[R]** Source registry: every external dataset with its licence, attribution and
  restricted flag; nothing is redistributed, everything is fetched into the user's cache
* **[R]** On-disk cache with time-to-live, atomic writes, attribution metadata and an
  offline mode that refuses a miss by name instead of reaching for the network
* **[R]** Ensembl REST, NCBI E-utilities and UniProt clients: cache-first, rate-limited,
  with an injectable transport so the suite tests them without a network
* **[R]** Assembly registry (GRCh38, T2T-CHM13) with chromosome-name resolution across
  `chr11`, `11` and RefSeq accessions
* **[R]** GFF3 ingest: genes, transcripts, exons, CDS, UTRs and regulatory elements
* **[R]** VCF ingest with genotypes, zygosity and allele frequencies
* **[R]** Patient-variant overlay: a variant in the PAM or the seed region, or any indel
  under the site, invalidates a candidate; the candidate is reported as invalidated,
  never dropped, and heterozygous hits are flagged as allele-specific opportunities
* **[G]** Ribbon: the application's only top-level menu, declared as data in
  `Gui::Ribbon` and built into the GTK4 window; there is no menu bar
* **[G]** Window contents split into `Gui::MainWindow` so the visual harness can drive
  a real window: dashboard, sequence listing, sortable candidate table with the patient
  status column, off-target panel with mismatch positions, and the germline refusal panel
* **[V]** Genome browser track scene: annotations, candidates coloured by patient status,
  and patient variants in one view
* Visual scenarios driven against a real GTK4 window under Xvfb, with blank-frame
  detection; `rbbiolab cache` and the `--variants`, `--chromosome`, `--sample`,
  `--offline` options on the command line

## v0.2.1 — Remaining reference-data sources

* ClinVar / gnomAD / OMIM / HPO / MONDO lookup layer; GTEx, HPA and DepMap annotation
* 2-bit style local genome store **[N]**; **[V]** GPU-drawn coverage tracks

## v0.3.0 — Target selection and strategy *(released)*

* **[R]** Disease-mechanism classifier (`Design::Mechanism`): loss of function, gain of
  function, dominant negative, and an honest `uncertain` with the assay to run next;
  supplied functional evidence outranks the heuristics
* **[R]** Target model (`Design::Target`): eight cell types with tissue, ex vivo or
  in vivo mode, cell cycle, HDR competence, delivery formats and the share of the
  population that has to carry the edit
* **[R]** Strategy planner (`Design::Strategy`): point correction, exon skipping, gene
  addition, upregulation, regulatory edit, allele-specific knockout, silencing,
  knockout and RNA targeting, scored against the mechanism and the target cells, each
  with its cautions, risks and the version that designs it
* **[R]** Somatic-sufficiency analysis; the germline block runs before any strategy is
  produced, so a germline target yields no plan at all
* **[G]** Wizard steps 1–3 with the rationale panel, reached from the ribbon's Home tab;
  later steps are listed and disabled
* **[V]** Vulkan device enumeration and selection for real (`Render::Device`) through the
  installed loader with no binding gem; frames are still drawn by the deterministic CPU
  rasteriser, and the report says so
* `rbbiolab strategy` on the command line

## v0.3.1 — The instanced Vulkan pipeline

* **[V]** Instanced GPU pipeline — one draw call per track, one instance per lane —
  replacing the CPU rasteriser where a device was selected, with the rasteriser kept as
  the fallback and as the reference the visual baselines are compared against

## v0.4.0 — Full nuclease and editor design *(released)*

* **[R]** Base editors (`Design::BaseEditor`): ABE7.10, ABE8e, BE4max,
  evoAPOBEC1-BE4max, YE1-BE4, CGBE1, ABE8e-NG, SaBE4 — editing window, bystander
  editing, strand resolution, ranking by window position and purity
* **[R]** Prime editing (`Design::PrimeEditor`): pegRNA with a GC-tuned PBS, an RT
  template covering the edit plus homology, epegRNA 3' motifs (tevopreQ1, mpknot),
  and PE3 / PE3b nicking guides; substitutions, insertions and deletions
* **[R]** CRISPRa / CRISPRi and epigenome editing (`Design::Modulator`): VPR, SAM,
  KRAB, KRAB-MeCP2, p300, DNMT3A, TET1, placed by distance from the TSS, with
  tiling panels
* **[R]** Large insertions (`Design::Integrase`): Bxb1, Bxb1-GA and PhiC31; the
  PASTE-style two-step protocol and a pseudo-site scan
* **[R]** Repair-outcome prediction (`Design::RepairOutcome`): microhomology
  spectrum after Bae et al. 2014, blunt single-base insertion, and the frameshift
  probability
* **[R]** Scoring plug-in registry (`Scoring::Models`) and support for a supplied
  CFD matrix, so a licensed model can be used without this project shipping it
* **[G]** Ribbon: the Editors group is live and the wizard reaches its Editor step
* `rbbiolab editors`, `pegrna`, `modulate`, `insert` and `outcomes`

## v0.4.1 — Genome-wide and bulge-tolerant off-target search *(released)*

* **[N]** Bulge-tolerant Rust kernel: DNA bulges (the site has bases the guide does
  not) and RNA bulges (the guide has bases the site does not), best alignment per
  site and strand, with an identical pure-Ruby fallback the suite checks against it
* **[R]** `OffTarget.scan(..., max_bulge:)` — bulged hits are aligned against the
  guide before being scored, and carry a documented bulge penalty
* **[R]** `OffTarget.scan_file` — a genome read record by record in overlapping
  windows, so memory stays flat however large the FASTA is; hits carry their record
  and their position within it, and a site in two windows is reported once
* **[R]** Repair-outcome models behind the same plug-in API as the on-target models,
  so inDelphi or FORECasT can be installed locally without being reimplemented here
* `rbbiolab offtargets --genome` and `--max-bulge`

## v0.5.0 — Donors and in-silico cloning *(released)*

* **[R]** Donor design: ssODN, dsDNA, plasmid or AAV donor chosen by the size of
  the edit; asymmetric arms for an oligo and symmetric arms otherwise; silent
  re-cut blocking at the PAM first and the seed second; frame and splice-site
  checks; a vendor order line
* **[R]** Plasmid editor: sites on both strands and across the origin, digests
  with the ends each fragment carries, reading frames, and the short signatures
  a construct is recognised by
* **[R]** Codon optimisation with restriction-site removal, GC windows and
  homopolymer control, the protein held invariant
* **[R]** Virtual Golden Gate, Gibson and restriction cloning with junction
  checking; primer design for PCR, qPCR, Sanger and NGS amplicons from the
  nearest-neighbour model
* **[R]** Export: GenBank that reads back unchanged, SBOL 3, synthesis order
  sheets
* **[G]** Plasmid editor panel in the Construct tab of the ribbon; **[V]** the
  plasmid map drawn as tracks

## v0.5.1 — Plasmid editor, second pass

* **[V]** Circular plasmid map: the rasteriser draws arcs, so a construct is
  read as the ring it is, clockwise from twelve o'clock
* **[R]** Synthesis checks: hairpins found by anchoring the loop and growing the
  stem, maximal direct repeats, GC windows and homopolymer runs, scored as
  easy, moderate or hard
* **[R]** Parts catalogue: promoters, markers, linkers, terminators,
  regulatory elements and recombinase sites, each with its length, its source
  and its licence. **No part sequence ships with RbBioLab AI**: the bases come
  from the file the user supplies, and a sequence of the wrong length is
  refused
* **[R]** Cassette builder: a selection or expression cassette planned from the
  catalogue alone, with the payload budgets it fits and the attribution lines
  its parts need
* `rbbiolab cassette` and `rbbiolab structure`

## v0.6.0 — Delivery planning

* **[R]** Payload formats: RNP, mRNA + sgRNA, plasmid, each with how long the
  editor lasts and what that costs; guide chemistry (2′-O-methyl,
  phosphorothioate) attached to the formats that need it
* **[R]** LNP composer: the four-lipid composition, N/P ratio, particle size and
  route per target tissue, with the hepatic default stated as what it is and a
  warning that a non-hepatic target needs a fifth charged lipid
* **[R]** AAV planner: serotype tropism, the 4.7 kb packaging limit minus the
  ITRs, split-intein strategy over the limit, a refusal above what two capsids
  carry, and pre-existing immunity per serotype
* **[R]** Integrating vectors: risk tier raised in a self-renewing cell, the
  monitoring the clinical history made standard, and a pointer to a
  non-integrating route at the top tier
* **[R]** Ex-vivo electroporation calculator: protein and guide per million
  cells from published protocols, with the programme and cuvette each figure
  was measured with
* **[R]** Animal vector doses in vg/kg for mouse, rat, macaque and pig, from
  published studies, with the primate toxicity ceiling marked. **No dose for a
  person**: `Dose.systemic` and a human species both refuse, and the refusal
  says why the conversion is not RbBioLab AI's to make
* **[G]** Delivery tab of the ribbon with a planner panel; **[V]** the
  `delivery-planner` visual scenario
* `rbbiolab payload`, `aav`, `lnp`, `vector`, `electroporation`, `animal`

### Deferred from v0.6.0

* **Biodistribution lookup** — deferred here because the build environment's
  automated permission check refused the file. It landed in v0.11.1 as
  `Delivery::Biodistribution`.

## v0.7.0 — Validation and experimental data analysis

* **[R]** FASTQ reader, Phred+33 only: a file whose scores cannot be Phred+33 is
  refused by name rather than guessed at
* **[R]** Amplicon NGS pipeline: global alignment of each distinct read against
  the amplicon, a quantification window around the cut site, the indel
  spectrum, an allele table and the HDR / end-joining split. Every rate carries
  the number of reads it was measured on
* **[R]** Sanger traces read from ABIF (.ab1) or from an exported table, and
  TIDE decomposition by non-negative least squares over shifted control traces,
  with the fit quality and the upstream check reported beside the fractions
* **[R]** T7E1 / Surveyor quantification from band intensities, with the
  assay's usable range and its blind spots stated with the number
* **[R]** Empirical off-target importers for GUIDE-seq, CIRCLE-seq / CHANGE-seq,
  DISCOVER-seq and rhAmpSeq, and a comparison that separates confirmed
  predictions from the measured sites no prediction named
* **[R]** Structural events from split alignments: large deletions,
  translocations, inversions, chromosome loss and vector integration, with the
  statement that an amplicon rate on such a sample is an underestimate
* **[R]** p53 response, pre-existing immunity to the nuclease, and mosaicism,
  each saying what the result does not let you claim
* **[R]** Functional readouts: group means and spread, fold change, Welch's t
  and Hedges' g, with no p-value below three replicates
* **[G]** Validation tab of the ribbon with an amplicon report panel;
  **[V]** the `amplicon-report` visual scenario
* `rbbiolab amplicon`, `tide`, `cleavage`, `measured`, `structural`, `p53` and
  `readout`

### Not in v0.7.0

* **Chromothripsis** is named in the scope but not detected here. Calling it
  needs copy-number and breakpoint data across a whole chromosome, which is a
  different kind of input from the split alignments this version reads;
  `Structural` reports chromosome loss and leaves the rest to v0.8
* **Cas9 MHC epitope prediction** needs a licensed binding predictor.
  `Response.immunity` reports the measured pre-existing antibody and T-cell
  fractions from the literature instead, and no epitope is predicted here

## v0.8.0 — Modelling and simulation

* **[R]** PDB and mmCIF reader: atoms, residues, chains and per-residue
  confidence. Secondary structure is taken from the file's own records and
  never computed from coordinates
* **[R]** Structure clients for the RCSB Protein Data Bank (CC0 coordinates)
  and the AlphaFold database (CC BY 4.0), cache-first like every other source
* **[R]** Cas9–guide–DNA complex: the chains sorted by composition, the
  interface measured, the PAM-reading and catalytic residues named, and a
  threaded spacer reported as the same geometry with different letters
* **[R]** Hybridisation energy on the RNA:DNA table (Sugimoto et al. 1995),
  which is the one a guide against its target needs, and guide folding on the
  RNA:RNA table (Xia et al. 1998): the most stable single hairpin, stated as
  that and not as an ensemble free energy
* **[R]** Molecular-dynamics hand-off: coordinates, a run configuration and a
  note for GROMACS or OpenMM. **Nothing is simulated**, the force field assumed
  is written down, and the preparation the files still need is listed
* **[R]** Kinetics for an animal study: a one-compartment vector curve and a
  first-order product curve with the half-lives published studies measured,
  for planning when to sample. **No curve for a person**: a human species is
  refused, as it is throughout the delivery layer
* **[V]** Molecular viewer in the rasteriser: an orthographic projection with
  depth shading, coloured by chain, by element or by prediction confidence,
  with the `molecular-viewer` visual scenario orbiting a structure
* **[G]** Model tab of the ribbon
* `rbbiolab structure`, `complex`, `duplex`, `folding`, `dynamics`, `kinetics`
  and `view`

### Not in v0.8.0

* **QSP and population-pharmacology models** are named in the scope and are not
  here. A population model needs a human parameter distribution, which is the
  one thing this project will not build: `Kinetics` fits published animal
  curves and refuses a person, and a quantitative-systems model of a human
  patient would be that refusal undone by another name
* **Secondary-structure assignment** from coordinates (DSSP-style) is a
  separate piece of work; the reader uses the file's own HELIX and SHEET
  records and says when a file has none

## v0.9.1 — CRISPR-Gold and the regulatory path

Added at the owner's request on 2026-12-29: a non-viral delivery method for
somatic human gene therapy, with the law that governs it in Poland.

* **[R]** `Delivery::Gold` — the CRISPR-Gold particle (Lee et al. 2017,
  Nat Biomed Eng 1:889): Cas9 RNP and a single-stranded donor on a 15 nm gold
  core, delivered by local injection. Muscle and brain routes with the study
  behind each; a tissue with no study is marked plausible and unproven
* **[R]** The particle carries no viral genome and no GMO, and the published
  limits travel with it: local injection only, mouse data only, no human study
* **[R]** `Gold.animal_dose` — the published 6 mg/kg Cas9 scaled to one
  animal. **No dose for a person**, and no scaling between species
* **[R]** `Safety::Jurisdiction` — the EU instruments (1394/2007, 2001/83/EC
  Annex I Part IV, 536/2014) and the Polish acts on top of them (ustawa o
  badaniach klinicznych 2023, Prawo farmaceutyczne art. 38a), with the body
  that decides each step and the note that a non-viral formulation does not
  raise the GMO consent a viral vector needs
* **[R]** A germline design gets no path: Article 90(2) of Regulation (EU)
  536/2014, and the gate refuses it before a jurisdiction is consulted
* **[G]** CRISPR-Gold on the Delivery tab, Regulatory path on the Safety tab
* **[V]** `crispr-gold-plan` visual scenario
* `rbbiolab gold` and `rbbiolab legal`

### Not in v0.9.1

* **A compliance opinion.** The module maps the instruments; it does not say
  that a programme satisfies them, and it never will. That is a lawyer's work
  and a regulator's decision
* **A human dose.** Unchanged: the path leads to an authorised clinical trial,
  where the dose is set by a toxicology package and a physician

## v0.9.0 — ELN / LIMS and reproducibility

* **[R]** Versioned protocols (`Lab::Protocol`): a protocol is frozen once
  built and identified by the digest of its content, a change makes a new
  version that names the digest it supersedes, and a diff says which step
  changed. An experiment records the digest it followed, so a later edit
  cannot change what was done at the bench
* **[R]** Inventory (`Lab::Inventory`): plasmids, cell lines, oligos, strains
  and reagents, each kind with the fields it needs. Stock is the sum of its
  movements and never goes negative; a restock records its lot, and low stock
  and expired reagents are reported. A reagent with no expiry date is reported
  as undated rather than as fine
* **[R]** Sample and passage tracking (`Lab::Sample::Lineage`): population
  doublings derived from the split ratios rather than the passage count, the
  supplier's usual limit reported but never enforced, and STR and mycoplasma
  results with the validity window each has
* **[R]** Experiment register (`Lab::Register`): the counts a dashboard shows,
  the gaps in the graph — an open experiment, an unused construct, a data file
  with no checksum, a protocol digest nothing matches — and a re-read of every
  checksummed file against what is on disk
* **[R]** Sealed audit trail (`Lab::Audit`): each entry chained to the digest
  of the one before it, so an edited or removed entry breaks the chain at a
  named index. A correction is an appended entry that names what it supersedes,
  never an edit
* **[R]** Reproducible pipelines (`Lab::Pipeline`): Nextflow and Snakemake
  workflows, their configuration and a README. Images must be pinned by
  digest — a tag is refused — and a tool with no container is listed rather
  than left out. **Nothing is executed**
* **[R]** Report export (`Lab::Report`): HTML, and PDF through a small writer
  of this project's own, so an archive copy needs no library years later. A
  section with nothing behind it says so in the section
* **[G]** Notebook tab of the ribbon, with the Record, Protocols,
  Reproducibility and Report groups, and the notebook panel
* **[V]** `notebook-record` visual scenario: the record behind an experiment
  and the register's gaps
* `rbbiolab protocol`, `inventory`, `passages`, `register`, `pipeline`, `trail`
  and `report`

### Not in v0.9.0

* **A signature on the audit trail.** Sealing shows that a trail was changed
  after the fact; it says nothing about who wrote it. That needs a key the
  project would have to manage, and claiming more than the chain proves would
  be worse than claiming less
* **A multi-user LIMS server.** The record stays in the local project store,
  because genetic data is special-category data under the GDPR and a sync
  service is the one place it must not go without the owner deciding so

## v0.10.0 — Safety, ethics and law gate (complete)

* **[R]** `Safety::Gmo` — whether the work makes a genetically modified
  organism, and what follows: contained use or deliberate release, the
  category, the steps and the Polish authority. A viral vector is an organism;
  a ribonucleoprotein, an LNP and a CRISPR-Gold particle are not, and the
  module says that the clinical-trial regime still applies in full either way
* **[R]** `Safety::Consent` — the elements a consent record has to carry, each
  with what it is for; a use outside the consented purpose, an ageing consent
  and open-ended retention are reported rather than assumed away
* **[R]** `Safety::DataProtection` — genetic data as special-category data
  under Article 9(1) of the GDPR, the Article 9(2) ground the record actually
  supports, the obligations that follow (Article 30, the Article 35 impact
  assessment, Article 89 safeguards, retention, transfers), and the local-store
  guarantees stated as design properties
* **[R]** `Safety::Ethics` — which committee decides, on what basis, what the
  submission has to contain and what each document is for. Said on every
  submission: no answer is not an approval
* **[R]** `Safety::Programme` — what a development programme has to produce,
  stage by stage: GLP toxicology, GMP manufacturing, CMC with a potency assay
  that measures editing, the trial application (Regulation (EU) 536/2014 or an
  IND under 21 CFR Part 312, with RMAT and the other expedited routes named),
  first-in-human and long-term follow-up
* **[R]** `Safety::Packet` — the submission packet assembled from what the
  project holds, written as Markdown section by section, with the documents
  only the investigator can write left visibly missing. A refused design gets
  no packet, because there is nothing to submit
* **[R]** Curated oversight lists: every sensitive gene carries its reason and
  the kind of oversight it calls for (enhancement, trait, heritable pressure,
  oncogenic, risk of loss, therapeutic but watched)
* **[G]** Compliance group on the Safety tab and the compliance panel; each
  ribbon tab now scrolls and each panel is hosted in a scroller, so a wide tab
  or a long line can no longer push the research-use-only banner off screen
* **[V]** `compliance-packet` visual scenario
* `rbbiolab gmo`, `consent`, `privacy`, `committee`, `programme` and `packet`

### Not in v0.10.0

* **A compliance opinion, a legal opinion or an assurance that a package is
  sufficient.** The modules map what applies and report what is missing. A
  regulator, a committee and a lawyer decide the rest, and saying otherwise
  would be the most harmful thing this project could do
* **Automatic submission.** Nothing here files anything with anyone

## v0.11.1 — Animal biodistribution

* **[R]** `Delivery::Biodistribution` — where a vector went in a published
  animal study: the tissues in the order that study found them, with the
  species, route, time point and citation. It prints no quantitative tissue
  value of its own, because a figure carried out of its study is wrong in a way
  nobody can see; `measured` takes your own tissue table and returns each share
  with its denominator. A person is refused, as everywhere else in the delivery
  layer, and no pattern is inferred for a combination nothing was published for
* **[G]** Animal group on the Delivery tab (Animal dose, Biodistribution)
* `rbbiolab biodistribution --serotype AAV9 --species macaque`, and
  `--tissues liver=1200,heart=300` for your own measurements

## v0.11.0 — Translational path and project management

* **[R]** `Translate::Milestone` — the seven milestones from target selection to
  a first dose in a person, as a dependency chain rather than a schedule: what
  each one needs, the criteria it has to meet and the evidence its gate is
  judged on
* **[R]** `Translate::AnimalModel` — the models and, for each, both what it
  answers and what it cannot: a humanised mouse (NSG, NBSGW) says nothing about
  immunity, a macaque answers immunity and no human dose, a disease model
  (Townes, mdx, Fmr1) answers a phenotype. `gaps` reports the questions a
  programme's chosen models leave unanswered, and a person is refused as a model
* **[R]** `Translate::Toxicology` — the safety studies a first dose rests on,
  chosen from the delivery and the cells: general toxicity, a measured
  off-target assay in the treated tissue, large deletions and translocations,
  immunogenicity, insertional mutagenesis where the vector integrates,
  tumorigenicity where the cells are expanded or self-renewing, and gonadal
  sampling for a systemic product
* **[R]** `Translate::Decision` — the go / no-go gate with three outcomes, not
  two: missing evidence returns `insufficient_evidence` and outranks a
  failure, so silence is never read as a pass
* **[R]** `Translate::Estimate` — planning ranges in months, never a single
  figure, with the longest dependency path taken where milestones run in
  parallel; the statutory clocks of Regulation (EU) 536/2014 and 21 CFR 312.40
  cited to their articles; and no cost invented — quotes are added up and an
  unpriced stage leaves the total empty
* **[R]** `Translate::Dossier` — the clinical-trial application in the Common
  Technical Document's five modules, filled from the project's own records and
  with everything only the sponsor can write listed as outstanding. A refused
  design gets no dossier, and module 5 states that no human starting dose is
  calculated here
* **[G]** Programme tab on the ribbon (Path, Evidence, Planning) and the
  programme panel: the gates and what each waits on, the unanswered model
  questions, the planning range and the dossier's outstanding documents
* **[V]** `translational-path` visual scenario
* `rbbiolab milestones`, `gate`, `models`, `studies`, `estimate` and `dossier`

### Not in v0.11.0

* **A human starting dose, scaled or otherwise.** Module 5 says so in writing:
  the non-clinical package and the investigators justify the first dose
* **A programme budget.** No figure is printed that was not quoted to the
  project, and a programme with an unpriced stage gets no total
* **A project-management schedule.** The month ranges are planning ranges; a
  Gantt chart built on them would read as a commitment they cannot support

## v0.12.0 — Our own, where a licence forbids someone else's

Checked licence by licence on 2026-12-29, reading each project's own licence
file; the table is in THIRD_PARTY_LICENSES.md. Only three omissions in this
project are caused by a licence — ViennaRNA, inDelphi and NetMHCpan — and the
rest were engineering choices wearing a licence's clothes.

### Stage 1 — shipped in this version

* **[R]** `Model::SecondaryStructure` — secondary structure from the
  coordinates: the Kabsch and Sander (1983) electrostatic hydrogen-bond
  energy, the amide hydrogen placed along the preceding carbonyl, turns,
  helices (H, G, I), bridges and ladders (E, B) and turns (T). Checked against
  the depositor's own records on 1A8O (helices) and 2BEG (strands), where it
  agrees residue for residue. DSSP is BSD-2-Clause, so the licence was never
  the obstacle: carrying a C++ binary in an AppImage and an MSVC build was
* **[R]** `Model::Folding` — minimum-free-energy folding by the Zuker and
  Stiegler (1981) recursion with traceback, measured stacking parameters
  (Xia et al. 1998) and hairpin initiation (Mathews et al. 1999), and this
  project's own bulge, internal and multibranch penalties, each marked `own`
  in `PARAMETERS`. Every fold says that its absolute free energy is this
  parameter set's and not a measurement
* **[R]** A parameter table of your own goes to `Folding.mfe(stacks:)`, the
  same pattern as `Scoring::Models`: licensed or locally measured values are
  used without this project shipping them
* **[G]** RNA fold and Secondary structure on the ribbon's Model tab
* `rbbiolab mfe` and `rbbiolab secondary`

### Stage 2 — next, and feasible

* **Turner parameter import** — read a complete nearest-neighbour parameter
  file the user supplies, so an absolute free energy can be quoted where the
  user holds the table. The reader is ours; the table stays theirs
* **Partition function and base-pair probabilities** (McCaskill 1990) over the
  same recursion, which turns one structure into an ensemble and a dot plot
* **Bend and chirality codes** in `SecondaryStructure`, closing the last gap
  between this assignment and DSSP's output
* **Structure-aware guide ranking** — fold the spacer and the scaffold
  together and penalise a spacer that pairs into the scaffold, which is the
  practical reason to have a folder at all

### Stage 3 — feasible, later, and larger

* **Own repair-outcome model trained on public data** — the published
  measurement sets (for example the FORECasT and inDelphi training libraries,
  where their own data licences permit) rather than anyone's trained weights.
  It is a research project, not a release task, and it is listed so that the
  plug-in API is never mistaken for a permanent answer
* **Alignment kernel for long reads** — the Rust layer already does exact and
  bulge-tolerant search; a banded affine-gap aligner would remove the external
  aligner from the validation path

### Not feasible, and not planned

* **A protein structure predictor.** AlphaFold 2's parameters are CC BY 4.0,
  so the licence is not the obstacle — a training run and a genetic-database
  pipeline are. RbBioLab AI fetches predicted models from AlphaFold DB and says
  they are predictions
* **An MHC binding predictor.** NetMHCpan may not be shipped, and writing a
  replacement means training on immunopeptidomics data under their own terms.
  Nothing is predicted; measured pre-existing immunity is reported instead
* **A molecular dynamics engine.** GROMACS and OpenMM are both freely
  licensed; writing a third one is not a sensible use of this project.
  `Model::Dynamics` writes inputs and `Handoff#simulated?` stays false
* **A quantitative-systems or population-pharmacology model.** Out for the
  same reason as always: it would be the no-human-dose refusal undone

## v1.0.0 — Final release *(current)*

* **[R]** `RbBioLab::Plugins` — the plug-in API, frozen. Four extension points
  (on-target scoring, repair outcome, reference data, folding parameters),
  each stating what `register` takes, what the callable receives, what it must
  return and what happens when it returns something else. Within API version
  1.0 a point may gain optional arguments and nothing else; a breaking change
  needs a new major API version and both work for one release. What is **not**
  promised is written down too: built-in scores, the wording of notes, and the
  private methods behind a registry
* **[R]** `Project::Upgrade` — the upgrade path for project files. Schema 1 is
  migrated to 2 on open, the migration is appended to the project's own audit
  trail, and nothing on disk changes until the project is saved. A file from a
  *later* version is refused outright rather than opened and silently stripped
* **[R]** Project schema 2: the file records the release that wrote it, and
  the design's keys survive the round trip through JSON, which is the bug
  class that made a loaded project behave differently from one in memory
* **[G]** The Model tab's fold panel and the Reference data tab's source list,
  so every ribbon tab now has a panel and a visual scenario; sequence and
  dot-bracket lines are set in a fixed-width face, because a structure line
  that does not align under its sequence is a misleading picture
* **[V]** `rna-fold` and `reference-sources` scenarios; 21 scenarios in all,
  and from this version every ribbon tab must have one
* **[P]** `rake bench` — the performance harness, with a floor for each
  measurement and the machine printed beside the numbers. On the reference
  container, over repeated runs: 30 to 36 Mb/s for a genome scan through the
  native kernel and 0.3 to 0.4 Mb/s through the pure-Ruby fallback, and the
  report says which one ran and on what machine
* **[P]** Reproducible builds: one timestamp for every staged file from
  `SOURCE_DATE_EPOCH` or the commit, a fixed umask, and `SHA256SUMS` over the
  staged tree. `packaging/verify.sh` builds twice and compares the manifests —
  checked here, 150 files, identical digests
* **[P]** Signing is explicit: with `RBBIOLAB_SIGNING_KEY` the AppImage gets a
  detached GPG signature, with `RBBIOLAB_SIGNING_CERT` the Windows launcher is
  Authenticode-signed, and without them each build says in plain words that it
  is unsigned

### Not in v1.0.0

* **Signed artefacts from this repository.** Signing needs the project
  owner's key, which lives with the owner and not in a build container. The
  scripts sign when a key is given and say loudly when none is
* **A published Windows build.** The MSVC script is complete and was not run
  here: this container is Linux, and claiming a tested Windows build would be
  claiming something nobody checked

## v1.0.1 — Releases that build themselves

* **[P]** `.github/workflows/release.yml` — a version tag builds both artefacts
  on hosted runners, checks reproducibility by building the Linux tree twice
  and comparing the digests, signs where a key is configured, and leaves a
  draft release with the artefacts and their digests for a person to publish.
  A tag that disagrees with `lib/rbbiolab/version.rb` fails the run
* **[P]** Signing from repository secrets, never faked: the AppImage script
  takes a passphrase from the environment for a machine with no terminal and
  verifies the signature it wrote; a run with no key says in the job summary
  and in the release notes that the artefact is unsigned
* **[P]** `RELEASING.md` — the secrets and the repository settings that only
  the owner can add, with what happens without each one
* **[P]** CI builds the staged tree twice on every pull request and runs
  `rake bench`, so reproducibility and the performance floors are checked
  rather than remembered
* **[R]** `spec/rbbiolab/release_workflow_spec.rb` — the workflow's promises
  read back from the file: a draft rather than a release, write access only in
  the publishing job, signing material removed whatever happens, no secret
  printed into a log, and every secret it reads documented

### Still not promised

* **A tested Windows build.** The job runs on a Windows runner, but the
  launcher is packed only where `ocra` installs; where it does not, the
  artefact is the staged folder and the notes say so instead of promising an
  `.exe`
* **Reproducibility on Windows.** The script writes the same kind of manifest;
  no job compares two Windows builds yet

## v1.0.2 — Packages that carry their own interpreter

* **[P]** The AppImage bundles the Ruby interpreter, its standard library, the
  GUI gems, the GTK4 libraries and the typelibs, and `AppRun` runs the
  interpreter inside the image. v1.0.1 ran `exec ruby` and died on any host
  without one, which is most of them: `AppRun: exec: ruby: not found` on
  Bazzite. The graphics stack stays the host's, deliberately
* **[P]** The Windows package carries a portable Ruby pinned by SHA-256, the
  GUI gems built against the build machine's MSYS2 toolchain, and the GTK4
  DLLs those load, so nothing is expected on the machine it installs on
* **[P]** `packaging/windows/installer.iss` — a per-user Inno Setup installer
  with shortcuts, an uninstaller and the research-use-only notice on its first
  page, in place of the `ocra` launcher that never built
* **[P]** `packaging/smoke.sh` — runs the staged tree with no interpreter on
  `PATH`, in CI on every pull request and in the release workflow before
  publishing. The bug it catches is the one a unit test cannot see
* **[R]** `spec/rbbiolab/packaging_spec.rb` — the launcher may not call a bare
  `ruby`, and both packages must stage the interpreter and the executable where
  it can find its own library

### Still not promised

* **A tested Windows installer.** It is built and signed by the Windows job on
  a Windows runner; nobody here has installed it on a Windows desktop, and the
  notes say so rather than implying otherwise
* **Reproducibility on Windows.** The script writes the same kind of manifest;
  no job compares two Windows builds yet

## v1.0.3 — The image really does carry its interpreter

* **[P]** `AppRun` and the Windows launchers name the bundled standard library
  on `RUBYLIB`. A Ruby built without `--enable-load-relative` looks for its
  standard library under the prefix it was built in, which exists only on the
  build machine: 1.0.2 started its interpreter and then could not load `json`
* **[P]** `packaging/smoke.sh` hides the build machine's interpreter in a
  private mount namespace, so the test no longer passes because of something
  that is only true where it runs. It reproduces 1.0.2's failure and passes on
  1.0.3. Where the kernel refuses the namespace it says, loudly, that the run
  proves less

## v1.1.2 — The Windows package's window starts

* **[P]** A dependency is staged from MSYS2 whenever MSYS2 holds a library of
  that name. Staging only what `ldd` resolved under `/ucrt64/bin` left the GTK
  libraries beside RubyInstaller's older copies of what they load, and
  `cairo.so` died on the user's machine with "the specified procedure could not
  be found"
* **[P]** The build compares every staged library with the one the gems were
  built against and fails on a mixture, because the fault cannot show on the
  build machine, where the missing half is still on PATH
* **[R]** A library that is installed and will not load no longer answers
  "install the gem group 'gui'"

## v1.1.0 — The ribbon does something

* **[G]** Every ribbon button is connected to a command and every press
  answers on a new status line. Ten commands run with what the application
  already has; the rest say what they need and name the command line that
  does the work today
* **[G]** `Gui::Commands` holds one entry per ribbon command, and
  `Gui::CommandHost` gives the window the press, the button registry and the
  status line. A command added to the ribbon with no answer fails a spec
* **[G]** One panel at a time: a second panel used to stack under the first
* **[V]** `ribbon-commands` — all 81 buttons pressed through the widget's own
  `clicked` signal, with an ERROR for any that answers nothing. 22 scenarios
  in all

### Still not promised

* **The window is not the command line.** Most commands still need a file or a
  question answered, and say so instead of pretending. Opening files from the
  window, and saving a project from it, are the next versions' work

---

# The complete GUI

Everything the application can do, it can do from the command line; the window
can do about a tenth of it. These versions close that gap. The target is
**parity**: for every command in `RbBioLab::CLI::COMMANDS` there is a window
that takes the same inputs, shows the same answer and carries the same
refusals, and the command line keeps working unchanged beside it.

The plan is written as windows rather than as buttons because the ribbon is
already complete — v1.1.0 connected all of its buttons. What a button is
missing is the window it should open.

## How the windows are built

Three pieces carry every window, and they are v1.2.0's whole content. Without
them each of the sixty-six windows would be hand-written, and they would drift
apart.

* **`Gui::Document`** — what the window currently has open: a project, a target
  sequence, a reference, a patient VCF, a guide set, a construct. A command
  window reads its inputs from the document and writes its result back, so the
  guide designer's selected guide is the off-target scanner's input without the
  user naming it twice. The command line passes the same values as flags.
* **`Gui::Form`** — a parameter form generated from the flag declarations in
  `CLI::Options`, which become a shared table of name, type, default, choices
  and help text. A flag is declared once and appears in both front ends: a new
  flag gets its field in the window for free, and a flag without a field fails
  a spec. Field kinds: text, number, bases, choice (from the domain's own list
  of nucleases, serotypes, species, enzymes, hosts), file, directory, flag.
* **`Gui::Result`** — the answer views: a sortable table, a keyed report, a
  sequence strip, a map canvas, a structure canvas, a chart, and the raw JSON
  the `--json` flag prints. Every view carries the rationale sentences the
  domain layer attaches, because that text is the product.

A command window is then a `Form` over a command's parameters and a `Result`
over its answer, declared in one place, and the ten commands that already run
from the ribbon become ordinary cases of it.

## v1.2.1 — Linux only

* **[P]** The Windows package is withdrawn (Łukasz, 2026-12-29). The `windows`
  job is gone from the release workflow and `packaging/windows/` is deleted:
  nothing is built, signed or promised for Windows, and the release notes say
  so. It was carried for four versions and never started on the one desktop
  that tried it; a half-kept package promise is worse than none
* **[R]** Nothing refuses the platform. RbBioLab AI still runs on Windows from
  a source checkout with the gems installed — what ended is the package

## v1.2.0 — Files, the project and the form framework *(released)*

* **[R]** **[P]** `RbBioLab::Parameters`: all 121 inputs declared once — key,
  flag, argument, kind, help, default, allowed choices. The command line's
  parser and its help text are built from it, and so are the window's fields,
  so neither front end can ask for something the other does not understand.
  Writing it turned up three flags that named two things each: `--sample`,
  `--cells` and `--evidence`, now `--trace`, `--cell-count` and
  `--evidence-file`
* **[G]** `Gui::Document`: the project, the sequence, the reference, the
  patient VCF, the annotations and the choices made so far, kept under the keys
  the command line names them by
* **[G]** Open FASTA, Open GenBank, GFF3, VCF, Open project and Save do
  something. The chooser is held by the window rather than built into the
  command, so a visual scenario presses the real button and everything after
  the choice is the code the user runs
* **[G]** `Gui::Form` and `Gui::Result`: a command's parameters and its answer,
  both as models with no widgets, so what a window asks and what it shows can
  be checked without a display
* **[G]** `Gui::Work`: a long command on a thread of its own, handed a token it
  is expected to look at, so Cancel stops the work and not only the listening
* **[G]** Errors arrive in the window as the sentences the domain layer wrote,
  never as a backtrace
* **[V]** `open-and-save`, `command-form`. 24 scenarios in all

### Still not promised

* **Nineteen of the ribbon's commands carry out their work; the rest still say
  what they need.** The windows for them are v1.3.0 and after
* **No recent-files list, and no Save As yet.** Save writes back to where the
  project came from, and asks once where it has nowhere to write

## v1.3.0 — Target and design windows *(released)*

Covers `strategy`, `guides`, `offtargets`, `outcomes`, `editors`, `pegrna`,
`modulate`, `insert`. Eleven commands of the Home and Design tabs open a window
and answer in it; 30 of the ribbon's commands now carry out their work.

* **[G]** **Target** — gene, consequence, inheritance, zygosity, cell type,
  evidence; the mechanism classification with its `:uncertain` verdict shown as
  a verdict, not as a blank; the ranked strategies with the sentences behind
  each
* **[G]** **Guide designer** — the candidate table, sortable by any score
  column, each row openable to its score breakdown and its variant notes;
  selecting a guide puts it in the document
* **[G]** **Off-target scanner** — a reference or a whole genome, mismatch and
  bulge budgets, a progress bar over the records, the aligned site beside the
  guide for every hit
* **[G]** **Repair outcomes**, **Base editor**, **Prime editor**, **Modulator**,
  **Integrase** — one window each, every model's `model_version` on the result
  so a built-in heuristic is never mistaken for a licensed predictor
* **[G]** **Wizard** — opens on the plan the form just built, instead of
  saying it needs one
* **[G]** `Gui::DesignWindows` holds what each window asks for and what it
  answers; the runner calls the same domain code the command line calls, so
  the two front ends cannot drift into answering differently
* **[V]** `design-guides`, `design-offtargets`, `design-editors`. 27 scenarios
  in all

### Still not promised

* **A score breakdown behind a row.** The table shows the scores; opening a row
  to see what each rests on is later work
* **No progress bar over the records.** A genome scan runs off the main loop
  and can be cancelled, but it reports only when it is done

## v1.4.0 — The construct studio *(released)*

Covers `donor`, `plasmid`, `digest`, `assemble`, `primers`, `optimise`,
`cassette`, `synthesis`, `export`. Nine more commands open a window; 39 of the
ribbon's commands carry out their work. The ribbon gained the two buttons it
was missing, Cassette and Synthesis difficulty, so it now holds 81.

* **[G]** **Donor designer** — homology arms, silent blocking changes, the ssODN
  or plasmid form, with the edit it repairs towards
* **[G]** **Plasmid map** — features, enzyme sites on both strands, selection
  linked to the sequence strip; drawn circular once the instanced pipeline of
  v0.5.1 lands, linearised until then, and the window says which it is
* **[G]** **Digest**, **Assembly planner** (junction by junction, with the
  bottom-strand rebuild that a flipped fragment needs), **Primer designer**,
  **Codon optimiser** (with the sites no synonym can remove), **Synthesis
  difficulty**, **Cassette builder** — and the parts catalogue shown as what it
  is: length, source and licence, with the bases coming from the user's file
* **[G]** **Export** — GenBank, FASTA, SBOL, order sheet
* **[V]** `construct-donor`, `construct-map`, `construct-cassette`. 30
  scenarios in all

### Still not promised

* **The ring.** The map is drawn as a line and says so; the circular drawing
  needs the instanced pipeline
* **No drag on the map.** Features are listed and selectable, not dragged

## v1.5.0 — Delivery windows *(released)*

Covers `payload`, `aav`, `lnp`, `gold`, `vector`, `electroporation`, `animal`,
`biodistribution`, `legal`. Nine more commands open a window; 46 of the
ribbon's commands carry out their work.

* **[G]** **Payload planner**, **AAV capacity**, **LNP**, **CRISPR-Gold**,
  **Integrating vector**, **Electroporation** — each with the published study
  behind its numbers
* **[G]** **Animal dose** — species, route, weight; the window refuses a human
  species in the same words as `Delivery::Animal`, and the refusal is part of
  the window, not a dialog that can be dismissed. **No window of this
  application calculates a dose for a person**
* **[G]** **Biodistribution** — the tissue order a published study found, with
  its citation, and no quantitative tissue value of our own
* **[G]** **Regulatory path** — already runs; gains the jurisdiction picker and
  keeps saying on every answer that it is a map of the statutes, not legal
  advice
* **[V]** `delivery-planner-window`, `delivery-animal-refusal`. 32 scenarios
  in all

### Still not promised

* **No comparison between routes.** Each window answers for the route it was
  asked about; putting two side by side is later work
* **No dose for a person, in any window, ever.** This is not a gap to fill

## v1.6.0 — Validation windows *(released)*

Covers `tide`, `cleavage`, `amplicon`, `measured`, `structural`, `p53`,
`readout`. Seven more commands open a window; 53 of the ribbon's commands
carry out their work.

* **[G]** **Sanger import** — the ABIF trace drawn, the TIDE decomposition
  beside it, the fit quality printed, and a sample whose trace disagrees
  upstream of the cut refused in the window
* **[G]** **Cleavage assay**, **Amplicon NGS** (the editing rate always beside
  the read count behind it), **Measured rates**, **Structural variants** (an
  unsplit read read as an unsplit read), **p53 response**, **Readout**
* **[G]** Charts through `Gui::Result`, not a new plotting stack
* **[V]** `validation-amplicon`, `validation-sanger`. 34 scenarios in all

### Still not promised

* **The trace is not drawn.** The decomposition and its fit are shown as
  numbers; the chromatogram under them is later work
* **No batch.** One run at a time, because a table of runs needs a project
  view that does not exist yet

## v1.7.0 — Model windows *(released)*

Covers `structure`, `complex`, `duplex`, `folding`, `mfe`, `secondary`,
`dynamics`, `kinetics`, `view`. Nine more commands open a window; 62 of the
ribbon's commands carry out their work.

* **[G]** **Structure** — read a PDB or mmCIF file, or fetch one; chains,
  residues, atoms, mean confidence, and the notes
* **[G]** **Viewer** — the existing molecular viewer gains selection, chain
  colouring and a residue readout
* **[G]** **Complex**, **Hybridisation** (RNA:DNA table), **Folding / MFE /
  Secondary structure** — the dot-bracket line drawn under its sequence in the
  monospace style the panels now load, every fold still saying that the
  absolute ΔG is not a measurement
* **[G]** **Dynamics** — writes GROMACS and OpenMM inputs and says plainly that
  nothing was simulated
* **[G]** **Kinetics** — refuses a human species, as the module does
* **[V]** `model-structure-window`, `model-folding-window`. 36 scenarios in
  all

### Still not promised

* **The viewer does not select yet.** It draws, colours by chain and writes a
  PNG; picking a residue in the image is later work
* **Nothing is simulated, in any window.** This is a hand-off, not an
  engine

## v1.8.0 — Notebook, reproducibility and reports *(released)*

Covers `protocol`, `inventory`, `passages`, `register`, `pipeline`, `trail`,
`report`. Seven more commands open a window; 69 of the ribbon's commands
carry out their work.

* **[G]** **Protocol editor** — steps, revisions, the SHA-256 that identifies a
  frozen version, and the experiment that recorded it
* **[G]** **Inventory** — stock as the sum of its movements, never negative;
  add, consume, locate, lot and expiry
* **[G]** **Passages** — population doublings from the split ratios
* **[G]** **Register** — the project graph, and where it is incomplete, as a
  drawing rather than a list
* **[G]** **Pipeline writer** — Nextflow or Snakemake, images pinned by digest,
  and nothing executed from the window
* **[G]** **Audit trail** — seal and verify; the window shows that a trail was
  changed and does not claim to show who changed it
* **[G]** **Report export** — HTML or PDF through the project's own writer
* **[V]** `notebook-inventory`, `notebook-trail`. 38 scenarios in all

### Still not promised

* **The register is a table, not a drawing.** The graph view needs the
  instanced pipeline, as the plasmid ring does
* **No one is named by a seal.** Attribution needs a signature, which this
  does not have, and a window that implied otherwise would be worse than no
  window

## v1.9.0 — Safety, law and programme windows (released)

Covers `safety`, `gmo`, `consent`, `privacy`, `committee`, `packet`,
`programme`, `milestones`, `gate`, `models`, `studies`, `estimate`, `dossier`.

Nine of these already answer from the ribbon. Here they become windows that
take the project's own record and say what is missing from it.

* **[G]** **Safety gate** — run against the open design, every flag with its
  reason; a germline design is refused here as it is everywhere, and no setting
  in this window can change that
* **[G]** **GMO**, **Consent** (the six elements checked one by one),
  **Privacy** (where the genetic data sits and on what ground; it sits in the
  local project store and the window does not offer to send it anywhere),
  **Committee**, **Packet**
* **[G]** **Programme**, **Milestones**, **Gate**, **Animal models** (with what
  each model cannot answer), **Safety studies**, **Estimate** (in ranges, with
  no cost we were not quoted), **Dossier** (the five CTD modules, with what only
  the sponsor can write left outstanding)
* **[G]** None of these windows gives a compliance opinion, a legal opinion or
  an assurance that a package suffices, and none files anything with anyone
* **[V]** `safety-gate-window`, `safety-compliance`

## v2.0.0 — Parity (released)

* **[G]** Every command in `COMMANDS` has a window. A command added to the CLI
  without a window fails a spec, the way a ribbon command without an answer
  does now
* **[G]** `cache`, `capabilities` and `version` become the window's own
  **Reference data**, **Capabilities** and **About** windows; `gui`, `help` and
  the flags belong to the front end itself
* **[G]** Keyboard access to every command, and a preferences window for the
  offline mode, the cache directory and the plug-in registries
* **[V]** `keyboard-access`, `application-windows`, and the whole visual suite
  re-run with each window driven through its own controls

### Window inventory

One row per window, with the commands it covers. Sixty-six commands, sixty-five
windows: the plan began by grouping commands behind shared windows, and the
build mostly gave each its own, which is why `Gui::Windows::COVERS` rather than
this table is what the parity spec reads. The two agree, and a spec checks
that too.

| Window | Version | Commands |
| --- | --- | --- |
| Open / Save | v1.2.0 | *(the file flags of every command)* |
| Target | v1.3.0 | `strategy` |
| Guide designer | v1.3.0 | `guides` |
| Off-target scanner | v1.3.0 | `offtargets` |
| Repair outcomes | v1.3.0 | `outcomes` |
| Base editor | v1.3.0 | `editors` |
| Prime editor | v1.3.0 | `pegrna` |
| Modulator | v1.3.0 | `modulate` |
| Integrase | v1.3.0 | `insert` |
| Donor designer | v1.4.0 | `donor` |
| Plasmid map | v1.4.0 | `plasmid`, `digest` |
| Assembly planner | v1.4.0 | `assemble`, `cassette` |
| Primer designer | v1.4.0 | `primers` |
| Codon optimiser | v1.4.0 | `optimise`, `synthesis` |
| Export | v1.4.0 | `export` |
| Delivery planner | v1.5.0 | `payload`, `aav`, `lnp`, `gold`, `vector`, `electroporation` |
| Animal dose | v1.5.0 | `animal` |
| Biodistribution | v1.5.0 | `biodistribution` |
| Regulatory path | v1.5.0 | `legal` |
| Sanger import | v1.6.0 | `tide`, `cleavage` |
| Amplicon NGS | v1.6.0 | `amplicon`, `measured`, `structural` |
| Response | v1.6.0 | `p53`, `readout` |
| Structure | v1.7.0 | `structure`, `complex` |
| Viewer | v1.7.0 | `view` |
| Energetics | v1.7.0 | `duplex`, `folding`, `mfe`, `secondary` |
| Simulation | v1.7.0 | `dynamics`, `kinetics` |
| Notebook | v1.8.0 | `protocol`, `inventory`, `passages`, `register` |
| Reproducibility | v1.8.0 | `pipeline`, `trail` |
| Report | v1.8.0 | `report` |
| Safety and compliance | v1.9.0 | `safety`, `gmo`, `consent`, `privacy`, `committee`, `packet` |
| Programme | v1.9.0 | `programme`, `milestones`, `gate`, `models`, `studies`, `estimate`, `dossier` |
| Reference data | v2.0.0 | `cache` |
| Capabilities | v2.0.0 | `capabilities` |
| About | v2.0.0 | `version` |

`gui` and `help` have no window of their own: the first is how the window
starts and the second is the command line's own summary.

### Still not promised, after all of this

* **The window will not be faster than the command line for a batch.** A
  hundred loci is a shell loop, and the manual will say so
* **No window scripts another program.** The pipeline writer writes a workflow
  for someone else to run
* **No window sends the project anywhere.** Genetic and patient data stays in
  the local project store, and there is no upload button to add later
