# RbBioLab AI

A desktop workbench for **in-silico genome-editing design**: reference data, target
selection, nuclease and guide design, repair donors, in-silico cloning, delivery
planning, validation pipelines, modelling, an electronic lab notebook, and a
safety / ethics / law gate that sits *inside* the workflow rather than beside it.

> **Research use only.** RbBioLab AI is a design and analysis tool. Nothing it
> produces is approved, validated, or intended for use in humans. Germline
> (heritable) editing is **not supported** and is blocked by design — see
> [Safety gate](#safety-gate).

## Architecture

| Layer | Technology | Why |
|---|---|---|
| Main program, domain logic, CLI | **Ruby 3.3+** | Expressive modelling of the biology domain; fast iteration |
| Compute kernels (off-target scan, alignment, scoring) | **Rust** (`cdylib`, C ABI) | Genome-wide scans are the hot path; multi-core, no GC pauses |
| Ruby ↔ Rust bridge | `Fiddle` (Ruby stdlib) | No compiler toolchain needed at install time for the pure-Ruby fallback |
| GUI | **GTK4** (`gtk4` gem / ruby-gnome), ribbon instead of a menu bar | Native desktop UI; the released package is the Linux AppImage |
| Rendering | **Vulkan**, devices selected through the loader with `Fiddle`; frames drawn by a deterministic CPU rasteriser until v0.3.1 | Genome / off-target / structure views at interactive frame rates, and identical frames on a machine with no GPU |

Every native capability has a **pure-Ruby fallback**, so the application runs —
more slowly — with no compiled extension and no GPU. `RbBioLab.capabilities`
reports what is active.

## Quick start

```sh
bundle install                      # see below if GTK 4 is not installed
bundle exec rake native             # optional: build the Rust kernels
bundle exec rake test               # unit tests (Ruby and Rust) + linters
bundle exec rake cucumber           # behavioural tests
bundle exec rake visual             # visual scenarios (see VISUAL.md)
bin/rbbiolab help
```

The GTK4 bindings need the GTK 4 development packages (`libgtk-4-dev` and
`libgirepository1.0-dev` on Debian and Ubuntu). On a machine without them, run
`bundle config set --local without gui`: the core, the CLI and the unit tests
work either way, and the GUI visual scenarios report themselves as skipped.

Decide what kind of edit the variant needs, before designing a guide:

```sh
bin/rbbiolab strategy --gene HBB --consequence missense \
  --inheritance recessive --cell-type hspc
```

It classifies the disease mechanism (loss of function, gain of function,
dominant negative, or an honest *uncertain* with the assay to run), resolves the
target cells, ranks the editing strategies that treat it, and says whether a
somatic edit can be enough. The same plan drives the wizard in the ribbon's Home
tab.

Design guides against a FASTA target:

```sh
bin/rbbiolab guides --fasta examples/HBB_exon1.fa --nuclease SpCas9 --top 20
bin/rbbiolab safety --gene HBB --context hspc --delivery rnp
bin/rbbiolab cache
bin/rbbiolab capabilities
```

Design the editor the strategy calls for, not only a cut:

```sh
bin/rbbiolab editors  --fasta examples/HBB_exon1.fa --position 62 --to G
bin/rbbiolab pegrna   --fasta examples/HBB_exon1.fa --position 70 --to T
bin/rbbiolab modulate --fasta examples/HBB_exon1.fa --tss 150 --effector KRAB
bin/rbbiolab insert   --fasta examples/HBB_exon1.fa --position 60 --cargo 4000
bin/rbbiolab outcomes --fasta examples/HBB_exon1.fa --cut-site 41
```

A base-editor design is accepted or rejected on its **bystanders**, so they are
listed with every plan; a pegRNA is reported with its primer binding site,
reverse-transcriptase template and PE3 or PE3b nicking guide; and a cut is
reported with the repair spectrum and the frameshift probability it implies.

Build the editor itself, and find out before ordering whether it can be
delivered:

```sh
bin/rbbiolab domains
bin/rbbiolab fusion --nuclease dCas9 --effector KRAB --linker XTEN --delivery aav
bin/rbbiolab split  --nuclease SpCas9
bin/rbbiolab switches --control-method dTAG --duration 48
bin/rbbiolab coding --coding editor.fa --upstream GCCACC
```

No protein sequence of anyone's editor ships with this application: the
catalogue holds a length, a source and a licence, and the sequence comes from
your own file. A layout with nothing loaded is reported as a layout and a
length, never as an assembled construct, and the AAV budget already has the
promoter and polyA taken out of it before anything is called a fit.

Ask what the edit leaves behind, which the efficiency number does not say:

```sh
bin/rbbiolab alleles    --fasta examples/HBB_exon1.fa --cut-site 41 --junctions 100,500
bin/rbbiolab transcript --allele allele.fa --junctions 100,500
bin/rbbiolab truncation --residues-kept 400 --protein-domains domains.csv
bin/rbbiolab regulation --fasta region.fa --chromosome chr11 --start 1999500 --stop 2000500
bin/rbbiolab silencing  --site aavs1 --promoter EF1a --cassette transgene.fa
```

The repair products are ranked twice: by how often they happen and by what they
leave behind. The two rankings disagree, and both are shown, because a frequent
allele that escapes nonsense-mediated decay and keeps its binding domain is a
dominant-negative rather than a knockout. At an imprinting control region the
answer leads with the warning and names which parental allele carries the mark.

Ask what the patient's immune system will make of it:

```sh
bin/rbbiolab immunity    --antigen SpCas9
bin/rbbiolab epitopes    --residues editor.fa --iedb iedb_export.csv
bin/rbbiolab neoantigens --residues edited.fa --proteome UP000005640.fasta --junction 142
bin/rbbiolab deimmunise  --residues editor.fa --epitope FCPGIIILL
bin/rbbiolab ligandome   --antigen SpCas9 --intended KRTADGSEF
```

There is no binding score of this application's own, and none is invented where
no predictor is installed: MHCflurry is Apache-2.0 and can be installed as a
dependency, NetMHCpan is under a DTU academic licence and cannot be
redistributed, so both are registered plug-ins and neither is reimplemented.
Pre-existing immunity is reported study by study rather than as a prevalence —
the two careful studies of anti-SpCas9 antibodies in healthy adults report
58 % and 2.5 %, and that disagreement is the result.

Plan the experiment that would settle it:

```sh
bin/rbbiolab assays   --family methylation
bin/rbbiolab assays   --assays atac,dcas9_chip --aim "did the effector bind where it should?"
bin/rbbiolab phasing  --locus HBB --platform nanopore --subclone 0.05
bin/rbbiolab peptides --residues edited.fa --region 140-160 --proteome UP000005640.fasta
bin/rbbiolab mosaic   --mean 0.5 --readout methylation
```

Every assay is listed with what it cannot settle, because a plan built from the
assays that were easiest to get working answers the questions those assays
happen to ask. Long reads are a category of their own: sequence and methylation
come off the same molecule, which is the only way to phase an edited allele with
its epigenetic state, and the plan says short reads cannot do this rather than
listing them as equivalent. `peptides` digests the protein and reports whether
any usable peptide covers the edited region at all — an assay whose peptides all
come from elsewhere reports the edited and the unedited protein identically, and
it will look like it is working. `mosaic` writes out the distributions a bulk
mean is consistent with, because a mean of half is equally consistent with every
cell at half and with half the cells.

Write the workflows, and the database the search cannot do without:

```sh
bin/rbbiolab tools      --stage spectrum_search
bin/rbbiolab database   --proteome UP000005640.fasta --alleles predicted.fasta \
  --database search/variants.fasta --label HBB-trial
bin/rbbiolab methylome  --workflow peaks
bin/rbbiolab spectra    --acquisition dda --database search/variants.fasta
bin/rbbiolab provenance --images comet=quay.io/comet@sha256:... --parameters params.yaml
```

A proteomics search identifies a spectrum by matching it against sequences in a
database, and the peptides spanning an edit are exactly the ones a reference
database does not hold. Without them the edited region comes back as nothing
found — which reads as the protein not being there, and means the sequence was
never searched for. `database` builds that file from your own reference
download, the patient's own alleles and the predicted edit products, and gives
you the checksum to record with the result. Nothing in `tools` ships with this
application: MSFragger is academic-use-only, DIA-NN has required a paid licence
since 1.9.2 and modkit is under Oxford Nanopore's own licence, so none of them
is on a default path and each is named only where you say you have it.

Characterise what is in the vial, and read the blood afterwards:

```sh
bin/rbbiolab attributes --product aav --attributes empty_capsids=0.22
bin/rbbiolab impurities --impurities endotoxin=0.05,host_cell_proteins=40
bin/rbbiolab stability  --residues editor.fa
bin/rbbiolab biomarkers --panels complement,inflammation --delivery systemic
bin/rbbiolab durability --mark 5mC --interval 90 --dividing
```

No limit is printed anywhere here and no value is called acceptable: each
measurement is shown with what it was compared against, which is nothing,
because a specification is the sponsor's to propose and the regulator's to
accept. An attribute nobody measured is shown as missing rather than passing,
and each impurity assay carries the blind spot of its own method — what an
antiserum does not bind is not reported as absent. `stability` finds the places
in a sequence where a modification can happen and says plainly that a motif is
not a rate. `durability` turns the epigenetic question into the five things
that decide it, and the interval you measured over is the claim: nothing here is
permanent.

Read the data on one ruler:

```sh
bin/rbbiolab browse   --cell-type HSPC --locus 5225000-5230000 \
  --layers accessibility=5226000-5226400:0.8,guides=5226110-5226133 --output locus.png
bin/rbbiolab heatmap  --reads 11111,11111,00000,00000 --positions 1,2,3,4,5
bin/rbbiolab contacts --matrix "1|0.7|0.1,0.7|1|0.2,0.1|0.2|1" \
  --bins 5220000,5240000,5260000 --bin-size 20000 --boundaries 5240000 \
  --reach-genes HBB=5225464-5229395 --position 5226000
bin/rbbiolab residues --structure-file examples/1A8O.pdb --variant-residues A:160:p.Leu160Pro
bin/rbbiolab linear   --residue-count 480 --ruler-domains kinase=40-300 --ptms 221 \
  --coverage 40-120,300-480 --edit-region 121-180
bin/rbbiolab ions     --peaks "147.1128|2400,262.1397|900" --peptide PEPTIDEK
```

Every view prints what it draws before it draws it, so the picture and the
report cannot disagree. A frame is written only where `--output` says so, and
the line that reports it names the CPU rasteriser that drew it. Two biosamples
are refused on one frame rather than averaged, a CpG no read covered is left as
background instead of being drawn as a zero, and `linear` says in its title
whether any peptide covered the edited region at all — which is the question
that decides whether a proteomics run could have seen the edit.

Put the levels side by side and read the disagreements:

```sh
bin/rbbiolab chain     --measurements intervention=0.8,transcript=0.3,protein=0.95 \
  --cell-type HEK293
bin/rbbiolab disagree  --measurements intervention=0.8,protein=1.0 --cell-type HEK293
bin/rbbiolab allelic   --edited-allele 1 --other-allele 4 --phased
bin/rbbiolab verify    --levels methylation,transcript,protein --time-points 0,14,28
bin/rbbiolab threshold --response 1.0=1.0,0.6=0.9,0.4=0.5,0.2=0.1 --model-system mouse
```

The chain is drawn so that the disagreements become visible, because a
disagreement between two levels is a finding: an edit in most molecules with an
unchanged protein points at an allele that escapes decay, a protein with a long
half-life, or an assay whose peptides never covered the edited region — and
`disagree` sends you to the last of those first, because it is the cheapest to
check and the only one that invalidates the measurement instead of explaining
it. Nothing decides which of two disagreeing measurements is wrong; that needs a
third assay rather than an argument. `threshold` fits the protein level your
readout turned at in the system you measured, and refuses a human system by
name: a model whose subject is a patient is the no-human-dose refusal under
another name.

Search a whole genome for off-targets, including the sites that only pair by
looping a base out:

```sh
bin/rbbiolab offtargets --spacer GCAACCTCAAACAGACACCA \
  --genome GRCh38.fa --max-mismatches 3 --max-bulge 1 --top 50
```

The genome is read record by record in overlapping windows, so memory stays
flat however large the FASTA is.

Check the candidates against one patient's genome, so a guide whose PAM or seed
region carries a variant is rejected before it is ordered:

```sh
bin/rbbiolab guides --fasta examples/HBB_exon1.fa \
  --variants examples/patient_HBB.vcf --chromosome 11
```

Design the repair template for an edit, and the cloning that gets it into a
vector:

```sh
bin/rbbiolab donor --fasta examples/HBB_exon1.fa --position 120 --to A --cds 0-300
bin/rbbiolab plasmid --genbank vector.gb
bin/rbbiolab assemble --genbank vector.gb --insert cassette.fa \
  --route gibson --enzymes EcoRI
bin/rbbiolab export --genbank vector.gb --format order --output order.csv
```

The donor says which format it is, how long its homology arms are, how the
repaired allele is kept from being cut again, and what a vendor should make. No
design leaves the machine: the order sheet is a file you send yourself.

Plan how the editor reaches the cells, and what each choice costs:

```sh
bin/rbbiolab payload --payload rnp
bin/rbbiolab aav --tissue liver --cargo 4800
bin/rbbiolab lnp --tissue liver
bin/rbbiolab vector --vector lentivirus --cell-type hspc
bin/rbbiolab electroporation --cell-type t_cell --cell-count 2000000
bin/rbbiolab animal --species macaque --serotype AAV8 --weight 4.0
```

Every figure comes with the study it was measured in and with what it does not
cover. **RbBioLab AI does not calculate a dose for a person**: `electroporation`
is a bench figure per million cells, `animal` gives the dose a published study
of that species used, and both a systemic dose and a human species are refused
outright, because converting an animal dose per kilogram into a human one is
what a toxicology package, a regulatory file and a physician are for.

Read the bench result back in, and see what the measurement does not cover:

```sh
bin/rbbiolab amplicon --fastq edited_R1.fastq --fasta amplicon.fa --position 60
bin/rbbiolab tide --control control.ab1 --trace edited.ab1 --position 180
bin/rbbiolab cleavage --bands 1000,250,250
bin/rbbiolab measured --assay guide_seq --table guide_seq_sites.csv
bin/rbbiolab structural --table alignments.csv --position 5226050
bin/rbbiolab p53 --expression CDKN1A=1.0,MDM2=1.05,GADD45A=0.95
```

An editing rate is reported with the number of reads behind it, a TIDE
decomposition with its fit quality, and a gel with the range it can quantify.
Where the data cannot support a claim, RbBioLab AI says so instead of printing
a number: a run of forty reads is a pilot, a decomposition that explains a
third of the signal is a failed fit, and a phenotype measured on a mosaic pool
belongs to the mixture.

Look at the structure behind the design, and sketch what a study will see:

```sh
bin/rbbiolab structure --pdb 4OO8
bin/rbbiolab complex --pdb 4OO8 --spacer GTAACGGCAGACTTCTCCTC
bin/rbbiolab duplex --spacer GTAACGGCAGACTTCTCCTC
bin/rbbiolab folding --spacer GGGGCCCCAAAGGGGCCCC
bin/rbbiolab view --uniprot Q99ZW2 --mode confidence --output cas9.png
bin/rbbiolab dynamics --pdb 4OO8 --engine gromacs --output md
bin/rbbiolab kinetics --species macaque --vector AAV8
```

`dynamics` writes the input a molecular-dynamics engine needs and runs nothing:
the force field it assumed is in the files, and so is the preparation they
still need. `kinetics` sketches when to sample an animal study from published
half-lives, and refuses a person, as every dose in the project does.

Plan a non-viral delivery, and read the law that governs it:

```sh
bin/rbbiolab gold --tissue muscle --species mouse --weight 0.025
bin/rbbiolab legal --jurisdiction pl --gene DMD --tissue muscle
```

`gold` composes a CRISPR-Gold particle — a Cas9 ribonucleoprotein and its
repair template on a 15 nm gold core, injected into the tissue to be edited
(Lee et al. 2017, *Nat Biomed Eng* 1:889). It carries no viral genome and no
genetically modified organism, and it says what the published work does not
show: the particle goes only where it is injected, and no human study of it
has been published. The dose it gives is the one a published study injected
into an animal; for a person it refuses, as every dose in this project does.

`legal` lays out the instruments a somatic design travels through — the ATMP
regulation, the clinical trials regulation, and in Poland the 2023 clinical
trials act and the hospital-exemption article of the pharmaceutical law — with
the body that decides each step. A germline design gets no path at all:
Article 90(2) of Regulation (EU) 536/2014 forbids it, and the gate refuses it
before a jurisdiction is read. This is a map of the statutes, not legal advice,
and a permitted path leads to an authorised clinical trial, never to treating
someone outside one.

Answer what has to be true before the work starts:

```sh
bin/rbbiolab gmo --delivery lentivirus --host "human primary cells"
bin/rbbiolab consent --consent consent.json --intent "sickle cell correction"
bin/rbbiolab privacy --project hbb.rbbiolab.json --consent consent.json
bin/rbbiolab committee --study clinical_trial --documents protocol,consent_form
bin/rbbiolab programme --jurisdiction us
bin/rbbiolab packet --project hbb.rbbiolab.json --consent consent.json --output submission
```

A viral vector is a genetically modified organism and the work is contained use
notified before it starts; a ribonucleoprotein or a CRISPR-Gold particle is
not, and the clinical-trial regime applies either way. Genetic data is
special-category data under Article 9(1) of the GDPR, and RbBioLab AI keeps it
in the local project store by design, not by configuration. A consent record is
checked element by element, because "consent on file" is the sentence under
which elements go missing. `packet` assembles the committee submission from
what the project already holds and leaves the documents only the investigator
can write listed as missing — and a refused design gets no packet at all,
because there is nothing to submit.

Check what this release promises to keep stable, and measure it:

```sh
bin/rbbiolab capabilities
bundle exec rake bench
packaging/verify.sh
```

Version 1.0 freezes two things. The plug-in API — on-target scoring, repair
outcome, reference data and folding parameters — keeps its interfaces, so a
model you install today still loads after the next release; within API version
1.0 an extension point may gain optional arguments and nothing else. And the
project file: a file written by an older version is upgraded when it is opened,
with the upgrade written into the project's own audit trail, while a file from
a *newer* version is refused rather than opened and quietly stripped.

`rake bench` measures the work whose cost you notice, against a floor for each
measurement, and prints the machine beside the numbers; on the reference
container a genome-wide scan runs at 30 to 36 Mb/s through the native kernel
and 0.3 to 0.4 Mb/s through the pure-Ruby fallback. `packaging/verify.sh` builds twice and
compares the digests, so reproducibility is checked rather than claimed.
Signing is explicit: set `RBBIOLAB_SIGNING_KEY` for the AppImage, and a build
without a key says in plain words that it is unsigned.

**The release is a Linux x86_64 AppImage and nothing else.** The Windows
installer was withdrawn in 1.2.1 after four versions in which it never started
on the one desktop that tried it; nothing in the code refuses Windows, and
RbBioLab AI still runs there from a source checkout with the gems installed,
but no package is built, signed or promised for it.

The AppImage carries its own interpreter: Ruby, its standard library, the GUI
gems, the GTK4 libraries and the typelibs, with its launcher running that
interpreter by its path. A machine with no Ruby and no GTK4 runs it —
`packaging/smoke.sh` checks exactly that, by running the staged tree through a
`PATH` with no interpreter on it. What is deliberately not bundled is the
graphics stack: glibc, Mesa, libGL, the Vulkan ICDs, X11 and Wayland have to be
the host's own.

Releases are built by CI. Pushing a version tag runs
[`.github/workflows/release.yml`](.github/workflows/release.yml), which builds
the AppImage on a hosted runner, checks it twice over for
reproducibility, signs it where the key is in the repository's secrets,
and leaves a draft release for a person to read and publish — it never
publishes by itself and never signs with a key that is not there.
[RELEASING.md](RELEASING.md) lists the secrets and settings only the repository
owner can add, and what happens without each of them.

Every button in the ribbon has a window, and every command the command line
understands has one too — that is what version 2.0.0 means here, and a spec
holds the claim up against `CLI::COMMANDS` so a command added later cannot
quietly exist only in the terminal. The window opens a FASTA, GenBank, GFF3 or
VCF file and a project, keeps what is open where every command finds it, and
writes the project back; a file is named once, not once per command. A window
that asks for nothing, such as Capabilities or About, answers as soon as it is
pressed.

The keyboard reaches everything. Eleven accelerators cover the commands used
all day — Ctrl+O to open, Ctrl+S to save, Ctrl+G to find guides, Ctrl+E to run
the safety gate, F1 for About — and Ctrl+K focuses a search that matches a
command's label, its id, or the name the command line uses for it. Enter
presses the button a mouse would press, so a command behaves the same whichever
way it was reached.

Both front ends read one declaration of every input (`RbBioLab::Parameters`):
the command line's flags and help text are built from it, and so are the
window's fields, so neither can ask for something the other does not
understand. A long command runs off the main loop with a Cancel that stops the
work rather than only the listening.

Work out secondary structure and fold an RNA without anyone else's binary:

```sh
bin/rbbiolab secondary --file examples/1A8O.pdb
bin/rbbiolab mfe --spacer GUUUUAGAGCUAGAAAUAGCAAG
```

`secondary` assigns helices, strands and turns from the coordinates by the
published Kabsch and Sander hydrogen-bond energy, implemented in this project,
and compares the result with the HELIX and SHEET records the depositor wrote —
a difference is not called an error on either side. `mfe` folds an RNA by the
Zuker recursion, also implemented here, because ViennaRNA's terms do not allow
a GPL-3 application to ship it. Its stacking parameters are measured; its loop
penalties are this project's own, and every fold says so, because the structure
is meaningful where the absolute free energy would be overstated. A complete
parameter table of your own can be passed in.

THIRD_PARTY_LICENSES.md lists every tool this project leaves out, its licence
as published, and whether the licence is really the reason it is absent — for
most of them it is not.

See where a vector went in a published animal study, and what your own
measurements say:

```sh
bin/rbbiolab biodistribution --serotype AAV9 --species macaque
bin/rbbiolab biodistribution --tissues liver=1200,heart=300,spleen=100
```

The tissues come back in the order the study found them, with the species, the
route, the time point and the citation — and with no quantitative value of
RbBioLab AI's own, because a tissue figure belongs to the study that measured
it. Give your own tissue table and each share comes back with its denominator
and with the reminder that a tissue you did not sample is absent from every
share. A person is refused here as everywhere else in the delivery layer, and
a combination nothing was published for gets an error rather than a guess.

Look at the path from a working edit to a trial:

```sh
bin/rbbiolab milestones
bin/rbbiolab gate --milestone lead_selection --evidence-file evidence.json
bin/rbbiolab models --models nsg,mdx
bin/rbbiolab studies --delivery lentivirus --cells hspc
bin/rbbiolab estimate --quotes quotes.json
bin/rbbiolab dossier --project hbb.rbbiolab.json --delivery lentivirus --cells hspc
```

A gate has three outcomes rather than two: a gate whose evidence is missing
returns insufficient evidence, because an absent result is not a positive one.
An animal model is reported with both lists — a humanised mouse answers
engraftment and nothing about immunity, a macaque answers immunity and
explicitly no human dose — and `models` names the questions a programme's
chosen models leave unanswered. `studies` derives the safety studies from the
delivery and the cells, and says that the regulator decides when enough has
been done. `estimate` answers in ranges of months, cites the statutory clocks
to their articles, and prints no cost it was not given: a stage with no quote
is named and the total stays empty. `dossier` lays the application out in the
five modules of the Common Technical Document, fills in what the project holds
and leaves everything else outstanding — and module 5 says in writing that
RbBioLab AI does not calculate a starting dose for a person.

Keep the record behind the result, and write the report that comes out of it:

```sh
bin/rbbiolab protocol --protocol rnp_electroporation.json --output v1.json
bin/rbbiolab inventory --inventory freezer.json --item "Cas9 protein" --amount 85 --consume
bin/rbbiolab passages --name HEK293T-HBB --cell-type hek293t --passage 8 --passages 4,8
bin/rbbiolab register --project hbb.rbbiolab.json
bin/rbbiolab pipeline --kind amplicon --engine nextflow --output pipeline
bin/rbbiolab trail --project hbb.rbbiolab.json --seal --audit audit.json
bin/rbbiolab report --project hbb.rbbiolab.json --output report.pdf --format pdf
```

A protocol is frozen once built and identified by the digest of its content, so
a later edit makes a new version instead of changing what was followed at the
bench. The freezer's stock never goes negative. Passages are counted in
population doublings derived from the split ratios, not in splits. `pipeline`
writes the workflow files and pins every container by digest — a tag is
refused — and runs nothing. `trail` chains the audit entries so a later change
breaks the chain at a named entry, which is all a seal can show: it does not
say who wrote the file. The report says in each section when nothing is on
record, and the PDF is written without a third-party library so an archive copy
still opens years from now.

Crop loci are the fourth kind of question **[v3.4.0]**. `genomes` lists the five
crop assemblies the tutorials use, with the ploidy of each and what is missing
from it. `homoeologs` takes one spacer and the copies of a gene a polyploid
carries and says, copy by copy, whether it cuts, where, and on which strand —
a copy that is not handed in is reported as not handed in, never as absent.
`excise` prices a pair of cuts as geometry: the bases between them, whether the
remainder stays in frame, and the junction the ends would make, with inversion
named first among the outcomes and no rate attached to any of them. `ebe` finds
the promoter elements a user names in a promoter they loaded and says which
guides overlap one and which cut inside one — a broken element is not a
knocked-out gene, and no element sequence ships with the application.

Farm-animal loci are the fifth kind of question **[v3.5.0]**. `herds` says
whose genome each farm reference assembly is — the breed, the sex and the
generation length of the one animal behind it — and warns where that animal
already carries the allele a project would install. `variation` places the
variants segregating in a breed against one guide and separates a variant that
breaks the PAM from one in the seed and one that only changes the codon.
`founder` says what the first animal is for each route into a species, and
lists what is still owed before there is a line; no efficiency and no
timetable are given. `carriers` reports the published surveys of a disease
allele one by one, with the breed, the country and the number of animals
behind each, and works the user's own genotype counts out over their own
denominator.

What an edit does to splicing is the sixth kind of question **[v3.6.0]**.
`splice` scans a locus for the 5' donor and 3' acceptor consensus on both
strands and reports how much of the consensus each match keeps, calling none
of them a splice site. `cryptic` puts an allele beside its reference and
reports the sites one gained and the other lost, which is how a change deep
inside an intron that alters no amino acid turns out to put a whole cryptic
exon into the transcript. `skipping` does the arithmetic of leaving exons out:
whether the reading frame reads through, which exons end up next to each
other, and the difference between the exons a deletion has already removed and
the ones a treatment would remove as well. None of the three gives a share of
transcripts, because whether a site is used is read from RNA.

Reference data is fetched into a local cache and everything works offline once
it is there; `RBBIOLAB_OFFLINE=1` refuses a cache miss by name instead of going
to the network.

## Documentation

* [KNOWLEDGE.md](KNOWLEDGE.md) — project rules and the description of every function in the roadmap and the visual-test system
* [docs/tutorials/](docs/tutorials/README.md) — twenty projects, five on crop
  diseases, five on farm-animal diseases and ten somatic projects on inherited
  human diseases, worked through the windows from
  beginning to end, with screenshots taken from the running application and the
  published study each one is checked against; the same tutorials are served as
  a React and Bootstrap site from `site/`
* [ROADMAP.md](ROADMAP.md) — versions v0.1 → v3.6.0, built and documented, then
  two plans: the complete GUI (every command of the command line mapped to the
  window that covers it) and the scope extension of modules 14 to 25
  (v2.1.0 → v3.0.0: chromatin, the epigenome, the proteome and the pipelines
  and interface they need — planned, not built)
* [VISUAL.md](VISUAL.md) — visual-test rules (PNG sequences, INFO / WARNING / ERROR)
* [CHANGELOG.md](CHANGELOG.md) — what changed, per release
* [RELEASING.md](RELEASING.md) — how a release is built, signed and published
* API reference: `rake rdoc` → `doc/index.html`

## Safety gate

The safety module is a gate, not a report. Any design that targets a germline
context (zygote, embryo, gamete, germline cell type) is rejected before it can
reach construct design, and designs touching curated sensitive-gene lists are
flagged for oversight. See `lib/rbbiolab/safety/` and KNOWLEDGE.md §10.

## Licensing

* **Code** — GNU General Public License v3.0 or later ([LICENSE](LICENSE))
* **Documentation and content** — Creative Commons Attribution-ShareAlike 4.0 International ([LICENSES/CC-BY-SA-4.0.txt](LICENSES/CC-BY-SA-4.0.txt))

Third-party libraries and reference datasets keep their own licences; they are
recorded in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) and no dataset is
redistributed inside this repository.
