# Explore midi-symmetry (Shiny)

The backup opens on **Song List**. Choose **Prepared collection → Load example collection** for four ready analyses and an intentional failure. The downloadable ZIP also works through the import picker. Select **symmetric.mid** and use the top navigation to visit **Occupation**, **Continuation**, and **Transform Results**. In **Analyzer Kit**, choose a question and a view. In **Combined Data**, select which fields to export. The **User Guide** explains scoring and interpretation.

For a standalone run or deployment, use this entire `shiny/` directory. The bundled example lives under `www/examples/`. If shinyapps.io credentials are configured, publish under a separate application name with `Rscript scripts/deploy_shinyapps.R ACCOUNT midi-symmetry-usability-backup`.

Local researcher app for the symmetry-state measurements and the legacy 15-score corpus tables.

The app has three data modes:

1. **Built-in reference.** Committed example timelines, validation tables, and the scored corpus. The deployment copy is `data/songs.csv` and `data/validation/feature_correlations.csv` inside this directory. When the repository is checked out, the app prefers the research extract under `analysis/` and that extract matches the deployment copy.
2. **One MIDI file,** analyzed for the current session with the local Python engine. Session tables are not written back into the committed corpus. This path needs Python on the machine that runs the app. A standard shinyapps.io process does not provide it.
3. **Prepared collection.** A ZIP of per-item analysis directories plus `collection_manifest.json`. The app checks that each ready item's song, state, transition, and manifest files refer to the same item. Live audio transcription is off.

In **Reference corpus**, select a piece and open **Combined Data → Legacy window trajectory**. That view uses the stored rhythm, pitch, and contextual-breaking windows from the corpus extract. Imported bundles supply the newer state and transition histories. The app labels each history type separately.

The app **does not download LMD**. It can be published to shinyapps.io. No live URL is recorded in this repository. After a successful publish the address has the form `https://ACCOUNT.shinyapps.io/APP_NAME/`. Until then that address is a placeholder.

## Packages

| Package | Role |
| --- | --- |
| **shiny**, **bslib** | App + Bootstrap 5 UI |
| **dplyr**, **tidyr**, **tibble**, **readr** | Tables |
| **ggplot2**, **plotly**, **scales** | `S_t` / `B_g,t` timelines + legacy scatter |
| **DT** | Filterable tables |
| **jsonlite** | `summary.json` / sample context / upload `manifest.json` |

## Run (from the repository root)

R is sufficient for the bundled demo and prepared collections. For raw MIDI upload, also install the Python package with `python -m pip install -e .` in the environment that launches Shiny.

Run the app from R.

```r
# once per machine
source("shiny/install.R")

# then
shiny::runApp("shiny")
```

Same thing from a shell:

```bash
Rscript shiny/install.R
Rscript -e 'shiny::runApp("shiny", launch.browser = TRUE)'
Rscript shiny/smoke.R
```

Or, from RStudio, open `shiny/app.R` and click **Run App**.

The app prints its local address when it starts. Install the system `zip` command for downloadable analysis archives.

## Data the app loads

### A. Built-in and committed sources

Validation and example timelines, in order of preference:

1. `analysis/validation/` (fresh `midi-symmetry validate` output, if present)
2. `shiny/data/validation/` (bundled copy so the app runs with only this folder)

Used by the symmetry-state tabs: `symmetry_states.csv`, `symmetry_transitions.csv`,
`state_transition_synthetics.csv`, `periodicity_analysis.csv`,
`conditional_multimidi_reliability.csv`, `state_vs_generic_change.csv`,
`transformation_breaking.csv`, `pitch_sequence_validation.csv`,
`verdicts.csv`, `FINDINGS_EXCERPT.md`, plus `example_timelines/`.
`verdicts.csv` and `FINDINGS_EXCERPT.md` live in the Shiny bundle
(`shiny/data/validation/`). They are not files in `analysis/validation/`.
Example plots are served from `shiny/www/timelines/` and
`shiny/www/validation_plots/`.

Legacy 15-score corpus tables, in order of preference:

1. `analysis/popularity/` (if you re-ran `midi-symmetry analyze-popularity`)
2. `shiny/data/` (bundled copy)

Used by the corpus tabs: `correlations.csv`, `joined.csv`. Optional:
`correlations_midi.csv`, `summary.json`, `sample_context.json`, `studies/`.
The across-song views also read the song table. In a full checkout that is `analysis/features/songs.csv`. In a deployment copy of this directory it is `data/songs.csv`. The values are the same table.

No MIDI archives, `track_metadata.db`, Taste Profile zip, or HDF5 files are
needed to open the built-in views.

### B. Session-generated upload tables

An uploaded MIDI is copied into a session temporary directory. The app runs
`midi-symmetry state-export` and reads the resulting `song.csv`, `states.csv`,
`transitions.csv`, and `manifest.json` for that session only. Those files are
removed when the session ends. They are not a second committed corpus.

## Tabs

**Symmetry state**

1. **Overview** — occupy vs continuation, the three explorers, classification at a glance
2. **Symmetry state** — Module 1, Local Symmetry Explorer (“What mathematical structure is present here?”). One timeline and one `window_index`.
3. **Transitions** — Module 2, Symmetry Dynamics Explorer (“How does structure evolve through the song?”). Factorized occupy/continuation transitions, plus legacy `transition_type` labeled as compatibility.
4. **Across songs** — Module 3, Across-Song Relationship Explorer (“What patterns and relationships appear across many songs?”). Structural scatter, separate from score × popularity.
5. **Validation** — CORE / USEFUL WITH CONDITIONS / EXPLORATORY / DROP-COMPAT from the findings excerpt
6. **Algorithms** — necklace occupy, sequential T/I, renamed distributional PC metrics, `B_g,t = C·D`
7. **Scores** — sequential 16–17 plus the 15 song-level scores with verdicts (`R_s`/`P_s` demoted)

**Earlier corpus studies** (menu, with banners)

8. **Data / popularity** — LMD × MSD join, sample N, popularity fields
9. **Popularity analysis** — Pearson/Spearman, FDR, OLS; score × popularity only, separate from the Across songs scatter
10. **Windows (generic B_t)** — production mean-of-priors baseline, not a section detector
11. **Studies A–I** — saved descriptive/correlation/genre/PCA tables

How to prepare a collection, what the timing labels mean, and how to publish are in
[`../docs/COLLECTION_WORKFLOW.md`](../docs/COLLECTION_WORKFLOW.md).
This guide is the researcher-facing description of the app.

Module tests: `Rscript shiny/tests/run_tests.R` (plus `Rscript shiny/smoke.R`).

## Analyze a researcher MIDI file

**Data source** chooses **Built-in examples** or **Uploaded MIDI**. Built-in
examples are the committed timelines and `analysis/features/songs.csv`. The
upload path does not rewrite them.

**Uploaded MIDI** accepts one `.mid` or `.midi` file at a time. The app copies
it into a session temporary directory and runs:

```text
midi-symmetry state-export INPUT.mid --out-dir DIR
```

via `system2()` with separated arguments. The Python process is the
`midi-symmetry` console script from `pip install -e .` in the same environment
that runs Shiny. If that script is not on `PATH`, the app uses
`python3 -m midi_symmetry`. Set `MIDI_SYMMETRY_BIN` to point at a specific
executable. The original filename is only a display label.

The command parses the file once and calls the existing `analyze_notes` and
`analyze_state_series` (`n_windows = 8`, one `beats_per_bar` from the parse).
Modules 1 and 2 read the session `states.csv` and `transitions.csv`. Module 3
draws the song row as an overlay. The overlay is not added to corpus N,
Pearson r, or Spearman rho. Downloads are `song.csv`, `states.csv`, and
`transitions.csv`, plus a ZIP that also includes `manifest.json`. The temporary
directory is removed when the session ends. Nothing is written under
`analysis/` or `shiny/data/`.

Assumptions for this path:

- One MIDI at a time.
- Eight equal-time local windows.
- Thresholds stay the documented defaults (`ACTIVE_MIN = 0.70`). They are not fitted to the uploaded file.
- No automatic join to MSD popularity, Taste Profile, or tagtraum metadata.
- The parser exposes one `beats_per_bar` for the performance. Changing time signatures are not modeled as a time-varying meter.
- A prepared collection ZIP is the batch path. It is not one combined `song.csv`.
- Live audio transcription is off. Installing a transcription package does not turn it on.
- The one-file MIDI path was verified locally. Publishing instructions are in [`../docs/COLLECTION_WORKFLOW.md`](../docs/COLLECTION_WORKFLOW.md). No live URL is claimed here.

## What this app is not

- Not an LMD-scale corpus browser
- Not a popularity optimizer
- Not a perceptual-validation study
