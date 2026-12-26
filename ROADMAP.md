# ROADMAP

Each version adds a coherent slice of function; every version is releasable as an
AppImage (Linux) and an `.exe` (Windows / MSVC). Function-level descriptions live
in [KNOWLEDGE.md](KNOWLEDGE.md); visual-test rules in [VISUAL.md](VISUAL.md).

Legend: **[R]** Ruby core · **[N]** Rust native · **[G]** GTK4 GUI · **[V]** Vulkan renderer

---

## v0.1.0 — Foundation *(current)*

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
  through a deterministic CPU rasteriser; Vulkan device selection and the
  instanced GPU pipeline land with the genome browser in v0.2
* **[R]** Visual-test reporter: PNG sequences with INFO / WARNING / ERROR findings
* CLI (`bin/rbbiolab`), RSpec unit tests, RuboCop + Clippy, Cucumber features, RDoc, AppImage and MSVC packaging scripts, CI

## v0.2.0 — Reference data and offline cache

* Ensembl REST, NCBI E-utilities and UniProt clients with on-disk cache and rate limiting
* GRCh38 / T2T-CHM13 assembly registry; 2-bit style local genome store **[N]**
* GFF3 ingest: genes, transcripts, isoforms, exons, UTRs, regulatory elements
* VCF ingest; patient-variant overlay onto candidate guides (PAM and seed SNP invalidation)
* ClinVar / gnomAD / OMIM / HPO / MONDO lookup layer; GTEx, HPA, DepMap annotation
* **[G]** Genome browser track view; **[V]** GPU-drawn coverage and annotation tracks

## v0.3.0 — Target selection and strategy

* Disease-mechanism classifier: loss-of-function, gain-of-function, dominant negative
* Strategy planner: knockout, point correction, knock-in, silencing, overexpression, exon skipping, allele-specific editing
* Target tissue / cell type model; ex vivo (HSPC, T cell) vs in vivo mode
* Somatic-sufficiency analysis; germline block enforced at strategy level
* **[G]** Wizard step 1–2 with rationale panel

## v0.4.0 — Full nuclease and editor design

* Base editors (ABE, CBE): editing window, bystander editing, off-target deamination
* Prime editing: pegRNA (PBS, RT template, epegRNA 3′ motifs), PE3/PE5 nicking guides
* CRISPRa / CRISPRi and epigenome editing: dCas9-VPR, KRAB, TSS-relative placement
* Large insertions: PASTE, Bxb1, prime editing + recombinase
* High-fidelity variants (eSpCas9 1.1, HiFi, Hypa), nickase pairs
* Scoring plug-ins: Rule Set 2/3, DeepSpCas9, CFD, Cas-OFFinder/CRISPRitz-style search, repair-outcome prediction (inDelphi, FORECasT) with frameshift probability
* **[N]** GPU/multi-core genome-wide off-target scan

## v0.5.0 — Donors and in-silico cloning

* Donor design: ssODN vs dsDNA vs AAV donor, homology-arm length and asymmetry, silent re-cut blocking mutations, selection cassettes, frame and splice-site awareness
* Plasmid editor: maps, restriction sites, ORFs, promoters (U6, H1, tissue-specific, inducible), polyA, WPRE, ITR
* Codon optimisation, restriction-site removal, GC and secondary-structure control
* Virtual Golden Gate / Gibson / restriction cloning; primer design (PCR, qPCR, Sanger, NGS amplicon)
* Export: GenBank, SBOL, synthesis order sheets (oligo, gBlocks)
* **[G]** Circular and linear plasmid editor; **[V]** GPU-drawn plasmid map

## v0.6.0 — Delivery planning

* Payload formats: RNP, mRNA + sgRNA with chemical modifications (2′-O-Me, phosphorothioate), plasmid
* LNP composer: lipid composition, N/P ratio, hepatic tropism, repeat dosing
* AAV planner: serotype tropism, ~4.7 kb packaging limit, split-intein strategies, pre-existing immunity
* Lenti/retrovirus: integration and genotoxicity risk, insertion-site profile
* Ex vivo electroporation and transfection calculators; biodistribution model

## v0.7.0 — Validation and experimental data analysis

* T7E1 / Surveyor; TIDE / ICE from Sanger electropherograms
* Amplicon NGS pipeline (CRISPResso2-style): editing efficiency, indel spectrum, allele table, HDR vs NHEJ
* Empirical off-target: GUIDE-seq, CIRCLE-seq / CHANGE-seq, DISCOVER-seq, rhAmpSeq importers
* Structural events: large deletions, translocations, chromosome loss, chromothripsis, vector integration
* p53 response, immunogenicity (Cas9 MHC epitopes, pre-existing antibodies), mosaicism
* Functional readouts: expression, protein, phenotype, scRNA-seq summaries

## v0.8.0 — Modelling and simulation

* Structures from PDB and AlphaFold; Cas9–gRNA–DNA complex model
* Hybridisation energetics and gRNA secondary structure; molecular-dynamics hand-off
* PK/PD and QSP dose models; population-pharmacology models
* **[V]** Vulkan molecular viewer

## v0.9.0 — ELN / LIMS and reproducibility

* Versioned protocols; inventory (plasmids, cell lines, oligos, strains); sample and passage tracking
* Experiment register and the project → construct → experiment → raw data → conclusion graph
* Reproducible pipelines (Nextflow / Snakemake, containers); full audit trail
* PDF / HTML report export

## v0.10.0 — Safety, ethics and law gate (complete)

* Biosafety classification (BSL-1/2), GMO rules, committee submission packets
* Somatic vs germline separation with curated sensitive-gene and enhancement lists; sequences requiring oversight flagged
* Consent, bioethics committee workflow, genetic-data protection (GDPR special category)
* Regulatory path: EU/EMA ATMP, FDA (IND, RMAT), GLP toxicology, GMP manufacturing, CMC documentation, batch-release specifications

## v0.11.0 — Translational path and project management

* Milestones from target selection to clinical trial; animal models (humanised mice, NHP)
* Toxicology and tumorigenicity studies; go / no-go criteria; cost and time estimation; submission dossiers

## v1.0.0 — Final release

* All 13 domains feature-complete and documented; plug-in API frozen
* Full visual-test coverage per VISUAL.md; performance targets met on genome-wide scans
* Signed AppImage and MSVC `.exe` releases, reproducible builds, upgrade path for project files
