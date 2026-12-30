# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and
this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Documentation in this file is licensed under CC BY-SA 4.0
(`SPDX-License-Identifier: CC-BY-SA-4.0`).

## [Unreleased]

## [3.6.0] - 2026-12-30

Ten published somatic-therapy projects for inherited human diseases, run
through the window from the first button to the last on loci fetched in that
run, and module 28, which answers the splicing questions two of them turn on.

Every project in this version is somatic. The germline refusal is untouched,
no window gives a dose for a person, and no patient's sequence is in the
repository: each disease allele is derived from the public reference assembly
by the change its paper reports, recorded in `examples/human/provenance.json`.

### Added

- `RbBioLab::Splicing::Sites` — the 5' donor and 3' acceptor consensus scanned
  over a locus on both strands, each match reported with how many consensus
  positions it keeps and whether the invariant dinucleotide is there. A motif
  scan, not a splice-site predictor, and every answer says so.
- `RbBioLab::Splicing::Change` — an allele beside its reference, in splice
  sites gained and lost, compared by what each match reads rather than by
  position so that an allele of another length can be compared too.
- `RbBioLab::Splicing::Skipping` — the arithmetic of leaving exons out: what
  the reading frame does, which exons end up next to each other, and the
  distinction between the exons a deletion has already removed and the ones a
  treatment would remove as well.
- Commands `splice`, `cryptic` and `skipping`, and three windows in a new
  Splicing group of the Design tab.
- `SpCas9-NRCH` in the nuclease catalogue (Miller et al. 2020) and
  `ABE8e-NRCH` in the base-editor catalogue (Miller et al. 2020; Newby et al.
  2021), which is what brings an adenine editor to the sickle codon of HBB.
- Base-editor designs now name the substrates in the four protospacer
  positions either side of the catalogued window, with the sentence that the
  window is where most editing happens and not a boundary. The base-editor
  table gained a PAM column and an OUTSIDE column.
- `tools/fetch_human_examples.rb` and `examples/human/` — ten loci fetched
  from NCBI, five disease alleles derived from them, one coding sequence taken
  out of a fetched transcript, and a provenance record for each.
- Ten tutorials, `docs/tutorials/11` to `20`, with 45 screenshots; ten visual
  scenarios; `features/human_projects.feature`; and the tutorial site rebuilt
  around twenty projects in three groups.

### Fixed

- `repress --start-site` and `activate --start-site` raised NoMethodError
  instead of designing: the command line reached for a strand helper that only
  the window had. Found by running the PCSK9 silencing project from the
  command line; no suite had executed that path. Examples now drive it from
  both front ends.

## [3.5.0] - 2026-12-30

Five published farm-animal projects, run through the window from the first
button to the last on loci fetched in that run, and module 27, which holds the
questions an animal locus asks that a cell-culture locus does not.

### Added

- `RbBioLab::Livestock::Breeds` — the five farm reference genomes with the
  breed, the sex and the generation length of the animal each assembly was
  built from, and the note that the ovine reference already carries R171.
  Any species that is not one of the five is refused by name.
- `RbBioLab::Livestock::Haplotype` — one guide against the variants that
  segregate around it, answered as breaks the PAM, in the seed, in the
  PAM-distal tail, or outside.
- `RbBioLab::Livestock::Founder` — three routes into an animal (zygote
  injection, edited primordial germ cells, somatic-cell nuclear transfer),
  what the first animal is, and the seven things still owed before there is a
  line. No efficiency, no number of founders, no timetable.
- `RbBioLab::Livestock::Carriers` — the published carrier surveys of four
  disease alleles, reported one by one with breed, country and number of
  animals, plus carrier and allele frequency from the user's own genotype
  counts over their own denominator.
- Commands `herds`, `variation`, `founder` and `carriers`, and a Livestock
  group of four windows on the Design tab.
- Five tutorials in `docs/tutorials/` (pig CD163, chicken SLC9A1, cattle
  ITGB2, ovine PRNP, cattle SLC35A3) with 25 screenshots from the running
  window, `features/livestock_projects.feature`, and the visual scenarios
  `stock-pig-exon`, `stock-chicken-donor`, `stock-cattle-baseedit`,
  `stock-sheep-haplotype` and `stock-cattle-pegrna`.
- `tools/fetch_livestock_examples.rb` and `examples/livestock/`: six fetched
  records and two disease alleles derived from them by the single documented
  substitution, with the derivation in `provenance.json`.
- The tutorials site now carries all ten projects, in two groups.

### Fixed

- A note written for the crop module was printed verbatim when the same
  paired-deletion window was used on an animal locus: it said a recovery rate
  depends on "the plant". It now says the organism.

## [3.4.0] - 2026-12-30

Five published crop-disease projects, run through the window from the first
button to the last, and the module the runs turned out to need. A crop locus
asks three questions a human locus does not — how many copies of the gene are
there, what does a pair of cuts leave, and is my cut inside the element I meant
— and until now the application had no window for any of them.

The loci are real and were fetched in the run that added them:
`tools/fetch_crop_examples.rb` writes `examples/crops/` from Ensembl Plants and
NCBI and records the request behind every file in `provenance.json`. The
published binding elements of the rice work and the three published guides of
the banana work are found in those files at the positions their papers give,
which is what the tutorials are checked against.

### Added

* `Crop::Genomes` — the five crop reference genomes with their ploidy, their
  subgenomes, and what cannot be fetched for them. The plantain entry says the
  B genome of *Musa balbisiana* is in no Ensembl Plants assembly, rather than
  letting a scan of the A genome stand in for it.
* `Crop::Homoeologs` — one spacer against every copy of a gene, copy by copy:
  exact, mismatched, present but with a PAM the nuclease does not read, or not
  found. A copy that was not handed in is reported as not examined, never as
  absent.
* `Crop::Excision` — the deletion a pair of cuts would leave, its junction, and
  the three other things the same pair does, the inversion first: an amplicon
  of the right length does not tell a deletion from an inversion of the same
  fragment. `Excision.pairs` offers pairs of a wanted size, optionally confined
  to a region, because the closest pair in a whole locus is usually in an
  intron.
* `Crop::Elements` — named elements supplied by the user, found on both
  strands, reported as offsets from a start site, and the guides whose cut site
  falls inside one. No element sequence ships with the application.
* Commands `genomes`, `homoeologs`, `excise` and `ebe`, and a Crops group on
  the Design tab with a window for each.
* `Data::Ensembl#sequence_id`, which fetches a feature with 5' and 3' flanks —
  the only way to ask for a promoter without working the coordinates out by
  hand — and `#assembly_info`. `Data::NCBI#efetch` now passes extra parameters
  through, so a region of a chromosome can be asked for.
* Five tutorials in `docs/tutorials`, each with screenshots captured from the
  real window by a visual scenario of its own, and a React and Bootstrap site
  in `site/` that renders the same Markdown, published by the new Pages
  workflow.

### Fixed

* **The sequence pane and the candidate table never refreshed.** Both were
  filled when the window was built and nothing refilled them, so a file opened
  through Open FASTA was counted in the dashboard while the pane beside it went
  on saying "Open a FASTA or GenBank file to see the target sequence", and
  candidates ranked by Find guides never reached the table. No test had caught
  it because the visual scenarios handed the window its sequence at
  construction time.
* **An unexpected error inside a window took the process down.** A Ruby
  exception leaving a GTK signal handler ends in a segmentation fault rather
  than a message; an unknown primer purpose typed into a window was enough.
  The window now names what went wrong and says nothing was changed.
* `Cloning::Primer` refuses an unknown purpose with the application's own
  `UnknownComponentError`, naming the purposes it knows, as the rest of the
  project does.
* `MainWindow#reveal_command` scrolls a ribbon group into view. The Design
  tab's fourth group was off the right-hand edge at 1280 px with nothing to
  say so.

## [3.3.0] - 2026-12-30

The modified bases a basecaller wrote into the reads, read straight from the
alignment. The second replacement written because a licence blocks the usual
tool: modkit is under the Oxford Nanopore Technologies Public License, which
allows research use only and, in section 3.3, forbids combining the covered
software with a GPL, LGPL or AGPL work — so this project may not use it at all,
not merely not ship it. The `MM` and `ML` tags themselves are part of the open
SAMtags specification.

### Added

* `IO::Sam` — a reader for the alignment records of a SAM file: the flags,
  where the read aligned, its CIGAR, its bases and its tags. BAM is the same
  records in a binary container, and `samtools view` (MIT) is the open route
  from one to the other.
* `Validation::ModifiedBases` — the `MM` skip counts walked along the read's
  own bases, each entry taking its share of the `ML` probabilities, and the
  calls projected onto the reference through the CIGAR. A base between the
  thresholds is no call, not unmodified. A base the tag never mentions is
  unmodified only where the tag says so, because the specification's `?` flag
  means the caller gave no opinion. A hard-clipped read is refused, since the
  counts are over bases the file no longer carries, and an unmapped or
  secondary alignment is left out and counted.
* `ModifiedBases.pattern` hands the calls to v3.0.0's methylation map as one
  string per read, so the map can be drawn from measured calls instead of
  typed-in reads.
* `rbbiolab modified`, with `--alignment` and `--call-threshold`, and a window
  in the Validation tab's Multi-omic group.
* `examples/HBB_methylation.sam` — five records written by hand from the
  specification: a forward read, one with an uncertain base, a reverse-strand
  read, one with a deletion, and an unmapped read. No basecaller output is
  redistributed.

### Tests

* 25 unit examples for the reader, 8 for the window, 4 Gherkin scenarios and
  the visual scenario `modified-bases`.

## [3.2.0] - 2026-12-30

The structure of an RNA is an ensemble, and this version answers with it.
`Model::Folding` gives one structure; this adds the partition function behind
it, the probability of every base pair, and the free energy of holding a window
open. It is the first of the replacements written because a licence blocks the
usual tool: ViennaRNA may not be redistributed for a fee and needs its authors'
agreement for inclusion in a commercial product, so it cannot sit inside a
GPL-3 application.

### Added

* `Model::Ensemble` — McCaskill's partition function with the outside pass for
  base-pair probabilities, scored by the same energy functions as the Zuker
  recursion in `Model::Folding`, so a fold and an ensemble can be compared.
  The answer carries the ensemble free energy, every pair's probability, the
  probability each base is unpaired, the centroid structure, and the share of
  the ensemble that takes the best structure at all.
* `Ensemble.opening` — the probability and the free energy of holding a window
  of the molecule unpaired, from the ensemble in which that window makes no
  pair. This is the accessibility a target site offers an incoming strand, and
  the answer says it is not a binding affinity.
* Commands `ensemble` and `opening`, with `--open-from` and `--open-length`,
  and two windows in the Model tab's Energetics group.
* A section in ROADMAP.md naming every gap a third-party licence causes, which
  own replacements are feasible, and which are deliberately not attempted.
  Sources cited there: each project's own licence page.

### Fixed

* **The RNA fold could not read an open sequence.** `rbbiolab mfe --fasta`,
  `rbbiolab folding --fasta` and the RNA fold window with its field left empty
  all called `bases` on a `Sequence`, which has `data`, so each raised
  NoMethodError instead of folding. It has been there since v1.7.0: no suite
  ran that path until the new window specs did.

### Tests

* The recursion is checked against brute force: every structure of a short RNA
  enumerated and weighted one by one, giving the same partition function and
  the same pair probabilities to machine precision.
* 25 unit examples for the ensemble, 14 for the two windows, 4 Gherkin
  scenarios, and the visual scenario `rna-ensemble`.

## [3.1.0] - 2026-12-30

Every optional dropdown now shows what it will send. A list always shows
something, and until this version an optional one with no declared default
quietly sent its first entry, so the application answered a question the user
had never been asked. This was listed in PR 42 and is the last thing owed from
the planned scope.

### Fixed

* **Three fields were offering the wrong list.** The biodistribution window
  asked for `--route`, which means the assembly route, so it offered
  restriction, golden_gate and gibson as ways of giving a vector to an animal
  while its code read "intravenous"; it now asks `--administration`. The
  pipeline window offered the molecular-dynamics engines while its code wrote
  Nextflow files; it now asks `--workflow-engine`. The LNP window offered
  rnp, mrna and plasmid while the formulation takes mrna, sgrna or both; it
  now asks `--lnp-payload`.
* Twenty-two optional dropdowns across eleven fields declare a default, and
  each default is the value the window's own code already used when the field
  was left empty, so what is on screen and what runs are the same thing.

### Added

* `Parameters::NOT_STATED`, the entry a dropdown carries where no value is a
  safe answer: the zygosity, the donor and the kind of study. The field shows
  "not stated", `Parameters.convert` turns it back into nothing, and the
  command decides what a missing value means, as it always did.
* A spec over every window that fails if any optional choice field has no
  declared default, or declares one it does not offer, so the next window
  cannot reintroduce this.
* Visual scenario `untouched-dropdown`: a window run with nothing typed into
  it, to see what its fields really send.

### Promises this version makes

* **A default is a decision, and it is written down.** Where the window
  chooses, the choice is in the parameter table with the reason beside it;
  where no choice is safe, the window says nothing was chosen.

## [3.0.0] - 2026-12-29

The genome browser stops being one view among many and becomes the instrument
the rest of the application is read through. That is a change in the shape of
the application, which is why it is a major version.

### Added

* `Render::Figure`, a drawing surface for the views that are not tracks over a
  coordinate range: a grid of cells, bars, arcs and rules, with one shared
  two-colour scale so a heat map and a contact matrix can be read the same way.
* `Browser::Tracks`: accessibility, histone marks, per-CpG methylation,
  ChromHMM states and cCREs over one locus, with guide candidates and predicted
  dCas9 binding sites drawn over them.
* `Browser::MethylationMap`: amplicon methylation at single-read resolution,
  one row per read, sorted so a mixture separates into blocks.
* `Browser::Contacts`: a contact matrix with its domain boundaries, the loops
  as an arc diagram, and the genes within reach of the selected target.
* `Browser::StructureView`: a structure with the patient's variants on it,
  including the ones the model cannot show.
* `Browser::ProteinView`: domains, PTM sites, epitopes and peptide coverage on
  one ruler, with the edited region marked through all four.
* `Browser::Spectrum`: b and y ions calculated from the monoisotopic residue
  masses and matched to the peaks within a stated tolerance.
* Six commands — `browse`, `heatmap`, `contacts`, `residues`, `linear` and
  `ions` — and six windows in a Browser group on the Validation tab.
* Visual scenarios `browser-tracks`, `methylation-heatmap`, `contact-matrix`,
  `variants-on-structure`, `protein-ruler` and `spectrum-ions`.

### Promises this version makes

* **The table is the answer and the frame is a way of reading it.** Every view
  shows what it draws, row by row, so nothing on screen means one thing in the
  picture and another in a report.
* **One biosample per frame.** Tracks from two biosamples are refused rather
  than averaged, because the average is a picture of neither.
* **An uncovered position is not a zero.** A CpG no read covered and a residue
  no peptide covered are drawn as background and named as unmeasured.
* **A position is not an effect.** A variant on a structure, a guide over a
  track and an annotated ion are positions; whether anything happened there is
  a measurement these views do not hold.
* **An annotation is a mass match, not an identification**, and the search
  engine's database decided what could be assigned at all.
* **No frame claims a GPU drew it.** Every frame comes from the deterministic
  CPU rasteriser, and the window says so beside the file it wrote.

## [2.12.0] - 2026-12-29

### Added

* Multi-omic integration and modelling (module 24), extending module 8: one
  causal chain through the whole application — effector binding or DNA edit →
  chromatin state → methylation → transcript → protein → phenotype.
* `Integration::Chain`: the six levels with the user's own measurements on
  them, each level naming the assay that measures it, and the levels nobody
  measured named as not measured.
* `Integration::Disagreement`: seven rules, each writing one sentence with what
  the disagreement points at and what would settle it — an edit with no protein
  change sends the user to the peptide coverage first, a fallen transcript with
  a steady protein to the half-life, a fallen protein with a steady phenotype
  to a dose-response.
* `Integration::Allelic`: expression or methylation per allele, with the
  phasing question first and reference-mapping bias named as the pattern that
  looks the same.
* `Integration::Verification`: durability measured at three levels in parallel,
  planned or read back from a finished series.
* `Integration::Threshold`: the protein level a readout turned at, fitted in
  the system measured.
* Five commands — `chain`, `disagree`, `allelic`, `verify` and `threshold` —
  and five windows in an Integration group on the Validation tab.
* Visual scenarios `causal-chain` and `disagreement-report`.

### Promises this version makes

* **A gap is shown as a gap.** No level is inferred from the one above it.
* **A disagreement is a finding, not a mistake**, and nothing here decides
  which of two disagreeing measurements is wrong.
* **An arrow is not a mechanism.** Two levels moving together is consistent
  with the chain and with a third thing moving both, and the answer says so
  even when everything agrees.
* **A per-allele reading is a phasing result first**, and without phasing there
  is no allele to attribute anything to.
* **No threshold, dose or exposure is fitted for a person.** `Threshold.fit`
  refuses a human system however it is spelled: a model whose subject is a
  patient is the no-human-dose refusal under another name.

## [2.11.0] - 2026-12-29

### Added

* Product characterisation and biomarkers (module 23), extending modules 10
  and 11.
* `Product::Attributes`: ten quality attributes across the RNP, the AAV and a
  cell product — identity and intact mass, purity, protein-to-guide ratio,
  aggregation, VP1:VP2:VP3 stoichiometry, empty against full capsids, capsid
  modifications, population purity, residual editor, and the product's own
  epigenetic profile — each with how it is measured and what the measurement
  does not establish.
* `Product::Impurities`: host-cell proteins, residual process enzymes,
  endotoxin, residual host DNA and packaged plasmid backbone, each with the
  blind spot of its own assay.
* `Product::Stability`: a sequence scan for deamidation, isomerisation,
  oxidation, acid-catalysed fragmentation and free cysteine, and what a
  stability study has to record.
* `Product::Biomarkers`: seven markers across five panels — C3a, C5a, sC5b-9,
  a cytokine panel, the plasma proteome platforms, antibody kinetics and the
  methylation clocks — each with its sample handling and its evidence level.
* `Product::Durability`: the five questions that decide whether an epigenetic
  effect holds, with DNA methylation separated from the histone marks that are
  diluted through division.
* Five commands — `attributes`, `impurities`, `stability`, `biomarkers` and
  `durability` — and five windows in a Product group on the Validation tab.
* Visual scenarios `product-attributes` and `complement-biomarkers`.

### Promises this version makes

* **No limit is set, no specification is written and no batch is released.**
  Every measurement is shown with what it was compared against, which here is
  nothing: a limit is the sponsor's to propose and the regulator's to accept.
* **An attribute or an impurity that was not measured is missing, not
  passing**, and the unmeasured ones are named.
* **An impurity assay's blind spot travels with its result.** What an
  antiserum or a primer pair does not see is not reported as absent.
* **A motif is not a rate**, and no shelf life is calculated.
* **A methylation clock is not a biological age**, a prognosis or a health
  claim.
* **Durability is the interval it was measured over.** Nothing is permanent,
  and an effect with no interval has no claim rather than a weak one.

## [2.10.0] - 2026-12-29

### Added

* Analysis pipelines (module 22), extending module 12. The pipeline writer
  writes workflows and runs nothing, which stays true here.
* `Analysis::Tools`: twenty-two programs — Bismark, BWA-meth, modkit, MACS3,
  DiffBind, csaw, methylKit, DSS, metilene, ChromHMM, chromVAR, TOBIAS,
  cooltools, HiCExplorer, Comet, Sage, MSFragger, DIA-NN, MSstats, limma and
  GSEA — each with its licence and whether a workflow may name it at all.
* `Analysis::VariantFasta`: the search database holding the user's own
  reference download, the patient's own alleles and every predicted edit
  product, with each sequence's provenance in its header, a check that no
  identifier repeats, and the SHA-256 the result has to be able to name again.
* `Analysis::Epigenetics`: six workflows (methylation, long-read
  modifications, peaks, chromatin states, single-cell accessibility,
  contacts), each with the decisions that change its answer and what it still
  needs.
* `Analysis::Proteomics`: the route for DDA, DIA, PRM and TMT, with false
  discovery control at the spectrum, peptide and protein levels.
* `Analysis::Provenance`: what a run records to be repeatable, with an image
  named by tag rejected as unpinned.
* Five commands — `tools`, `database`, `methylome`, `spectra` and
  `provenance` — and five windows in a Pipelines group on the Validation tab.
* Visual scenarios `variant-fasta` and `epigenetics-pipeline`.

### Promises this version makes

* **A peptide absent from the search database cannot be identified**, however
  good its spectrum is. The peptides spanning an edit are the ones a reference
  database does not hold, so without this version's database the edited region
  comes back as nothing found rather than as absent.
* **No program needing somebody else's licence is on a default path.**
  MSFragger is academic-use-only, DIA-NN has required a paid licence since
  1.9.2, and modkit is under Oxford Nanopore's own licence; each is named only
  where the user says they have it, and the open route is offered beside it.
* **Nothing is bundled, installed or run.**
* **The variant database is the patient's own genetic data** and stays in the
  local project store.
* **An image named by tag is not pinned**, and a record naming one is reported
  as incomplete.

## [2.9.0] - 2026-12-29

### Added

* Multi-omic validation (module 21), extending module 7: which experiment
  settles which question, and which questions the chosen experiments leave
  untouched.
* `Validation::Catalogue`: twelve assays — ATAC-seq and scATAC, CUT&RUN and
  CUT&Tag, ChIP-seq against dCas9, WGBS, EM-seq and targeted bisulfite
  amplicons, Hi-C and HiChIP, Multiome and scNMT-seq — each with what it
  measures, how much material it needs, what it settles and what it cannot
  settle, and a plan builder that carries the left-over questions of every
  assay in it.
* `Validation::LongRead`: the nanopore or PacBio run that puts sequence and
  methylation on the same molecule, with coverage counted per allele and
  raised for the share of cells carrying the edit.
* `Validation::Proteotypic`: an in-silico digest with trypsin, Lys-C, Glu-C or
  chymotrypsin, the peptides that cover the edited region, whether any of them
  is of a usable length, whether it is unique in a proteome the user supplied,
  and which other protease would see the region where this one sees nothing.
* `Validation::Mosaic`: the distributions a bulk mean is consistent with, and
  the assays that tell them apart.
* Four commands — `assays`, `phasing`, `peptides` and `mosaic` — and four
  windows in a Multi-omic group on the Validation tab.
* Visual scenarios `long-read-phasing` and `peptide-coverage-of-the-edit`.

### Promises this version makes

* **An assay's silence is not an answer to a question it does not address.**
  Every assay is carried with what it cannot settle, in a column of its own.
* **Short reads cannot phase an edited allele with its epigenetic state**, and
  the phasing answer says so rather than listing a short-read assay as an
  alternative.
* **A peptide list is a property of the protease, not of the protein.** Where
  no usable peptide covers the edited region, the answer is that the assay
  would report the edited and the unedited protein identically.
* **A population mean is not a statement about any cell.**
* Nothing here runs an instrument, processes raw data or sends a sample
  anywhere.

## [2.8.0] - 2026-12-29

### Added

* Immunogenicity and immunopeptidomics (module 20), extending modules 6 and 7.
* `Immunogenicity::PriorImmunity`: eleven published measurements of
  pre-existing immunity to SpCas9, SaCas9 and six AAV serotypes, each carried
  with the assay, the cut-point, the cohort and the study.
* `Immunogenicity::Epitopes`: class I and class II peptide maps, and the
  experimentally characterised epitopes of an IEDB export the user downloaded.
* `Immunogenicity::Predictors`: the registry for a locally installed binding
  predictor, with a new `epitope_prediction` extension point in `Plugins`.
* `Immunogenicity::Neoantigens`: the peptides of an edited product that occur
  nowhere in the reference proteome the user supplied, with the ones spanning
  the junction marked.
* `Immunogenicity::Deimmunisation`: conservative substitutions inside one
  epitope, each reported with what it does to the protein's isoelectric point
  and hydrophobic windows, using the same module as v2.6.0.
* `Immunogenicity::Peptidomics`: the HLA immunoprecipitation and mass
  spectrometry experiment written down, with what each control rules out.
* Five commands — `epitopes`, `neoantigens`, `deimmunise`, `immunity` and
  `ligandome` — and five windows in an Immunity group on the Epigenome tab.
* Visual scenarios `epitope-map` and `pre-existing-immunity`.

### Changed

* `Plugins` gains a fifth extension point. The four that v1.0.0 froze are
  unchanged and in the same order; the release spec now checks that, and that
  any point added later declares which release froze it.

### Promises this version makes

* **No binding score of this application's own.** MHCflurry is Apache-2.0 and
  may be installed as a dependency; NetMHCpan is under a DTU academic licence
  and cannot be redistributed. Where neither is installed, the answer is the
  peptide list and the characterised epitopes, and the window says so.
* **No prevalence, only studies.** Two careful studies of pre-existing
  anti-SpCas9 antibodies in healthy adults report 58 % and 2.5 %; both are
  reported, with the assays that produced them.
* **No clinical immune response is predicted from a binding score**, and no
  construct is called safe for a patient.
* **A titre is not an eligibility rule.** Whether it excludes a patient is a
  decision for the protocol and the treating clinician.
* **The HLA type stays in the local project store**, under the same rule as
  every other genetic datum here. No window offers to send it anywhere.
* **A peptide not found in a ligandome run is not an absence.** Only a
  heavy-labelled synthetic spike turns a negative result into an answer, and
  then only for the peptide spiked.

## [2.7.0] - 2026-12-29

### Added

* What an edit leaves behind (module 19), extending module 3: for every
  predicted repair allele, the question the efficiency number does not answer.
* `Consequence::Protein`: translation, reading frame, the position of the new
  stop, and nonsense-mediated decay by the 50–55 nucleotide rule — with the
  last-exon escape, the reinitiation window near the start codon and the
  intronless transcript named as escapes rather than applied silently.
* `Consequence::Truncation`: which annotated domains survive a shortened
  product, and whether the combination that puts a dominant-negative in play —
  a surviving binding or oligomerisation domain with the catalytic domain gone
  — is present.
* `Consequence::Bystander`: a base editor's window read position by position
  as synonymous, missense, nonsense, start-lost or stop-lost, with the intended
  edit separated from the bystanders.
* `Consequence::Regulatory`: CpG islands, CTCF and splicing-silencer consensus
  motifs, TATA boxes and annotated elements the edit removes in whole or in
  part, plus the imprinting warning for an edit touching a control region.
* `Consequence::Position`: integration site, promoter choice, the cassette's
  own CpG density, cHS4, UCOE and S/MAR elements.
* `Consequence::Alleles`: the predicted repair products ranked by what they
  leave behind, shown beside the ranking by frequency.
* Six commands — `transcript`, `truncation`, `bystanders`, `regulation`,
  `silencing` and `alleles` — and six windows in a Consequence group on the
  Epigenome ribbon tab.
* Visual scenarios `protein-consequence` and `imprinted-locus-warning`.

### Promises this version makes

* **Decay is a rule, not a measurement.** It is the 50–55 nucleotide rule
  applied to the junctions given, with the exceptions named where they can be
  seen, and an allele that escapes it is reported as making a protein.
* **A good knockout score can be the wrong answer.** Where the surviving
  product keeps what it needs to join a complex and has lost what it needs to
  work, the answer says a dominant-negative is in play, in the title rather
  than in a footnote.
* **Interference is measured, never scored.** No probability of a
  dominant-negative effect is given.
* **Both allele rankings are shown.** The frequency ranking and the consequence
  ranking disagree, and which one matters depends on what the edit is for.
* **An imprinted locus is a hard warning with the parental allele named**, and
  the answer says that every assay reading both alleles together will look
  normal.
* **No probability of silencing.** The cassette answer lists what is known to
  matter and says plainly that the number cannot be given.

## [2.6.0] - 2026-12-29

### Added

* Engineering the effector protein (module 18), extending modules 3 and 5: the
  editor stops being a name chosen from a registry and becomes a construct the
  application lays out.
* `Effector::Domains`: fourteen domains — enzymes, effectors, localisation
  signals, epitope tags and control domains — and three linkers (GS, XTEN,
  EAAAK), each with a length, a source and a licence. No sequence ships;
  `Domains.load` takes the residues from the user's own file and refuses one
  whose length is far from the catalogued value.
* `Effector::Fusion`: the arrangement, its size in residues and bases, and what
  each delivery route can carry. The AAV allowance is the coding room left
  after the ITRs, a promoter and a polyA, so a 4.1 kb enzyme is reported as not
  fitting a single vector.
* `Effector::Split`: an intein split with Npu DnaE or Cfa DnaE, each half sized
  against the cargo budget, checked against the domain architecture of SpCas9
  and ABE8e, with the published split points offered first.
* `Effector::Control`: dTAG and auxin degrons, AcrIIA4, Tet-On, rapamycin
  dimerisation and tissue-restricted promoters, each with what it acts on, its
  onset, what else has to be delivered and what has to be measured.
* `Effector::Properties`: isoelectric point, net charge at a stated pH and the
  windows where the sequence is unusually hydrophobic.
* `Effector::Coding`: the v0.5 codon optimiser applied to the editor, with a
  consensus scan for splice donors, acceptors and branch points and a Kozak
  check at the start codon.
* Six commands — `domains`, `fusion`, `split`, `switches`, `solubility` and
  `coding` — and six windows in an Effector group on the Epigenome ribbon tab.
* Visual scenarios `effector-fusion` and `intein-split`.

### Changed

* The command list of `rbbiolab help` moved into `CLI::Help`, so the class that
  runs the commands stays within its length limit.
* `--delivery` is reused for the route a construct's cargo is measured against,
  rather than a second flag meaning the same thing.

### Promises this version makes

* **No protein sequence of anyone's editor ships.** The catalogue holds a
  length, a source and a licence; a fusion with nothing loaded is reported as a
  layout and a length, never as an assembled construct.
* **Domain order is stated on every layout**, because a deaminase N-terminal to
  the nickase is not the same editor as one C-terminal to it.
* **A split point inside a functional domain is a warning, not a silent
  answer**, and a point somebody has published is trusted over this
  application's own boundary table.
* **Reconstitution is measured, not predicted**: no split is reported as
  working.
* **An editor being off is a measurement, not a setting.** A ligand withdrawn
  is not a protein degraded, and a persistence claim from v2.4.0 rests on the
  second, not the first.
* **No ΔΔG and no aggregation prediction.** The hydrophobic windows are a
  composition statistic, and the reason no folding energy is given — it needs a
  structure and a trained model — is stated in the answer.

## [2.5.0] - 2026-12-29

### Added

* The proteome as reference data (module 17), extending module 1: the same
  cache, the same source registry and the same licence discipline.
* Thirteen proteome sources in the registry: InterPro, Human Protein Atlas,
  PaxDb, STRING, BioGRID, CORUM, Reactome, PhosphoSitePlus, dbPTM, IEDB, PRIDE
  Archive, PeptideAtlas and MassIVE.
* `Proteome::Catalogue`: which source provides which kind of data, and on what
  terms, answered before a fetch rather than after it. PhosphoSitePlus and
  dbPTM are marked restricted.
* `Proteome::Features`: domains, modifications, sequence variants and isoforms
  from a UniProt download, in JSON or as a tab-separated export. Every answer
  carries the warning that an edit lands in one isoform and not another.
* `Proteome::Abundance`: PaxDb abundances and Human Protein Atlas
  localisations, with the tissue carried on every reading.
* `Proteome::Interactions`: STRING, BioGRID and CORUM, each read as the kind of
  statement it is — an association with its channels, an experiment with its
  method, a complex with its subunits.
* Commands `proteome`, `protein`, `abundance` and `partners`, four windows in
  the Epigenome tab's new Proteome group, `features/proteome.feature`, and the
  visual scenario `proteome-sources`.

### What this version does not do

* It redistributes nothing: every reader reads the user's own file, and a
  restricted source is never fetched for them or placed inside an export.
* It does not print an association as a measured interaction. A STRING score is
  a confidence in a functional association, much of it inferred from
  co-expression and text mining.
* It gives no copies per cell: converting parts per million needs a cell volume
  and a total protein content the file does not carry.
* A protein missing from a file is reported as not measured, which is not the
  same as absent from the tissue.

## [2.4.0] - 2026-12-29

### Added

* **Writing and erasing a mark** (module 16, second half). `Epigenome::Writers`
  catalogues DNMT3A-3L, CRISPRoff, CRISPRon, TET1-CD, LSD1, HDAC3 and EZH2,
  each with what it was shown to do, in what system, how far its mark was
  reported to spread, and **how long the effect was measured over**.
* `Design::MarkEdit`: a plan for writing or erasing a mark, with the CpG
  density in reach of the effector, an estimate of how many sites would carry
  the mark at the fraction promoter-methylation studies associate with
  silencing, the guides placed around the aim, and the durability the choice of
  writer makes, stated as a choice with what to record beside it.
* `Epigenome::Neighbourhood`: **the genes inside the intervention, listed
  without being asked for** — those inside the distance the mark was reported
  to spread, and those inside the contact domain a boundary belongs to. A
  neighbour nobody asked about is the neighbour that gets missed.
* `Epigenome::Binding`: **the off-target model this modality needs**. dCas9
  occupies partially complementary loci without cleaving them and brings its
  effector to each one, and it tolerates more mismatches for binding than a
  nuclease does for cutting. The scan reports the PAM-proximal seed, marks the
  sites that sit near a start site, and says on every answer that a specificity
  score from the nuclease designer is the wrong model here.
* Commands `writers`, `mark`, `boundary` and `binding`, four windows in the
  Epigenome tab's new Marks group (the ribbon now holds 101 commands),
  `features/epigenome_marks.feature`, and the visual scenarios
  `epigenome-methylation`, `dcas9-binding-offtargets` and `tad-neighbours`.

### What this version refuses to do

* **It does not call a silencing permanent.** Durability is reported as the
  interval it was measured over, reactivation is reported where it was looked
  for, and a spec fails on the words permanent, forever and irreversible
  anywhere in the catalogue or in a window's text.
* **Heritable means mitotic.** Every answer that mentions heritability says it
  means through cell division in the cells treated, not inherited by anyone's
  children; transgenerational epigenetic inheritance in humans is carried as
  contested, and the germline refusal is not reduced by any of it.
* **The thinnest number is labelled as thin.** How many methylated CpGs hold a
  gene down is a rule of thumb, reported as inferred with the sentence that
  says what it rests on, and a window with too few CpGs says the design may
  have had no substrate rather than no activity.
* **No single specificity score for binding.** A number there would be read as
  the nuclease score, which is the model this module exists to replace.

## [2.3.0] - 2026-12-29

### Added

* **Epigenome editing as a modality of its own** (module 16, first half):
  repressing or activating a gene without cutting it. A nuclease design asks
  where to cut; this one asks **where to land**, and a guide outside the
  effector's window does nothing however well it scores as a guide.
* `Epigenome::Effectors`: nine effector domains — dCas9-KRAB, KRAB-MeCP2,
  ZIM3-KRAB and SID for repression, VP64, VPR, SAM, SunTag and p300 for
  activation — each with **what it was shown to do, in what system**, its
  productive window, its cargo size and its evidence level. p300 is marked as
  the one activator shown to work from a distal enhancer as well as a promoter.
* `Epigenome::Promoter`: start sites read from annotation and from CAGE, with
  the tag count that says which site is used — in the cells CAGE was run in. A
  gene with several start sites far enough apart to need different guides is
  **handed back to the user, not resolved silently**, because the window is
  measured from whichever site their own cells use.
* `Design::EpigenomeEdit`: guides placed against a start site or over a
  regulatory element, ranked by placement first with the sequence score kept
  beside it, a tiling panel spread across the window rather than clustered on
  its best point, and a combination of guides for synergy.
* Commands `effectors`, `tss`, `repress` and `activate`, and four windows in
  the Epigenome tab's new Editing group (the ribbon now holds 97 commands).
* `features/epigenome_editing.feature` and the visual scenarios
  `epigenome-repression` and `epigenome-activation`.

### What this version refuses to do

* **It promises no fold-change.** How far expression moves belongs to a locus
  in a cell type at a delivery dose; a number here would be read as a
  prediction. A spec checks that no catalogue entry, note or window text
  contains one.
* **It does not treat "no double-strand break" as "no risk".** Every answer
  says that this is a different risk profile, not the absence of risk, and
  names what the risks here are: off-target binding, the effector acting
  wherever dCas9 lands, silencing spreading to a neighbour, and a durable mark
  outlasting the effector.
* **The safety gate runs in front of every plan**, before the biosample is even
  looked up, so a germline context is refused *as germline* rather than as an
  unknown biosample. Nothing about this modality relaxes it.
* **An activator is offered for an enhancer only if it was shown to work from
  one.** p300 was; VP64, VPR, SAM and SunTag were characterised at promoters,
  and offering them at a distance would be inventing a result. A repressor is
  allowed at an element, because it blocks what the element does.

### Fixed

* `--orientation` was a dropdown with no declared default, so the window's
  first entry answered for a user who left it alone, and its choices
  ("forward", "reverse") were compared against "plus" and "minus" in the code
  that read it — a value of "reverse" was read as the forward strand. The
  parameter now declares its default, and both readers accept either spelling.

## [2.2.0] - 2026-12-29

### Added

* **Chromatin-aware guide design** (module 15). `Design::Chromatin` reads the
  chromatin at each candidate's own position — accessibility, the cut site's
  distance from the nucleosome dyad, repressive marks over the target, and CpG
  methylation in the protospacer and the PAM — and answers with a term, the
  claims behind it, the flags it raises and the alternatives to try.
* `RbBioLab.design_guides` takes `chromatin:` and each ranked entry gains
  `:chromatin`. The rank is `on_target * specificity * chromatin`, and the three
  stay separate values: the candidate table of the command line and of the
  window both show the chromatin term as **its own column beside the sequence
  score**, because the two disagree often and which one is wrong is the user's
  question to judge.
* The `guides` command takes `--accessibility`, `--nucleosome`,
  `--methylation-track`, `--tracks` and `--sequence-start`, and the Find guides
  window asks for the same files. **The designer refuses to rank for chromatin
  without a cell type**, by name, rather than defaulting to one.
* A target in H3K9me3 or H3K27me3 is flagged with what to expect — low
  efficiency despite a good sequence score — and four alternatives: move the
  target window, pre-activate the locus, change modality, or measure the actual
  target cells. A flagged candidate stays in the table, the way one the
  patient's own variants invalidate does.
* Two visual scenarios, `chromatin-scored-guides` and
  `closed-chromatin-warning`.

### Changed

* CpG methylation moves the chromatin term **only for a nuclease whose own
  recognition is methylation-sensitive** (AceCas9's first PAM cytosine, Das et
  al. 2020, Nat Commun 11:6346). For SpCas9 and the rest it is reported and the
  term is left alone: SpCas9 cleavage is not blocked by CpG methylation, and
  what methylation does affect here is cloning, where a methylation-sensitive
  restriction enzyme will not cut what the map says it will. Penalising every
  methylated candidate also pushed it out of a top-N view, hiding the very note
  that explained the penalty.
* The guide designer's chromatin handling lives in `Gui::GuideChromatin` and
  the CLI's in `CLI::Epigenome`, keeping `DesignWindows` and `CLI` under the
  length limit.

## [2.1.0] - 2026-12-29

### Added

* **Chromatin and the epigenome as reference data** — the first version of the
  extended scope (module 14). `RbBioLab::Epigenome` reads what the user fetched
  themselves: histone marks and the 15-state ChromHMM segmentation
  (`Epigenome::Marks`), accessibility from DNase-seq, ATAC-seq, single-cell
  ATAC and nucleosome occupancy (`Epigenome::Accessibility`), per-CpG
  methylation with CpG islands, shores and shelves, differentially methylated
  regions and a register of imprinted loci (`Epigenome::Methylation`), contact
  domains, loops and CTCF sites with motif orientation
  (`Epigenome::Architecture`), candidate cis-regulatory elements and
  element-to-gene links (`Epigenome::Regulatory`), repeat families
  (`Epigenome::Repeats`) and methylation clocks (`Epigenome::Clocks`).
* `RbBioLab::Evidence::Level` — five ordered levels (contested, inferred,
  published once, published and replicated, measured here) and
  `Evidence::Claim`, which carries the level, the source and the biosample.
  Every claim these modules make goes out with one, so a model's output and a
  replicated measurement are never printed as the same kind of thing.
* `Epigenome::CellType` — twelve biosamples with their ontology identifiers and
  the caveat of each. The cell type is required by every reader and query: a
  missing one is refused by name and a track measured in another biosample is
  refused rather than averaged in.
* Nine commands — `biosamples`, `chromatin`, `access`, `methylation`, `cpg`,
  `architecture`, `elements`, `repeats`, `clock` — and the nine windows of a
  new Epigenome ribbon tab that carry them out, with their icons and the
  parameters they take.
* ENCODE, Roadmap Epigenomics, BLUEPRINT, IHEC, JASPAR (CC BY 4.0) and
  HOCOMOCO (WTFPL) in the source registry, with BLUEPRINT and IHEC marked
  restricted because part of their data is managed access. No track and no
  motif matrix ships with the application.
* Two visual scenarios, `epigenome-cell-type` and `epigenome-evidence`, which
  press the controls rather than calling the methods behind them.

### Fixed

* An optional dropdown answered for the user. A GTK dropdown has its first
  entry selected, so the optional "biosample the track was measured in" field
  silently said HEK293 for anyone who left it alone — and the window then
  refused a query it should have answered. Both optional biosample fields are
  free text now, and a spec keeps any optional choice field in this tab from
  going back to a dropdown without a default.

### Changed

* The ribbon's layout moved to `lib/rbbiolab/gui/ribbon_tabs.rb`. Eleven tabs
  of data pushed `Gui::Ribbon` past the module-length limit, as the icons did
  in v2.0.1; the behaviour stays in `ribbon.rb` and callers see one module.

## [2.0.2] - 2026-12-29

### Added

* ROADMAP.md: **Scope extension: modules 14 to 25** — thirteen planned versions
  (v2.1.0 to v3.0.0) covering chromatin and epigenome reference data,
  chromatin-aware guide design, epigenome editing as a second modality,
  proteome reference data, effector protein engineering, protein and regulatory
  consequence prediction, immunogenicity and immunopeptidomics, multi-omic
  validation, analysis pipelines including the variant FASTA, product
  characterisation and biomarkers, multi-omic integration and modelling, and
  the interface the extended data needs. Nothing in it is implemented: this
  release changes the plan and the documents only, as v1.1.1 did for the GUI
  plan.
* `spec/rbbiolab/gui_plan_spec.rb` reads the extension back out of ROADMAP.md,
  so the plan cannot quietly lose its own rules: a version per module, the cell
  type as the axis of every answer, an evidence level on every claim, the
  germline refusal and the no-human-dose rule carried into the new modality,
  the third-party tools that cannot be shipped, and the variant FASTA as the
  gap the pipelines fill.

## [2.0.1] - 2026-12-29

### Fixed

* **The file dialogs never opened.** Every Open and Save answered "…was
  cancelled." with nothing on screen. `FileHost#choose_path` asks a chooser
  the window holds — the seam that lets a visual scenario drive the code
  behind the choice instead of stopping at a native dialog — but nothing ever
  installed a chooser for the application itself, and every scenario set one
  of its own, so no test was looking at the gap. `Gui::FileDialog` is the
  missing half: a real `Gtk::FileDialog` with the patterns `FileHost::FILTERS`
  already declares, installed by `Gui::Application` on the window it builds.
  The dialog is asynchronous and the window's commands are written straight
  through, so the wait is a turn of the main loop, which is what a modal
  dialog does anyway. The new visual scenario `file-dialog` opens the real
  dialog, photographs it and cancels it, and a spec checks that the
  application still installs the chooser.

### Added

* An icon on every ribbon button, before its label. The icons live in
  `Gui::RibbonIcons`, one Unicode character per command.
* `spec/rbbiolab/gui_ribbon_icons_spec.rb`, a Cucumber scenario, and the
  visual scenario `ribbon-icons`, which captures all ten tabs.

### Why these glyphs

They are **monochrome symbols, not emoji**. An emoji is drawn by a colour
font the desktop may not have, and where it is missing the button shows a
tofu box instead of its icon; a spec now fails on any character above
U+1F000. Every glyph was rendered in a real GTK4 button and looked at before
it was chosen, and the label always stays beside the icon, so no button
depends on its icon being understood. An icon is repeated only where two
commands do the same thing: Nuclease and Digest both cut (✂), and the
Notebook's audit trail and the Safety tab's are the same trail (⚭).

## [2.0.0] - 2026-12-29

Parity. Every command the command line understands has a window, every
command of the ribbon carries out its work, and every one of them can be
reached from the keyboard. This is the last version of the GUI plan written in
ROADMAP.md.

### Added

* `Gui::SystemWindows`: the windows that belong to the application itself —
  the reference-data cache, the capabilities report, the preferences and
  About — and the four that write the project's own record: applying a
  patient's variants to a guide set, adding a construct, adding an experiment,
  and reading the audit trail.
* `Gui::Windows::COVERS`: which command of the command line each window
  carries out. `spec/rbbiolab/gui_parity_spec.rb` holds it against
  `CLI::COMMANDS`, against the ribbon and against the roadmap, so a command
  added to the CLI without a window fails a test.
* `Gui::Shortcuts` and a command search: eleven named accelerators for the
  commands used all day, and Ctrl+K for everything else. The search matches a
  command's label, its id, or the name the command line uses for it, and Enter
  presses the button a mouse would press.
* Four parameters that only the window used to know about, now declared with
  the rest: `--construct`, `--title`, `--notes` and `--cache-dir`.
* `features/parity.feature` and the visual scenarios `keyboard-access` and
  `application-windows`, which press the accelerator and type into the search
  rather than calling the method behind them.

### Changed

* A window that asks for nothing — Capabilities, About — answers at once
  instead of showing an empty form with a Run button.
* The cache window lists every reference source with its licence and whether
  its terms restrict it, which is the part of that answer worth keeping on
  screen.
* `Gui::Commands::NEEDS` is empty. The table and the code that reads it stay,
  so a command added to the ribbon before its window is written says what it
  needs rather than answering nothing.

### Kept

* Adding a construct goes through `Project#add_construct`, so the safety gate
  refuses a germline design here as everywhere.
* Preferences change this session and the project, and nothing else.
* The audit window reads a trail and seals one; a seal still shows that a
  trail was changed without saying who changed it.
* Capabilities reports what this installation found when it looked, not what
  it supports in principle.

## [1.9.0] - 2026-12-29

The safety, law and programme commands have windows. Seventy-seven of the
ribbon's eighty-one commands carry out their work now, where sixty-nine did in
1.8.0. Four are left: applying variants, adding a construct, adding an
experiment and the audit trail, all of which need a project record the window
cannot yet build.

### Added

* `Gui::SafetyWindows`: fourteen windows across the Safety and Programme tabs —
  the gate and its flags, GMO classification, consent, data protection, the
  ethics committee, the submission packet, the development programme, the
  milestones, the gate on recorded evidence, the animal models, the toxicology
  studies, the estimate and the dossier. Each runs the same domain code the
  command line runs.
* `spec/rbbiolab/gui_safety_windows_spec.rb`, `features/safety_windows.feature`
  and the visual scenarios `safety-gate-window` and `safety-compliance`, which
  press the real buttons and read the real answers.

### Kept, and now tested in the window

* A germline design is refused by `Safety::Gate` and shown as a refusal. No
  field in any of these windows could turn that refusal off, which a spec and a
  Cucumber scenario both check by reading the fields.
* No window gives a compliance opinion, a legal opinion or an assurance that a
  package suffices, and none files anything with anyone. A missing document is
  named; the investigator writes it.
* The genetic record stays in the local project store. The data-protection
  window says so and offers nowhere to send it.
* Silence is never a pass: a milestone with no evidence recorded answers
  `insufficient_evidence`.
* The estimate answers in a range and shows no cost that was not quoted; the
  dossier states that no human starting dose is calculated.

### Fixed

* Seven commands opened no window at all. `Gui::Commands` defines a
  `do_<id>` for every command that has a window, then defined
  `do_biodistribution`, `do_gmo`, `do_consent`, `do_milestones`,
  `do_programme`, `do_animal_models` and `do_safety_studies` again further down
  the same file as the short descriptions they had before their windows
  existed. The later definition wins in Ruby, so pressing those buttons printed
  a paragraph instead of opening the form — `biodistribution` had been shadowed
  since 1.5.0. The descriptions are gone and a spec now fails if a hand-written
  handler shadows a command that has a window.
* The GMO window says on every answer that it answers the GMO question alone
  and the clinical-trial regime applies in addition. The domain layer says this
  only where the delivery is not a modified organism, so an AAV answer of
  "contained use, category 1" could be read as the whole duty.

## [1.8.0] - 2026-12-29

The notebook commands have windows. Sixty-nine of the ribbon's commands carry
out their work now, where sixty-two did in 1.7.0.

### Added

* **Seven windows** of the Notebook tab: the protocol editor, the inventory,
  the passage history, the project register, the pipeline writer, the audit
  trail and the report export.
* **What the record will and will not stand behind, in the window:**
  * A protocol version is identified by the digest of its content, and the
    window says that an experiment records it — so a later edit cannot change
    what was followed at the bench.
  * Stock is the sum of its movements. Nothing writes a number over the
    running total, and the window says so under the table.
  * Passages are counted in population doublings from the split ratios. A
    passage number counts splits; doublings count cells.
  * A sealed trail shows that it was changed and never who changed it, which
    would need a signature this does not have.
  * The pipeline writer writes the files a run needs, with every container
    image pinned by digest, and executes nothing.
  * A report names the sections with nothing on record rather than leaving
    them out quietly.
* Two visual scenarios — `notebook-inventory` and `notebook-trail`.

## [1.7.0] - 2026-12-29

The modelling commands have windows. Sixty-two of the ribbon's commands carry
out their work now, where fifty-three did in 1.6.0.

### Added

* **Nine windows** of the Model tab: the structure reader, the complex, the
  viewer, hybridisation, folding, the minimum-free-energy structure,
  secondary structure from coordinates, the dynamics hand-off and kinetics.
* **A structure read once stays read.** The model is kept on the document, so
  the assignment, the complex and the viewer work on it without reading or
  fetching it again.
* **What was computed and what was only prepared stay apart.** The dynamics
  window writes the input files an engine needs and says, in the answer, that
  nothing was simulated. A fold carries the line that its absolute ΔG is not
  a measurement — the stacking terms are measured, the loop penalties are the
  project's own. A duplex says it used the RNA:DNA table and warns off the
  DNA:DNA one, which is wrong here by several kcal/mol.
* **The assignment says how far it agrees with the depositor's own records.**
  A method that agreed with nothing would be a method to distrust.
* **Kinetics refuses a human species**, as `Model::Kinetics` does: a time
  course for a person is the shape of a human dose.
* Two visual scenarios — `model-structure-window` and `model-folding-window`.

## [1.6.0] - 2026-12-29

The validation commands have windows. Fifty-three of the ribbon's commands
carry out their work now, where forty-six did in 1.5.0.

### Added

* **Seven windows** of the Validation tab: the Sanger import, the cleavage
  assay, amplicon NGS, measured off-targets, structural variants, the p53
  response and the functional readout.
* **No rate without the data under it.** An amplicon rate is shown with the
  reads analysed and the reads discarded, a TIDE decomposition with its R²
  and its upstream aberrance, a cleavage estimate with the share of the lane
  it rests on, and a structural share against the alignments it was counted
  from. An empty alignment table is reported as empty, not as a clean result.
* **The Sanger window reads a scan table as well as an ABIF file.** Some
  sequencers export one and not the other; which it is is decided by the
  file, not by a setting the user has to find.
* **A read file is the one thing that leaves the main loop here.** A FASTQ can
  hold a great many reads, so the amplicon window runs off it and can be
  cancelled; a trace or a table is read in a moment.
* Two visual scenarios — `validation-amplicon` and `validation-sanger`.

## [1.5.1] - 2026-12-29

### Fixed

* **The release job hung on the smoke test.** 1.3.1 added a check that starts
  `rbbiolab gui` in the packaged image, to catch a file of the application's
  own that did not get staged. Where the runner has a display, the launcher
  opens a window and runs its main loop until someone closes it, so the job
  sat on that step until it was cancelled. The check is bounded now: the
  launcher is given a minute and then stopped, because one still running after
  a minute has got past loading its own files, which is all this check asks.

## [1.5.0] - 2026-12-29

The delivery commands have windows. Forty-six of the ribbon's commands carry
out their work now, where thirty-nine did in 1.4.0.

### Added

* **Nine windows** of the Delivery tab and the regulatory path beside them:
  the payload planner, AAV capacity, the LNP formulation, CRISPR-Gold, the
  integrating vector, electroporation, the animal dose, biodistribution and
  the jurisdiction's path. Each calls the domain code the command line calls.
* **The no-human-dose refusal is part of the window.** A human species under
  any of its names — human, person, patient, homo_sapiens — is refused by
  `Delivery::Animal` and `Delivery::Gold` in the domain layer, and the window
  shows the refusal as its answer, in the window, with the reason. It is not a
  dialog that can be dismissed, and no field in any window reaches the
  decision. **No window of this application calculates a dose for a person.**
* **Biodistribution adds no number of its own.** The window shows the tissue
  order a published study found, with its citation, or hands the user's own
  measurements back with their denominator.
* **The regulatory path gained its jurisdiction picker**, and the line saying
  it is a map of the statutes and not legal advice now travels with every
  answer rather than with the button.
* Two visual scenarios — `delivery-planner-window` and
  `delivery-animal-refusal` — the second of which presses Run on a dose for a
  person and photographs what comes back.

### Fixed

* **`--donor` was read but never declared.** `rbbiolab gold` read a
  `--donor` option that no parameter declared, so the flag was silently
  ignored and the particle always carried the default. It is a declared
  parameter now, which is what makes it a field in the window too.
## [1.4.0] - 2026-12-29

The construct studio has windows. Thirty-nine of the ribbon's commands carry
out their work now, where thirty did in 1.3.0.

### Added

* **Nine windows** of the Construct tab, each a form of parameters the command
  line also takes and a runner that calls the same domain code:
  * **Donor designer** — the template with the length of each homology arm,
    and every silent blocking change with the reason it is there.
  * **Plasmid map** — what is on the construct. The window says it is drawn as
    a line and that the ring needs the instanced pipeline, so a line is never
    mistaken for a map of a circular plasmid.
  * **Digest** — every fragment with the end it is left with, because an
    overhang is what the next step has to match.
  * **Assembly planner**, **Primer designer**, **Codon optimiser** (with the
    sites no synonym can remove), **Synthesis difficulty**.
  * **Cassette builder** — the layout, its length, what it fits in, and the
    source and licence of every part. No part sequence ships with the project,
    so a cassette is a layout until the user supplies the bases.
  * **Export** — GenBank, SBOL or an order sheet, written where the user said
    and nowhere else; the answer says nothing was sent anywhere.
* **Two buttons the ribbon was missing**, Cassette and Synthesis difficulty.
  The ribbon now holds 81.
* `Gui::Windows` says which group runs a command, so a window can move between
  groups without its caller knowing.
* Three visual scenarios — `construct-donor`, `construct-map`,
  `construct-cassette` — each driven through the window's own controls.

## [1.3.1] - 2026-12-29

### Fixed

* **`rbbiolab gui` could not start in the 1.3.0 AppImage.** The launcher's own
  `require_relative` named `rbbiolab/cli/gui/application`, a path that has
  never existed; the file is `rbbiolab/gui/application`. The window is built
  through `Gui::MainWindow` everywhere else, so no test ran that line and the
  wrong path shipped.
* **The message blamed the wrong thing.** A file of RbBioLab's own that cannot
  be loaded was reported as "GTK4 bindings are not installed", which sent the
  user to reinstall gems they already had. It is now reported as what it is: a
  packaging fault, with the line to report.
* **Two tests so it cannot happen again.** Every `require_relative` and every
  `require` of an `rbbiolab/…` path in the tree is now checked against the
  file it names, which catches a line no suite reaches; and the packaging
  smoke test starts the GUI launcher, not only `capabilities`, so a file of
  the application's own that did not get staged fails the build.

## [1.3.0] - 2026-12-29

The target and design commands have windows. Thirty of the ribbon's commands
carry out their work now, where nineteen did in 1.2.0.

### Added

* **Eleven windows**, each a form of parameters the command line also takes and
  a runner that calls the same domain code the command line calls — so the two
  front ends cannot drift into answering differently:
  * **Target cells** — what editing these cells can and cannot do. A germline
    cell type is refused by the safety gate in the domain layer and shown as a
    refusal; nothing in the window reaches that decision.
  * **Mechanism** — the classification with the sentences behind it. An
    uncertain verdict is shown as a verdict, because a guess printed as a
    mechanism is worse than an open question.
  * **Strategy** and **Wizard** — the ranked strategies with their rationale,
    and the wizard opening on the plan the form just built.
  * **Find guides** — the candidate table, kept in the document so the
    off-target scanner has its input without being told twice.
  * **Off-targets** — a reference or a genome, with each hit's bulge beside its
    mismatches.
  * **Repair outcomes**, **Base editor**, **Prime editing**, **CRISPRa /
    CRISPRi**, **Large insertion**.
* **The scoring model's version travels with every ranked answer**, so a
  built-in heuristic is never mistaken for a licensed predictor.
* **A genome-wide scan runs off the main loop** and can be cancelled; a scan of
  what is already in memory does not, because a thread that finishes before the
  window redraws buys nothing.
* Three visual scenarios — `design-guides`, `design-offtargets`,
  `design-editors` — each driven through the window's own buttons and fields.

### Fixed

* **A table's heading lined up with nothing.** The heading was drawn in the
  proportional face above rows in the monospace one; both are monospace now,
  each column as wide as its widest cell.

## [1.2.1] - 2026-12-29

### Removed

* **The Windows package is withdrawn** (asked for by Łukasz on 2026-12-29).
  The `windows` job is gone from the release workflow and
  `packaging/windows/` — the build script and the Inno Setup installer — is
  deleted. Nothing is built, signed or promised for Windows, and the release
  notes say so plainly. It was carried for four versions and never started on
  the one desktop that tried it; a package promise half kept is worse than
  none.
* `WINDOWS_SIGNING_PFX_BASE64` and `WINDOWS_SIGNING_PASSWORD` are no longer
  used and can be deleted from the repository's secrets.

### Unchanged

* **Nothing refuses the platform.** RbBioLab AI still runs on Windows from a
  source checkout with the gems installed. What ended is the package, not the
  support for running it.

## [1.2.0] - 2026-12-29

The window opens files, keeps what is open, and asks for what a command needs.
Nineteen ribbon commands carry out their work now, where ten did in 1.1.0.

### Added

* **One declaration of every input.** `RbBioLab::Parameters` holds all 121 of
  them — key, flag, argument, kind, help, default, allowed choices — and both
  front ends read it. The command line's parser and its help text are built
  from it, so a flag cannot be added without appearing in the help, and a flag
  that was removed cannot linger there. The window builds its fields from the
  same declarations, so it can only ask for what the command line understands.
* **`Gui::Document`: what the window has open.** A project, a target sequence,
  a reference, a patient VCF, the annotations and the choices made so far, kept
  under the keys the command line names them by. A file is named once and every
  command finds it.
* **The window opens and saves files.** Open FASTA, Open GenBank, GFF3, VCF,
  Open project and Save are commands that do something: the chooser answers
  with a path, the reader reads it, and the status line says what the window
  now holds. A file the reader refuses is refused in the reader's own words.
  Which file is chosen comes from a chooser the window holds rather than a
  dialog buried in the command, because a native dialog cannot be driven by a
  visual scenario and a scenario that stopped at the dialog would prove only
  that the dialog opens.
* **`Gui::Form`: a command's parameters as a form.** Declared as a list of
  parameter keys; the label, the field, the choices, the default and how the
  text becomes a value all come from the declaration. It says what is still
  needed rather than running with a value the command would have had to invent.
* **`Gui::Result`: a command's answer.** A table, a report, a sequence or a
  refusal, with the rationale sentences carried beside the rows, and the same
  description rendering in the window and as JSON.
* **`Gui::Work`: a long command off the main loop, with a cancel that works.**
  The command is handed a token and is expected to look at it, so Cancel stops
  the work rather than only stopping the window from listening. The window
  polls; every widget is still touched from the main loop alone.
* **Two visual scenarios**, `open-and-save` and `command-form`, driven through
  the real buttons and fields.

### Fixed

* **Three flags named two things each.** `--sample` was both a Sanger trace and
  a VCF sample, `--cells` both the size of a reaction and the cells that are
  edited, and `--evidence` both a list of functional evidence and a file of
  evidence for a gate. Whichever was declared last won, so one of each pair did
  something other than what the help text said. They are now `--trace`,
  `--cell-count` and `--evidence-file`, each declared once.

## [1.1.2] - 2026-12-29

### Fixed

* **The Windows package's window would not start.** `rbbiolab.cmd gui` on a
  machine with no MSYS2 answered
  `127: The specified procedure could not be found — …/cairo-1.18.5/lib/cairo.so`.
  The GTK libraries were staged from MSYS2 while the libraries they load —
  `zlib1.dll`, `libffi-8.dll`, `libwinpthread-1.dll` and the rest of the shared
  names — stayed RubyInstaller's older copies: `ldd` runs with the build
  machine's PATH, which has RubyInstaller's own bin on it, so those names
  resolved there and the staging step skipped them as system libraries. Either
  whole set works; the mixture loads and then cannot find the export it wants.
  A dependency is now staged whenever MSYS2 holds a library of that name,
  whatever path `ldd` resolved it to.
* **The build now checks its own closure.** Every staged library is compared by
  digest with the one the gems were built against, and a mixture fails the
  build instead of being shipped. The fault could not show on the build
  machine, where the missing half is still on PATH.
* **A failing library no longer reports a missing gem.** `install the gem group
  'gui'` was the wrong answer to a `cairo.so` that is installed and will not
  load; the message now says which library failed and that a packaged build
  means the package is at fault.

## [1.1.1] - 2026-12-29

The plan for a complete GUI, and two commands that collided.

### Added

* **ROADMAP.md: "The complete GUI".** Every one of the command line's
  sixty-six commands mapped to the window that will cover it, in thirty-one
  windows over v1.2.0 to v2.0.0, starting with the three pieces each of those
  windows is built from: the open document, a parameter form generated from the
  command line's own flag declarations, and the answer views. The target is
  parity — the same inputs, the same answer and the same refusals from either
  front end — and the refusals named in the plan are the standing ones: no
  window calculates a dose for a person, no window gives a legal or compliance
  opinion, and no window sends the project anywhere.
* **A spec that reads the plan back.** `gui_plan_spec.rb` checks the window
  inventory against `CLI::COMMANDS`, so a command added to the command line
  without a window in the plan fails the suite, and the plan cannot quietly
  lose one.

### Fixed

* **`rbbiolab structure` ran two different commands.** `Model#command_structure`
  is included after `Cloning#command_structure` and shadowed it, so the
  synthesis-difficulty assessment could not be reached from the command line at
  all. It is now `rbbiolab synthesis`, and it is in the help text, which it
  never was.
* **Eight commands that were a bare newline.** A backslash inside `%w[]`
  escapes the newline into a word of its own, so `CLI::COMMANDS` carried eight
  `"\n"` entries beside the real names.

## [1.1.0] - 2026-12-29

The ribbon's buttons do something. Up to 1.0.3 all 79 of them were built,
named, shown and photographed by the visual tests — and connected to nothing.
Pressing one did nothing and said nothing.

### Fixed

* **Every ribbon button is connected and every press answers.** Ten commands
  carry out their work with what the application already has: a new project,
  the reference sources with their licences, the published biodistribution
  studies, the programme milestones, the animal models and what each cannot
  answer, the toxicology studies, the EU and Polish instruments, the consent
  elements, and which deliveries make a modified organism. The rest say what
  they still need — a file, a project, a target — and name the command line
  that does the same work today, because RbBioLab AI's command line is
  complete where its window is not.
* **One panel at a time.** Opening a second panel without taking the first
  away stacked them down the window.

### Added

* **A status line** under the research-use-only banner: what the last command
  answered. A press is never silent.
* **`Gui::Commands`** — one entry per ribbon command, so a command added to
  the ribbon without an answer is a failing spec rather than a dead button.
* **The `ribbon-commands` visual scenario** presses all 79 buttons through
  each widget's own `clicked` signal and reads what came back. A button
  connected to nothing answers nothing, and that is an ERROR with a
  screenshot beside it. The older scenarios called the window's methods
  directly, which is why a ribbon wired to nothing passed them all.

## [1.0.3] - 2026-12-29

1.0.2's AppImage still did not run on a machine with no Ruby. It started the
interpreter inside the image and then could not find the interpreter's own
standard library:

```
`RubyGems' were not loaded.
cannot load such file -- json (LoadError)
```

### Fixed

* **The image names its own standard library.** A Ruby built without
  `--enable-load-relative` — rbenv's, and most distribution builds — looks for
  its standard library under the prefix it was *built* in. That prefix exists
  on the build machine and nowhere else, so the image found the library there
  and the user's desktop found nothing. `AppRun` now puts the bundled
  `lib/ruby/<api>` and `lib/ruby/<api>/<arch>` on `RUBYLIB`, and the Windows
  launchers do the same.
* **The smoke test now proves what it claimed.** It passed on 1.0.2 only
  because the build machine's interpreter was still visible to the image.
  Where the kernel allows a private mount namespace, it covers that prefix
  with an empty directory for the length of the test — which reproduces
  1.0.2's failure exactly and passes on this version.

### Fixed

* **The Windows installer step.** Release run #5 built the whole staged tree —
  interpreter, gems, 63 GTK4 libraries, 21,485 files — and then stopped at
  `& $iscc.FullName`, which is `$null`, because what `Get-Command` returns
  carries `Source`, not `FullName`. PowerShell said only that the expression
  "produced an object that was not valid". Inno Setup is now resolved to a
  path, by name and then by its usual install locations, the path is printed,
  and a run that produces no installer says what the output directory holds
  instead.

* **The release workflow's reproducibility check.** Run #4 failed it: each of
  the two comparison builds compiled the GUI gems again, and two compilations
  of the same extension do not produce the same bytes. The gems are compiled
  once into a cache beside the output and copied into the image, the leftovers
  of compiling them — Makefiles holding the build machine's paths, object
  files, logs — are pruned from both packages, and the workflow installs them
  before the check rather than during it.
* **The Windows build's unpacking step.** `7z` resolves to an MSYS2 shell
  script on any machine with RubyInstaller's devkit, and PowerShell refuses to
  run one in a pipeline. The real `7z.exe` is now found by path and by name.

## [1.0.2] - 2026-12-29

A release that carries its own interpreter. 1.0.1's AppImage asked the host for
a Ruby and most hosts have none, so on Fedora Silverblue and Bazzite it printed
`AppRun: exec: ruby: not found` and stopped there.

### Fixed

* **The AppImage runs on a host with no Ruby.** The interpreter, its standard
  library, the GUI gems, the GTK4 libraries they load and the GObject
  introspection typelibs are staged into the image, and `AppRun` runs the
  interpreter inside the image by its path instead of calling `ruby`. The
  graphics stack — glibc, Mesa, libGL, the Vulkan ICDs, X11 and Wayland —
  stays the host's on purpose: bundling a driver is how an AppImage ends up
  with a black window.
* **The command line found its own library.** `bin/rbbiolab` resolves the
  library with `require_relative("../lib/...")` and was staged one directory
  too high, so it looked for `usr/lib/lib` and found nothing. It now keeps its
  position relative to `lib/` in both packages.

### Added

* **`packaging/smoke.sh`** — the regression test for the bug above. It builds a
  `PATH` holding only the programs the launcher itself needs and no interpreter
  at all, then runs the staged application through it; a host Ruby cannot be
  what answers, because there is none to find. CI runs it on every pull request
  under Xvfb, where it also proves the GUI bindings are inside the image, and
  the release workflow runs it before publishing.
* **A Windows installer.** `packaging/windows/installer.iss` builds a per-user
  installer with Inno Setup — Start menu and optional desktop shortcuts, an
  uninstaller, and the research-use-only notice on the first page. It replaces
  the `ocra` launcher, which installed on no build machine we have.
* **The Windows package carries its own interpreter too.** A portable
  RubyInstaller build, pinned by SHA-256 so a release cannot change because an
  upstream file did, with the GUI gems compiled against the build machine's
  MSYS2 toolchain and the GTK4 DLLs they load copied in beside them. The
  machine it is installed on needs no Ruby, no gems and no GTK4.

## [1.0.1] - 2026-12-29

Releases are built by CI now, so a release is something anyone can reproduce
from a tag instead of something one machine did once.

### Added

* **Release workflow** (`.github/workflows/release.yml`) — a version tag builds
  the Linux AppImage and the Windows x86_64 (MSVC) staged folder, checks that
  the Linux build is reproducible by building it twice and comparing the
  digests, signs each artefact where its key is configured, and attaches the
  artefacts and their `.sha256` files to a **draft** release for a person to
  read and publish. A tag that disagrees with `lib/rbbiolab/version.rb` fails
  the run rather than producing a release nobody can reason about afterwards.
* **RELEASING.md** — the five secrets the workflow reads, what each one is,
  what happens without it, and the repository settings that cannot be changed
  from a build machine. Unsigned is a documented outcome, not a silent one: the
  job summary and the release notes say so in plain words.
* **Passphrase-based signing** — `packaging/appimage/build.sh` takes
  `RBBIOLAB_SIGNING_PASSPHRASE` for a build machine with no terminal to type
  one into, and verifies the signature it just wrote, because a signature that
  does not check out would otherwise be found by whoever downloads it.
* **CI checks the staged tree is reproducible** on every pull request, without
  `appimagetool`: the build stops after staging, which is the part the manifest
  covers. `rake bench` now runs in CI too, so a performance floor is a check
  rather than a thing someone remembers to run.

### Fixed

* The AppImage script no longer leaves an unverified signature behind: it runs
  `gpg --verify` on what it wrote.

## [1.0.0] - 2026-12-29

The first stable release. Two promises: a plug-in written against this version
keeps loading, and a project file saved by it keeps opening.

### Added

* **Frozen plug-in API** (`RbBioLab::Plugins`) — four extension points with
  their contracts: on-target scoring, repair outcome, reference data and
  folding parameters. `compatible?` and `check!` accept a plug-in from this or
  an earlier minor version of API 1.0 and refuse another major version with a
  message saying which side differs. `manifest` prints the whole frozen
  surface, and `PROMISE` says what the freeze does not cover.
* **Project file upgrade path** (`Project::Upgrade`) — schema 1 files are
  migrated to schema 2 when opened, each step recorded and appended to the
  project's audit trail; nothing on disk changes until the project is saved. A
  file written by a later version is refused with an explanation rather than
  opened and stripped of what this release does not understand.
* **Project schema 2** — the file records the release that wrote it, and the
  design's keys are stored so that a project read back from disk behaves like
  one held in memory.
* **Performance harness** (`rake bench`) — a floor for every measurement and
  the machine printed beside the numbers. On the reference container, over
  repeated runs: 30 to 36 Mb/s for a genome-wide scan through the native
  kernel and 0.3 to 0.4 Mb/s through the pure-Ruby fallback, about half a
  second to fold a 100-base RNA, and 18 to 29 secondary-structure assignments
  a second. The floors sit well below those, so a tripped floor means the code
  changed and not that the machine was busy.
* **Reproducible builds** — one timestamp for every staged file, a fixed
  umask, and `SHA256SUMS` over the staged tree. `packaging/verify.sh` builds
  twice and compares: 150 files, identical digests.
* **Explicit signing** — `RBBIOLAB_SIGNING_KEY` produces a detached GPG
  signature for the AppImage, `RBBIOLAB_SIGNING_CERT` Authenticode-signs the
  Windows launcher, and a build without either says plainly that it is
  unsigned.
* **Complete visual coverage** — the Model tab's fold panel and the Reference
  data tab's source list, with the `rna-fold` and `reference-sources`
  scenarios. Every ribbon tab now has a panel and a scenario, and VISUAL.md
  makes that the rule.

### Fixed

* Sequence and dot-bracket lines are set in a fixed-width face. The
  `.monospace` class the panels already used was never defined, so structure
  lines did not align under their sequences — a correct answer drawn as a
  misleading picture.

### Not in this release

* Signed artefacts from this repository: signing needs the owner's key.
* A tested Windows build: the MSVC script is complete and this container is
  Linux, so it is written and unrun, and says so rather than implying otherwise.

## [0.12.0] - 2026-12-29

Our own code where a third party's licence forbids shipping theirs — and an
honest list of where the licence was never the obstacle.

### Added

* **Secondary structure from coordinates** (`Model::SecondaryStructure`) — the
  Kabsch and Sander (1983) electrostatic hydrogen-bond energy, the amide
  hydrogen placed along the preceding residue's carbonyl, and the turn and
  bridge patterns read off the bond map: helices (H, G, I), strands and
  bridges (E, B) and turns (T), with segments, per-chain code strings and the
  share of residues in each. Hydrogen bonds between chains are counted, so an
  inter-chain beta-sheet is found. `agreement` compares the assignment with the
  depositor's own HELIX or SHEET records and says that a difference is not an
  error on either side. On the examples in the test suite it agrees residue for
  residue: 1A8O's five helices and 2BEG's two strand ranges.
* **RNA minimum-free-energy folding** (`Model::Folding`) — the Zuker and
  Stiegler (1981) recursion with traceback, dot-bracket output and base pairs.
  Stacking uses the measured nearest-neighbour set already in the project
  (Xia et al. 1998) and hairpin initiation the published table (Mathews et al.
  1999); bulge, internal and multibranch penalties are this project's own and
  are marked `own` in `PARAMETERS`. Every fold states that its absolute free
  energy is this parameter set's, not a measurement, and `mfe(stacks:)` takes
  a complete table of your own.
* **Licence gap analysis** (THIRD_PARTY_LICENSES.md) — each tool this project
  leaves out, with its licence as published, whether a GPL-3 application may
  ship it, and what RbBioLab AI does instead. Of everything omitted, three
  omissions are caused by a licence (ViennaRNA, inDelphi, NetMHCpan); the rest
  were engineering choices, and the file now says which is which.
* **CLI** — `rbbiolab secondary` and `rbbiolab mfe`; RNA fold and Secondary
  structure on the ribbon's Model tab.
* **Example data** — `examples/1A8O.pdb`, a deposited structure under CC0, so
  the assignment is checked against a real file rather than a fixture written
  to pass.

### Unchanged on purpose

* No protein structure predictor, no MHC binding predictor, no molecular
  dynamics engine and no population-pharmacology model. ROADMAP.md says why
  each one is not feasible rather than leaving it to inference.

## [0.11.1] - 2026-12-29

### Added

* **Animal biodistribution** (`Delivery::Biodistribution`) — where a vector
  went in a published animal study: the tissues in the order that study found
  them, with the species, route, what was measured, the time point and the
  citation. Eight combinations are on record (AAV8, AAV9, AAV5, AAV6, LNP and
  CRISPR-Gold, by intravenous or intramuscular route, in mouse and macaque).
  It prints no quantitative tissue value of its own: `measured` takes your own
  tissue table and gives each share back with its denominator and the reminder
  that a tissue you did not sample is absent from every share. A person is
  refused by any of the names, and a combination nothing was published for gets
  an error rather than an inferred pattern.
* **CLI** — `rbbiolab biodistribution`, with `--serotype`, `--route`,
  `--species` and `--tissues NAME=VALUE`.
* **Ribbon** — an Animal group on the Delivery tab (Animal dose,
  Biodistribution).

## [0.11.0] - 2026-12-29

The translational path: what comes after an edit that works, and the decision
at each gate on the way to a trial.

### Added

* **Milestones** (`Translate::Milestone`) — the seven milestones from target
  selection to a first dose in a person, each naming what it needs, the
  criteria it has to meet and the evidence its gate is judged on. The order is
  a dependency chain, not a schedule, so manufacturing runs beside the biology
  rather than after it.
* **Animal models** (`Translate::AnimalModel`) — each model with both lists:
  what it answers and what it cannot. A humanised mouse (NSG, NBSGW) answers
  engraftment and nothing about immunity, because the missing immune system is
  the point of it; a macaque answers immunity and explicitly not a human dose;
  Townes, mdx and Fmr1 answer a phenotype. `gaps` reports the questions a
  programme's models leave unanswered, and a person is refused as a model
  through the same refusal the delivery layer uses.
* **Safety studies** (`Translate::Toxicology`) — the studies a first dose rests
  on, derived from the delivery and the cells rather than listed flat:
  insertional mutagenesis where the vector integrates, tumorigenicity where the
  cells are expanded or self-renewing, gonadal sampling for a systemic product,
  and always a measured off-target assay and a search for large deletions,
  translocations and chromosome loss. It says that the regulator decides when
  enough has been done.
* **Go / no-go gates** (`Translate::Decision`) — three outcomes, not two.
  Missing evidence returns `insufficient_evidence` and outranks a recorded
  failure, so an absent result is never read as a pass. A verdict names the
  evidence that is missing and the criterion a recorded result failed, and says
  that a gate is a record of a decision rather than a permission.
* **Time and cost** (`Translate::Estimate`) — planning ranges in months, with
  the longest dependency path taken where milestones can run in parallel, and
  the serial figure given too. The statutory clocks are cited to their
  articles: Articles 5 to 8 of Regulation (EU) No 536/2014 and 21 CFR 312.40.
  No cost is invented — quotes are added up, an unpriced stage is named, and
  the total stays empty while any stage is unpriced.
* **Submission dossier** (`Translate::Dossier`) — the clinical-trial
  application in the Common Technical Document's five modules, written to
  Annex I of Regulation (EU) No 536/2014 and Part IV of Annex I to Directive
  2001/83/EC. It fills in the design, the gate's verdict, the GMO status and
  the required non-clinical studies, and lists everything only the sponsor,
  the manufacturer or the investigator can write as outstanding. A refused
  design gets no dossier.
* **Programme tab and panel** — a Programme tab on the ribbon (Path, Evidence,
  Planning) and a panel that leads with the gates, then the unanswered model
  questions, the planning range and the dossier's outstanding documents.
* **CLI** — `rbbiolab milestones`, `gate`, `models`, `studies`, `estimate` and
  `dossier`, with `--milestone`, `--evidence`, `--models`, `--question`,
  `--cells`, `--expanded`, `--local`, `--quotes`, `--held` and `--serial`.
* **Tests** — 37 unit examples, 15 Cucumber scenarios and the
  `translational-path` visual scenario.

### Unchanged on purpose

* No human starting dose is calculated, here or anywhere else in the project;
  module 5 of the dossier says so in writing.
* No programme budget is invented: a figure that was not quoted is not printed.

## [0.10.0] - 2026-12-29

The safety, ethics and law gate, complete. Everything that has to be true
before the work starts, and what is still missing from it.

### Added

* **GMO classification** (`Safety::Gmo`) — contained use or deliberate release,
  the category, the steps and the authority, under Directive 2009/41/EC,
  Directive 2001/18/EC and the ustawa z dnia 22 czerwca 2001 r. o
  mikroorganizmach i organizmach genetycznie zmodyfikowanych, where the
  Minister of Climate and Environment decides and keeps the register. A
  lentiviral vector is a modified organism and is notified before the work
  starts; a ribonucleoprotein, an LNP and a CRISPR-Gold particle are not, and
  the module says that the clinical-trial regime applies in full regardless.
  Edited human cells are not a modified organism under these acts, which is
  said rather than left to inference.
* **Consent** (`Safety::Consent`) — the elements a record has to carry
  (purpose, withdrawal, incidental findings, secondary use, retention, date),
  each with what it is for, because "consent on file" is the sentence under
  which elements quietly go missing. A use outside the consented purpose, a
  consent older than five years and open-ended retention are reported.
* **Genetic data under the GDPR** (`Safety::DataProtection`) — special-category
  data under Article 9(1), the Article 9(2) ground the record actually
  supports (explicit consent only while the record is complete), the
  obligations that follow, and the local-store guarantees: a variant file is
  referenced by path and never copied into the project file, and nothing in
  RbBioLab AI sends genetic data to a network service.
* **Committee workflow** (`Safety::Ethics`) — which committee a study goes to
  in Poland and on what basis, the documents the submission must carry and
  what each is for, the decision states, and the sentence that matters most:
  no answer is not an approval.
* **Development programme** (`Safety::Programme`) — the stages and what each
  produces: non-clinical evidence to OECD GLP (21 CFR Part 58 in the United
  States), manufacturing to EudraLex Volume 4 Part IV, CMC with a potency
  assay that measures editing rather than protein alone, the trial application
  (Regulation (EU) No 536/2014 through CTIS, or an IND under 21 CFR Part 312
  with RMAT, Fast Track and Breakthrough named), first-in-human with a
  starting dose RbBioLab AI does not calculate, and long-term follow-up.
* **Submission packet** (`Safety::Packet`) — assembled from what the project
  already holds and written as Markdown, one file per section plus an index.
  What RbBioLab AI can answer it answers; what only the investigator can write
  stays listed as missing. A refused design gets no packet at all.
* **Curated oversight lists** — the sensitive-gene list grew to 34 entries,
  each with its reason and the kind of oversight it calls for: enhancement,
  trait, heritable pressure, oncogenic, risk of loss, or therapeutic but
  watched. The grouping is RbBioLab AI's own reading of published oversight
  discussion and says so.
* Compliance group on the Safety tab, `Gui::CompliancePanel`, the
  `compliance-packet` visual scenario, and `rbbiolab gmo`, `consent`,
  `privacy`, `committee`, `programme` and `packet`.

### Fixed

* The research-use-only banner could be pushed off the right edge of the
  window by a wide ribbon tab or a panel with a long line. Each ribbon tab now
  scrolls horizontally and each panel is hosted in a scroller. The
  `compliance-packet` visual scenario is what caught it.
* `DataProtection` compared a data entry's kind as a symbol, so a project read
  back from its file was reported as holding no patient data. Kinds are
  compared as strings now.

## [0.9.1] - 2026-12-29

CRISPR-Gold, and the path a somatic therapy has to travel in Poland.

### Added

* **CRISPR-Gold** (`Delivery::Gold`) — a Cas9 ribonucleoprotein and its repair
  template carried on a 15 nm gold particle: thiol-linked DNA on the core, the
  single-stranded donor hybridised to it, the RNP bound through its affinity
  for guide and donor, a silicate shell and an endosome-disrupting PAsp(DET)
  layer (Lee et al. 2017, *Nat Biomed Eng* 1:889). Routes for muscle
  (intramuscular, 5.4 % of dystrophin alleles corrected in mdx muscle against
  0.3 % without the particle) and brain (intracranial, Lee et al. 2018,
  *Nat Biomed Eng* 2:497).
* The formulation carries **no viral genome and no genetically modified
  organism**, which is what changes its regulatory path; `viral?` and `gmo?`
  say so. Every formulation also says what the published work does not show:
  the particle goes only where it is injected, the rates are from mouse
  tissue, no human study of CRISPR-Gold is published, and the polymer is the
  component that limits the dose.
* `Gold.animal_dose` gives the 6 mg/kg Cas9 the founding study injected,
  scaled to one animal. It refuses a person, as every dose in this project
  does, and refuses a species no CRISPR-Gold study has dosed rather than
  scaling between species.
* **Regulatory path** (`Safety::Jurisdiction`) — the instruments a somatic
  editing design travels through in the European Union (Regulation (EC)
  No 1394/2007 on advanced therapy medicinal products, Directive 2001/83/EC
  Annex I Part IV, Regulation (EU) No 536/2014 on clinical trials) and in
  Poland on top of them (ustawa z dnia 9 marca 2023 r. o badaniach klinicznych
  produktów leczniczych stosowanych u ludzi, Dz.U. 2023 poz. 605, art. 9 and
  art. 15–16; ustawa — Prawo farmaceutyczne, art. 38a for the hospital
  exemption), with the body that decides each one.
* A **germline design gets no path at all**: `Article 90(2)` of Regulation (EU)
  No 536/2014 forbids a gene therapy trial that modifies the subject's germ
  line genetic identity, and RbBioLab AI refuses such a design before any
  jurisdiction is consulted. No jurisdiction entry can lift it.
* Every path carries two sentences that belong on it: this is a map of the
  statutes and not legal advice, and a permitted path leads to an authorised
  clinical trial, never to treating someone outside one.
* CRISPR-Gold on the Delivery tab of the ribbon, Regulatory path on the Safety
  tab, the delivery panel teaching about gold particles, the
  `crispr-gold-plan` visual scenario, and `rbbiolab gold` and `rbbiolab legal`.

## [0.9.0] - 2026-12-29

The record behind the result: protocols, inventory, passages, pipelines, the
audit trail and the report that comes out of them.

### Added

* **Versioned protocols** (`Lab::Protocol`) — a protocol is frozen once built
  and identified by the SHA-256 of its content. A change makes a new version
  that names the digest it supersedes, and `diff` says which step was added,
  removed or reworded. An experiment records the digest it followed, so a later
  edit cannot retroactively change what was done at the bench.
* **Inventory** (`Lab::Inventory`) — plasmids, cell lines, oligos, strains and
  reagents, each kind declaring the fields it needs. Every movement is an
  entry: stock is their sum, and taking out more than is there raises rather
  than going negative, because a negative stock in a notebook always means a
  tube was used unrecorded. Restocks carry their lot, low stock is reported at
  a fifth of the opening amount, and a reagent without an expiry date is
  reported as undated rather than as fine.
* **Sample and passage tracking** (`Lab::Sample::Lineage`) — population
  doublings derived from the split ratios, because a 1:2 and a 1:10 split both
  add one passage and differ by more than two doublings. The supplier's usual
  limit is reported, never enforced; STR and mycoplasma results carry their own
  validity windows, and a lineage with no authentication on record says so.
* **Experiment register** (`Lab::Register`) — the counts a dashboard shows and
  the gaps in the graph: an experiment with no conclusion, one with no data, a
  construct nothing was done with, a data file with no checksum, a protocol
  digest no version on hand matches. `verify_data` re-reads every checksummed
  file and reports a missing file as missing rather than as a mismatch.
* **Sealed audit trail** (`Lab::Audit`) — each entry chained to the digest of
  the one before it, so an entry edited or removed later breaks the chain and
  `verify` names the index. A correction is an appended entry naming what it
  supersedes; the superseded entry stays. The sealing proves nothing about
  *who* wrote the file, which would need a signature, and says so.
* **Reproducible pipelines** (`Lab::Pipeline`) — Nextflow and Snakemake
  workflows for the amplicon, off-target and Sanger analyses, with their
  configuration and a README. Container images must be pinned by digest; a tag
  is refused, because a tag moves under the record. A tool with no container is
  listed rather than left out, and `executed?` is `false`: these are the files
  a run needs, not a run.
* **Report export** (`Lab::Report`, `Lab::Pdf`) — the project → construct →
  experiment → data → conclusion chain as HTML or PDF, with the protocol
  version followed, the passage history, the data checksums and the state of
  the audit chain. A section with nothing behind it says so in the section
  rather than being left out. The PDF writer is this project's own, with no
  gem behind it, so an archive copy opens without a dependency years later.
* **Notebook tab** of the ribbon (Record, Protocols, Reproducibility, Report)
  and `Gui::NotebookPanel`, plus the `notebook-record` visual scenario.
* `rbbiolab protocol`, `inventory`, `passages`, `register`, `pipeline`, `trail`
  and `report`.

### Changed

* Every command the ribbon shows is now live; no command is disabled.

## [0.8.0] - 2026-12-26

Structures, energetics and kinetics: the physical objects a design describes.
Nothing here simulates anything RbBioLab AI cannot simulate honestly.

### Added

* **Structure reader** (`Model::Structure`) — PDB and mmCIF, chosen by what the
  file holds rather than by its name. Atoms, residues, chains, per-residue
  confidence, chain bounds and the interface between two chains. Secondary
  structure comes from the file's own HELIX and SHEET records: a DSSP-style
  assignment from coordinates is not computed, and a file without those records
  says so.
* **Structure clients** (`Data::Rcsb`, `Data::AlphaFold`) — cache-first, with
  the coordinate licences recorded in the source registry (CC0 for RCSB,
  CC BY 4.0 for AlphaFold).
* **Complex model** (`Model::Complex`) — sorts the chains of a loaded Cas9
  structure into protein, guide and the two DNA strands by composition,
  measures the interface, and names the PAM-reading (Anders et al. 2014) and
  catalytic residues, which is what tells a nuclease structure from a dead-Cas9
  one. A threaded spacer is reported as what it is: the same coordinates with
  different letters, useful for reasoning about contacts and useless for
  predicting affinity.
* **Energetics** (`Model::Energetics`) — the RNA:DNA nearest-neighbour table
  (Sugimoto et al. 1995) for a guide against its target, and the RNA:RNA table
  (Xia et al. 1998) for the guide folding on itself. Using a DNA:DNA table, as
  a primer calculator does, is wrong here by several kcal/mol. The folding is
  the most stable single hairpin and says so rather than implying a partition
  function.
* **Molecular-dynamics hand-off** (`Model::Dynamics`) — writes the coordinates,
  the run configuration and a README for GROMACS or OpenMM. **Nothing is
  simulated.** The force field assumed is written down, and the solvation,
  ions, equilibration and missing loops the files still need are listed as
  warnings.
* **Kinetics** (`Model::Kinetics`) — a one-compartment vector curve and a
  first-order product curve with the half-lives published animal studies
  measured, for planning when to bleed an animal. A transient payload fades
  instead of holding a plateau, and the sketch says it is a sampling schedule
  and not a pharmacokinetic model.
* **Molecular viewer** (`Render::MolecularView`) — an orthographic projection
  with depth shading in the CPU rasteriser, coloured by chain, by element or by
  prediction confidence in the AlphaFold bands, with a legend. The
  `molecular-viewer` visual scenario draws all three and orbits the structure.
* **Model tab** of the ribbon, and `rbbiolab structure`, `complex`, `duplex`,
  `folding`, `dynamics`, `kinetics` and `view`.

### Safety

* `Model::Kinetics.simulate` refuses a human species, as `Delivery::Animal` and
  `Delivery::Dose` do. QSP and population-pharmacology models are left out of
  this version for the same reason: a population model of human patients would
  be that refusal undone by another name. ROADMAP.md says so.

## [0.7.0] - 2026-12-26

Reading the bench result back into the project. Every rate here is a
measurement with its denominator attached, and every assay says what it could
not have seen.

### Added

* **FASTQ reader** (`IO::Fastq`) — Phred+33 only. A file whose scores cannot be
  Phred+33 is refused by name, because guessing the encoding from the score
  range is how a run ends up analysed against the wrong quality scale.
* **Amplicon pipeline** (`Assay::Amplicon`) — the CRISPResso2 method: distinct
  reads aligned against the amplicon, a change counted as editing only inside a
  quantification window around the cut site, an indel spectrum, an allele table
  and the HDR / end-joining split. Identical reads are collapsed before
  alignment, so a run of a hundred thousand reads is a few thousand alignments.
  A run too small to carry a rate is reported as the pilot it is.
* **Global aligner** (`Assay::Alignment`) — Needleman–Wunsch with a linear gap
  penalty, which keeps one long deletion whole instead of splitting it into
  several short ones.
* **Sanger traces** (`Assay::Sanger`) — an ABIF (.ab1) reader for the channels,
  base calls and peak positions, and a plain `scan,G,A,T,C` table for exports
  and fixtures. An entry the file does not carry is named in the error.
* **TIDE** (`Assay::Tide`) — indel fractions by non-negative least squares over
  control traces shifted by each indel size (Brinkman et al. 2014). The fit
  quality and the upstream aberrance are reported with the fractions, and a
  sample whose trace disagrees upstream of the cut is refused as a measurement.
* **T7E1 / Surveyor** (`Assay::MismatchCleavage`) — the indel fraction from the
  binomial reannealing model, with the assay's usable range, and the plain
  statement that it cannot see an indel shared by every allele.
* **Empirical off-targets** (`Assay::EmpiricalOffTarget`) — importers for
  GUIDE-seq, CIRCLE-seq / CHANGE-seq, DISCOVER-seq and rhAmpSeq, each carrying
  what that assay cannot see, and `compare`, which separates confirmed
  predictions from the measured sites no prediction named.
* **Structural events** (`Assay::Structural`) — large deletions, translocations,
  inversions, chromosome loss and vector integration from split alignments,
  with the warning that an amplicon rate measured on such a sample is an
  underestimate.
* **Cell and immune response** (`Assay::Response`) — the p53 answer to a cut,
  where no response in a pool that edited well is the finding and not its
  absence; pre-existing antibody and T-cell fractions per nuclease; and
  mosaicism, which says when a phenotype belongs to the mixture rather than to
  the edit.
* **Functional readouts** (`Assay::Functional`) — group means and spread, fold
  change, Welch's t and Hedges' g, with no p-value below three replicates.
* **Validation tab** of the ribbon, an amplicon report panel
  (`Gui::AmpliconPanel`) that shows the rate with its denominator, and the
  `amplicon-report` visual scenario.
* `rbbiolab amplicon`, `tide`, `cleavage`, `measured`, `structural`, `p53` and
  `readout`.

### Changed

* The window's widget names moved to `Gui::WidgetIds`, which the panels, the
  visual harness and the Cucumber steps all read.

### Not included

* Chromothripsis detection and Cas9 MHC epitope prediction are named in the
  scope and are not in this version; ROADMAP.md says why for each.

## [0.6.0] - 2026-12-26

Delivery planning: what the editor is made of, what carries it, and what each
choice costs. Every figure carries the study it came from, and nothing here
produces a dose for a person.

### Added

* **Payload formats** (`Delivery::Payload`) — ribonucleoprotein, mRNA + sgRNA and
  plasmid, each with how fast it acts, how long it lasts and what it risks. The
  guide chemistry that made synthetic guides work in primary cells (2′-O-methyl
  and phosphorothioate at both ends, Hendel et al. 2015) is attached to the
  formats that use a synthetic guide and left off the ones that transcribe their
  own.
* **AAV planner** (`Delivery::Aav`) — seven serotypes with their tissues, route
  and seroprevalence; the packaging limit worked out as 4,700 bases less the two
  ITRs; a split-intein strategy when the cargo is over it, with the intein
  overhead counted; and a plain refusal when no strategy carries the cargo
  rather than a plan that cannot work.
* **LNP composer** (`Delivery::Lnp`) — the standard four-lipid composition
  (50 / 10 / 38.5 / 1.5), N/P ratio, particle size and route per target, with
  the composition kept at a hundred per cent when the PEG fraction changes. A
  non-hepatic target is told it needs a fifth charged lipid, because the
  four-lipid particle goes to the liver whatever the plan says.
* **Integrating vectors** (`Delivery::Integrating`) — lentivirus,
  gammaretrovirus, transposon and integrase, with where each inserts, what the
  clinical history showed, and the monitoring that history made standard. The
  risk tier rises in a cell that renews itself, and at the top tier the
  assessment points at a vector that does not integrate.
* **Ex-vivo electroporation calculator** (`Delivery::Dose`) — protein and guide
  per million cells for five cell types, from published protocols, with the
  programme, cuvette volume and expected viability each figure was measured
  with. The safety gate runs before any figure is returned.
* **Animal vector doses** (`Delivery::Animal`) — the systemic vg/kg ranges
  published studies used in mouse, rat, macaque and pig, scaled to one animal's
  weight, with the primate toxicity ceiling marked where studies reported liver
  injury, thrombocytopenia and complement activation.
* **Delivery tab** of the ribbon, a planner panel (`Gui::DeliveryPanel`) showing
  the payload, the vector and every warning, and the `delivery-planner` visual
  scenario that drives it.
* `rbbiolab payload`, `aav`, `lnp`, `vector`, `electroporation` and `animal`.

### Safety

* **No dose for a person.** `Delivery::Dose.systemic` always refuses, and
  `Delivery::Animal.vector_dose` refuses a human by any of the names a person
  goes by. An animal dose per kilogram does not convert into a human one, and
  the refusal says that is what a toxicology package and a physician are for.

### Deferred

* The biodistribution lookup planned for this version is not in it: the build
  environment's automated permission check refuses the file. ROADMAP.md records
  why, so it is not mistaken for a design decision.

## [0.5.1] - 2026-12-26

The plasmid editor's second pass: the map people actually draw, the checks a
vendor runs, and the parts a cassette is made of.

### Added

* **Circular plasmid map** — `Render::Vulkan::Scene#ring` and the arc rasteriser
  behind it, so `Render::PlasmidMap#circular` draws the construct as a ring read
  clockwise from twelve o'clock: backbone, features, reading frames, the sites of
  the unique cutters and the origin. The linear track view stays, and both are
  captured by the visual scenario.
* **Synthesis checks** (`Cloning::Structure`) — hairpins found by anchoring the
  loop and growing the stem outwards, so each is reported once at its longest;
  maximal direct repeats, reported once rather than once per window; GC windows
  and homopolymer runs. A sequence is scored easy, moderate or hard, and the
  report says what made it so. This is a sequence-level check, not a folding
  calculation, and the documentation says so rather than implying an energy.
* **Parts catalogue** (`Cloning::Parts`) — promoters, selection markers, a
  self-cleaving linker, terminators, a regulatory element and recombinase sites,
  each with its catalogued length, its source and its licence. **No part sequence
  ships with RbBioLab AI.** A promoter written from memory would look right and
  be wrong, so the catalogue records what a part is and the bases come from the
  user's own file; a sequence whose length is far from the catalogued one is
  refused as a different part.
* **Cassette builder** (`Cloning::Cassette`) — a selection or expression cassette
  planned from the catalogue alone: its layout, its size, whether it fits an AAV,
  a lentiviral or a plasmid payload, the linker a marker needs after a coding
  sequence, and the attribution line of every part used. It assembles the bases
  once the user has loaded them.
* **Command line** — `rbbiolab cassette` and `rbbiolab structure`.

### Changed

* A visual step records the size of the image it captured rather than the
  scenario's default, so a frame drawn at another size is reported honestly.

## [0.5.0] - 2026-12-26

Repair templates, and the plasmid work that turns a design into something a
vendor can make.

### Added

* **Donor design** (`Design::Donor`) — a repair template for one edit at one cut
  site. The format follows the size of the edit: a single-stranded oligo with the
  asymmetric arms of Richardson et al. 2016, a double-stranded fragment, a
  plasmid, or an AAV donor with the arms each needs. The plan carries the arms,
  the strand it is ordered in, the vendor order line, and the warnings a human
  has to answer: a frameshift inside the coding sequence, an edit on an exon
  boundary, a donor past the synthesis ceiling, arms the locus is too short for.
* **Re-cut blocking** (`Design::Donor::Blocking`) — the repaired allele is kept
  from being cut again by changing the PAM, or the PAM-proximal seed when the PAM
  cannot be changed silently. Inside a coding sequence every change leaves the
  protein untouched, and the plan says which codon each belongs to. A seed-only
  block is reported as the weaker block it is.
* **Plasmid editor** (`Cloning::Plasmid`, `Cloning::Enzyme`, `Cloning::Elements`)
  — 26 restriction enzymes, sites found on both strands and across the origin,
  digests that carry the ends each fragment has, reading frames reported once per
  stop codon, and the short signatures a construct is recognised by.
* **Codon optimisation** (`Cloning::CodonOptimiser`) — human codon usage,
  restriction-site removal and homopolymer control, with the protein as the
  invariant and anything that cannot be fixed reported rather than left silent.
* **Primer design** (`Cloning::Primer`) — nearest-neighbour melting temperatures
  (SantaLucia 1998) and pairs for PCR, qPCR, Sanger and NGS amplicons, each
  chosen from a window of starts so the pair comes out usable.
* **Virtual cloning** (`Cloning::Assembly`) — restriction, Golden Gate and Gibson
  assembly checked on the real sequences, with the bench protocol, and no product
  at all when the junctions cannot work.
* **Export** — a GenBank writer whose output reads back unchanged, SBOL 3 with
  Sequence Ontology roles, and synthesis order sheets with the scale and
  purification each molecule needs. Nothing is uploaded anywhere.
* **Genetic code** (`CodonTable`) — the standard code with human codon usage.
* **GUI** — the ribbon's Construct tab is live (Donor, Plasmid editor, Digest,
  Assembly, Primers, Codon optimise, Export) and the plasmid panel shows a
  construct's map and a digest of it.
* **Rendering** (`Render::PlasmidMap`) — the construct drawn as tracks: origin,
  features, frames, sites and GC-rich stretches, linearised at the origin.
* **Command line** — `donor`, `plasmid`, `digest`, `optimise`, `primers`,
  `assemble` and `export`.

### Changed

* `IO::Genbank` writes as well as reads.
* The ribbon marks AAV, not the plasmid editor, as the example of a command a
  later version will fill in.

## [0.4.1] - 2026-12-26

Off-target search that covers a genome, and the sites a mismatch-only scan
cannot see.

### Added

* **Bulge-tolerant search** — a new Rust kernel aligns a guide against sites
  that carry an extra base (**DNA bulge**) or are missing one (**RNA bulge**),
  the way Cas-OFFinder does, and keeps the best alignment for each site and
  strand rather than one per way of drawing the same loop. The pure-Ruby
  fallback mirrors it, and the suite requires the two to agree alignment for
  alignment, including on a random reference.
* **Bulge-aware scoring** — `OffTargetHit` carries the bulge, its size and its
  offset; a bulged site is rewritten against the guide before it is scored, so
  it is not punished for the frame shift the loop causes, and then takes a
  documented bulge penalty.
* **Genome-wide scan** — `OffTarget.scan_file` reads a FASTA record by record in
  overlapping windows, so memory stays flat however large the genome is. Hits
  carry their record and their position within it; a site found in two
  overlapping windows is reported once.
* **Repair-outcome plug-ins** — `RepairOutcome::Models` mirrors the on-target
  registry, so inDelphi or FORECasT can be installed locally behind the same
  interface. The built-in microhomology model is registered under its own name.
* **Command line** — `rbbiolab offtargets --genome PATH` and `--max-bulge N`,
  with a record column in the table.

### Changed

* `OffTarget.scan` now refuses an oversized reference by naming `scan_file`
  rather than a version that has shipped.

## [0.4.0] - 2026-12-26

Editors, not only nucleases: base editing, prime editing, CRISPRa and CRISPRi,
large insertions, and a prediction of what the cell does with a cut.

### Added

* **Base editors** — `Design::BaseEditor` registers ABE7.10, ABE8e, BE4max,
  evoAPOBEC1-BE4max, YE1-BE4, CGBE1, ABE8e-NG and SaBE4 with their editing
  windows, and plans an edit by asking which windows reach the target base and
  which other bases ride along as **bystanders**. It resolves the strand itself,
  so a T→C is planned as an adenine editor on the other strand, and it returns
  nothing — not an approximation — for a change no editor can make.
* **Prime editing** — `Design::PrimeEditor` designs pegRNAs for substitutions,
  insertions and deletions: PBS tuned by the GC content before the nick, RT
  template covering the edit plus homology, tevopreQ1 or mpknot 3' motif, and
  the nicking guides. A nicking guide covering the edit is reported as **PE3b**
  and offered first; the distance window applies only to plain PE3.
* **CRISPRa, CRISPRi and epigenome editing** — `Design::Modulator` places VPR,
  SAM, KRAB, KRAB-MeCP2, p300, DNMT3A and TET1 by their distance from the TSS,
  along the gene's own direction of transcription, and `tiling_panel` spreads a
  panel out instead of clustering it.
* **Large insertions** — `Design::Integrase` describes the PASTE-style protocol
  for Bxb1, Bxb1-GA and PhiC31: write the attB landing site with a prime editor,
  recombine the cargo in, confirm both junctions. It scans for attP pseudo-sites,
  because that is where an unwanted cassette lands.
* **Repair-outcome prediction** — `Design::RepairOutcome` predicts the deletion
  spectrum with the microhomology score of Bae et al. (2014) and the blunt
  single-base insertion, and reports the **frameshift probability** over the
  whole spectrum. Nested repeats that describe the same allele are counted once,
  by left-normalising the junction.
* **Scoring plug-ins** — `Scoring::Models` registers any callable as a named,
  versioned on-target model, and `Scoring.cfd` accepts a supplied matrix. This is
  how Rule Set 2/3, DeepSpCas9 or the published CFD matrix are used without
  RbBioLab redistributing their weights.
* **Command line** — `rbbiolab editors`, `pegrna`, `modulate`, `insert` and
  `outcomes`, each with a table and a `--json` form.
* **Ribbon** — the Editors group is live (Base editor, Prime editing,
  CRISPRa / CRISPRi, Large insertion), Assessment gained Repair outcomes, and the
  wizard's Editor step is reachable.

### Changed

* `Scoring.on_target` takes `model:`; the built-in heuristic is registered under
  that name, alongside a position-weighted variant.
* The genome-wide and bulge-tolerant off-target search moves to v0.4.1 in the
  roadmap rather than being claimed here.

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
