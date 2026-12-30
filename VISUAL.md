# VISUAL.md — visual testing rules

Visual tests capture **PNG screenshot sequences** and describe them to an AI
reviewer as a list of findings with severity **INFO**, **WARNING**, or **ERROR**.
They complement unit tests; they never replace them.

## 1. When a frame is captured

A frame is captured after every *unit operation*:

1. **Mouse operation** — one click, double click, drag start, drag end, scroll step, hover that changes state.
2. **Keyboard operation** — one key press that changes state, one committed text entry, one shortcut.
3. **Render operation** — every *n* significant frames of a Vulkan render loop. A
   frame is *significant* when the scene changed: camera moved, data reloaded,
   selection changed, or an animation step ran. `RbBioLab::Visual::Reporter`
   defaults to `n = 10` and the value is set per scenario with
   `significant_frame_interval`.

Each capture is one step in a sequence. A sequence belongs to one scenario and is
ordered; the order is part of the artefact.

## 2. File layout

```
artifacts/visual/<scenario-slug>/
  0001_open-project.png
  0002_click-guide-row.png
  ...
  sequence.json
  report.md
```

* File name: `%04d_<operation-slug>.png`, numbered from 1, never renumbered.
* `sequence.json` holds, per step: index, file, operation kind
  (`mouse` | `keyboard` | `render`), operation description, widget or scene path,
  capture timestamp (UTC, ISO 8601), image size, SHA-256, and the findings.
* `report.md` is the human- and AI-readable rendering of the same data.

## 3. Finding severities

| Severity | Meaning | Effect on the test run |
|---|---|---|
| **INFO** | Expected, correct state worth recording: what should be visible, what the step proved. Every step has at least one INFO finding. | none |
| **WARNING** | Cosmetic or tolerable deviation: minor layout shift, contrast below target, slow but completed frame, placeholder content, non-blocking truncation. | run continues, exit code 0, warnings summarised |
| **ERROR** | The screenshot contradicts the intended state: missing or wrong widget, unreadable text, wrong colours for a semantic state, render artefact, blank or black frame, crash dialog, or a safety banner that is absent when it is required. | the scenario fails, exit code 1 |

A step with no ERROR and no WARNING is a pass.

## 4. How a step is described to the AI reviewer

Each step is handed over as one block:

```
STEP 0007  kind=mouse  scenario=guide-table-sorting
operation: click column header "Off-target score"
expected:  rows sorted ascending by off-target score; sort arrow on that header;
           selection preserved; row count unchanged (128)
image:     0007_click-offtarget-header.png (1280x800)
findings:
  INFO    sort indicator rendered on "Off-target score", ascending
  INFO    row count 128 unchanged
  WARNING header label truncated to "Off-target sc..." at 1280 px width
```

Rules for the description:

* State the **expected** state before the findings, in the same words the test
  author used; the reviewer judges the image against that text.
* One finding per observation. Never merge two observations into one line.
* Name widgets by their accessibility name or GTK widget id, never by position
  alone ("the second button" is not an acceptable reference).
* Quote text that must be visible exactly, including units and thousands separators.
* For render steps, state the frame index, the camera state and the expected
  primitive counts.
* Never describe what is *not* in the image unless its absence is the finding.

## 5. Baselines and diffs

* A scenario may carry a baseline sequence under `spec/visual/baselines/<slug>/`.
* Comparison is perceptual, not bit-exact: per-pixel difference above 2 % of the
  image area is a **WARNING**; above 10 %, or any difference inside a region
  marked `critical` in the scenario, is an **ERROR**.
* Regions are declared per scenario (`critical_regions`), e.g. the safety banner,
  the germline-block dialog, numeric score columns.
* Baselines are updated only in a commit that says why, and the old baseline stays
  in history.

## 6. Determinism

Visual runs set: fixed window size (default 1280×800), fixed scale factor 1,
disabled animations unless the scenario tests one, a fixed clock
(`RBBIOLAB_FAKE_CLOCK`), a fixed random seed (`RBBIOLAB_SEED`), the bundled test
font, and the software Vulkan device when `RBBIOLAB_VK_SOFTWARE=1`. A run that
cannot set these records an ERROR finding `non-deterministic environment`.

## 7. Required scenarios

Every GUI feature in [ROADMAP.md](ROADMAP.md) ships with at least one scenario.
These are mandatory from v0.1 and must never regress:

| Slug | Kind | What it proves |
|---|---|---|
| `app-startup` | GUI | shell opens, ribbon present, research-use-only banner visible |
| `ribbon-tabs` | GUI | every ribbon tab opens and shows its own groups; there is no menu bar |
| `project-dashboard` | GUI | the open project, its counts and its safety status render |
| `sequence-view-scroll` | GUI | sequence scrolls, coordinates track the viewport |
| `guide-table-sorting` | GUI | sorting reorders the rows and changes nothing else |
| `offtarget-mismatch-view` | GUI | off-targets listed with their mismatch positions |
| `germline-block-dialog` | GUI | a germline design is refused and the refusal is visible and final |
| `wizard-strategy` | GUI | the wizard opens from the ribbon, ranks the strategies and explains the recommendation |
| `plasmid-editor` | GUI | a construct's map, its features and the fragments a digest gives |
| `delivery-planner` | GUI | the payload, the vector carrying it and the warnings both carry |
| `amplicon-report` | GUI | an editing rate with the reads behind it, and its warnings |
| `notebook-record` | GUI | the record behind an experiment and the gaps in it |
| `crispr-gold-plan` | GUI | the particle, its layers and the limits printed with them |
| `compliance-packet` | GUI | the gate's verdict, the prepared sections and what is still missing |
| `translational-path` | GUI | the gates, the questions the models leave open, the outstanding dossier |
| `rna-fold` | GUI | a fold with its dot-bracket aligned under the sequence, and the caveat beside the energy |
| `reference-sources` | GUI | every data source with its licence, restricted ones marked |
| `ribbon-commands` | GUI | every ribbon button pressed through its own `clicked` signal; a button that answers nothing is an ERROR |
| `open-and-save` | GUI | a file opened from the window and a project written from it, with what the window holds after each |
| `command-form` | GUI | a command's form, its fields built from the parameter declarations, and what Run kept |
| `design-guides` | GUI | the guide designer driven through its own form: candidates, their scores, and the model that ranked them |
| `design-offtargets` | GUI | an off-target scan, each hit with its bulge beside its mismatches |
| `design-editors` | GUI | repair outcomes with their frameshift, and a substitution no base editor can make |
| `construct-donor` | GUI | the donor designer driven through its own form: the template and the length of each arm |
| `construct-map` | GUI | the plasmid map and a digest, each fragment with the end it is left with |
| `construct-cassette` | GUI | a cassette as a layout with its length, and the source and licence of every part |
| `delivery-planner-window` | GUI | the payload and an AAV cargo that does not fit, each answered through the window's own form |
| `delivery-animal-refusal` | GUI | an animal dose beside the refusal a dose for a person answers with, shown in the window |
| `validation-amplicon` | GUI | an editing rate shown with the reads analysed and the reads discarded |
| `validation-sanger` | GUI | a TIDE decomposition with the fit quality that says how much of it to believe |
| `model-structure-window` | GUI | a structure read in the window, and the assignment that follows on the model it kept |
| `model-folding-window` | GUI | a fold with its dot-bracket line under the bases, and the line that keeps its energy from being read as a measurement |
| `notebook-inventory` | GUI | an item added and then taken from, so that what is left is visibly the sum of the movements |
| `notebook-trail` | GUI | a sealed audit trail with the line that keeps a seal from being read as a signature |
| `safety-gate-window` | GUI | a germline design refused in the window itself, and a somatic one getting through |
| `safety-compliance` | GUI | the GMO, committee, packet and estimate windows, read for what they do not claim |
| `keyboard-access` | GUI | an accelerator and the command search driven from the keyboard, including a search that matches nothing |
| `application-windows` | GUI | capabilities, the reference sources with their licences, and the reach of a preference |
| `ribbon-icons` | GUI | all eleven tabs drawn with their icons, where a glyph the font cannot draw shows as a box |
| `file-dialog` | GUI | the real GTK file chooser opened by Open FASTA, photographed while it is open and then cancelled |
| `epigenome-cell-type` | GUI | the Epigenome tab: a query pressed with the cell type empty, the window's refusal, then the same query answered once the cells are named |
| `epigenome-evidence` | GUI | methylation with its coverage, the imprinting control region flagged, and a methylation clock shown as the model's output with every claim's evidence level |
| `chromatin-scored-guides` | GUI | the candidate table with its chromatin column beside the sequence score, and the cells it was read in named on screen |
| `closed-chromatin-warning` | GUI | a target in closed chromatin: the candidate kept in the table with its reason, the alternatives offered, and the term described as a heuristic |
| `epigenome-repression` | GUI | the effector catalogue, then a repressor placed against a start site: the distance column beside the sequence score, and the sentence that no double-strand break is not no risk |
| `epigenome-activation` | GUI | the same window designing for VPR: the question stated as how much rather than whether, and no fold-change anywhere in the answer |
| `epigenome-methylation` | GUI | the writer catalogue with the interval each effect was measured over, then a methylation plan: the CpGs in reach, the neighbouring gene inside the mark's spread, and no word claiming permanence |
| `dcas9-binding-offtargets` | GUI | the binding scan with its seed column, no nuclease specificity score beside it, and the sentence saying why that score would be the wrong model |
| `tad-neighbours` | GUI | every gene in the contact domain listed for a boundary target, with the sentence that a boundary is not a single-gene intervention |
| `proteome-sources` | GUI | every proteome source with its licence on screen and the restricted ones marked, shown before anything is fetched |
| `effector-fusion` | GUI | a fusion laid out on screen with its cargo budget, and the sentence that it is a layout and not an assembled construct |
| `intein-split` | GUI | both halves checked against the AAV allowance, and a split inside a domain warned about in the title |
| `protein-consequence` | GUI | a transcript that escapes decay shown as making a protein, and a surviving product named as a dominant-negative in the title |
| `imprinted-locus-warning` | GUI | the imprinting warning in the result title, with the parental allele that carries the mark named on screen |
| `epitope-map` | GUI | the peptide list on screen with no binding score of the application's own, and the licences that are the reason for it |
| `pre-existing-immunity` | GUI | every published figure with its assay and cohort, and the twentyfold disagreement between the studies in the title |
| `long-read-phasing` | GUI | the phasing plan with coverage per allele, and the sentence that short reads cannot put sequence and methylation on one molecule |
| `peptide-coverage-of-the-edit` | GUI | a tryptic digest that covers nothing of the edited region, said in the title, with the protease that would see it offered |
| `variant-fasta` | GUI | the variant database on screen with each sequence's provenance, its checksum, and the sentence that a peptide absent from it is not identified |
| `epigenetics-pipeline` | GUI | the decisions that change a workflow's answer shown as decisions, and the files named as a workflow rather than a run |
| `product-attributes` | GUI | every attribute with what its measurement does not establish, compared against nothing because no limit is set here |
| `complement-biomarkers` | GUI | the complement panel with each marker's sample handling beside it, and the baseline the comparison needs |
| `modified-bases` | GUI | an alignment read in the window, with each read drawn as a pattern and the uncertain base shown as no call rather than unmodified |
| `rna-ensemble` | GUI | the ensemble window and the opening-energy window driven by their own ribbon buttons, showing the centroid under its sequence and what a stem costs to open |
| `untouched-dropdown` | GUI | a window run with nothing typed into it, showing that each list sends the value it displays and that a field with no safe answer says "not stated" |
| `browser-tracks` | GUI | the tracks over one locus with the biosample on every row, and the sentence that they were not measured in the same cells at the same time |
| `methylation-heatmap` | GUI | the patterns counted read by read, with an uncovered position left as background rather than drawn as a zero |
| `contact-matrix` | GUI | the matrix with its boundary and its arc, the genes within reach listed, and the sentence that a matrix is a population average |
| `variants-on-structure` | GUI | both variants listed, including the residue the model cannot show, with no stability prediction anywhere |
| `protein-ruler` | GUI | the four tracks on one ruler and the title saying whether a peptide covered the edited region at all |
| `spectrum-ions` | GUI | the matched ions beside the unmatched ones, and the sentence that an annotation is not an identification |
| `causal-chain` | GUI | all six levels on screen with the unmeasured ones drawn as dashes, and the sentence that no level is inferred from the one above |
| `disagreement-report` | GUI | the disagreement written out with what it points at and what would settle it, and no verdict on which measurement is wrong |
| `vulkan-track-render` | render | the guide track draws and the camera pans |
| `genome-track-render` | render | annotations, candidates and patient variants draw in one view |
| `plasmid-map-render` | render | a plasmid draws linearised, and the report says it is linearised |
| `molecular-viewer` | render | a structure draws with its legend |

From v1.0.0 the rule is stricter than "every GUI feature has a scenario": every
ribbon tab has a scenario that opens one of its panels, so a tab cannot be added
without a picture of what it does.

## 8. How a GUI scenario is driven

A GUI scenario opens a **real GTK4 window** (`spec/visual/gui_harness.rb`),
performs the unit operations on it, and photographs the X display after each
one, so the artefact is the application as the user sees it and not a drawing of
what it should look like. Two findings are added automatically to every capture:

* **ERROR** `frame is blank` when the screenshot has no visible content
  (standard deviation below 1.0), so a scenario cannot pass by photographing an
  empty screen;
* **ERROR** `screenshot failed: …` when the capture itself did not work.

Text that a step promises is checked against the window's own record of what it
displayed (`MainWindow#texts`), and recorded as INFO when present and ERROR when
not; the screenshot beside it is what a reviewer uses to confirm the text is also
legible and in the right place.

**A scenario that drives a control must drive the control, not the method
behind it** (from v1.1.0). Calling `window.show_sources(...)` proves that the
panel draws; it proves nothing about the button that is supposed to open it.
Every one of the ribbon's 81 buttons was drawn, named and photographed up to
v1.0.3 while connected to nothing, and no scenario could see it. A scenario
that claims a control works presses it — `MainWindow#click_command` emits the
widget's own `clicked` signal — and checks what came back; a control that
answers nothing is an ERROR.

A GUI scenario is reported **skipped**, never passed, when the `gtk4` bindings
are missing or no display is available.

## 9. Running

```sh
rake visual                                   # all scenarios
rake visual SCENARIO=ribbon-tabs
xvfb-run -a --server-args="-screen 0 1280x800x24" rake visual   # headless machine
RBBIOLAB_VK_SOFTWARE=1 rake visual            # force the CPU rasteriser
```

`rake visual` wraps itself in `xvfb-run` when there is no display and `xvfb-run`
is installed. Artefacts are written under `artifacts/visual/` and are not
committed. CI uploads them and fails the job on any ERROR finding.
