# Explore midi-symmetry (Shiny)

Interactive companion to the **symmetry-state** prototype (post–PR #2) and the
legacy Part 1 15-score / popularity sample.

The app **does not download LMD**. It loads committed CSV/JSON tables.

## Packages

| Package | Role |
| --- | --- |
| **shiny**, **bslib** | App + Bootstrap 5 UI |
| **dplyr**, **tidyr**, **tibble**, **readr** | Tables |
| **ggplot2**, **plotly**, **scales** | `S_t` / `B_g,t` timelines + legacy scatter |
| **DT** | Filterable tables |
| **jsonlite** | `summary.json` / sample context |

## Run (from the repository root)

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

The app binds to a local port (default 3838). Open the URL printed in the console.

## Data the app loads

Validation (primary science), in order of preference:

1. `analysis/validation/` (fresh `midi-symmetry validate` output, if present)
2. `shiny/data/validation/` (bundled copy so the app runs with only this folder)

Required for the new tabs: `symmetry_states.csv`, `symmetry_transitions.csv`,
`state_transition_synthetics.csv`, `periodicity_analysis.csv`,
`conditional_multimidi_reliability.csv`, `state_vs_generic_change.csv`,
`transformation_breaking.csv`, `pitch_sequence_validation.csv`,
`verdicts.csv`, `FINDINGS_EXCERPT.md`, plus `example_timelines/`.
Example plots are served from `shiny/www/timelines/` and
`shiny/www/validation_plots/`.

Legacy Part 1 tables, in order of preference:

1. `analysis/popularity/` (if you re-ran `midi-symmetry analyze-popularity`)
2. `shiny/data/` (bundled copy)

Required for legacy tabs: `correlations.csv`, `joined.csv`. Optional:
`correlations_midi.csv`, `summary.json`, `sample_context.json`, `studies/`.

No MIDI archives, `track_metadata.db`, Taste Profile zip, or HDF5 files are
needed at runtime.

## Tabs

The primary tabs map to the three midterm modules. Names of the older tabs are unchanged. See `docs/MIDTERM_SHINY_READINESS.md` for the demo path.

**Primary (symmetry-state story)**

1. **Overview** — occupy vs continuation, the Module 1–3 map, classification at a glance
2. **Symmetry state** — Module 1, Local Symmetry Explorer (“What mathematical structure is present here?”). One timeline and one `window_index`.
3. **Transitions** — Module 2, Symmetry Dynamics Explorer (“How does structure evolve through the song?”). Step 11 occupy/continuation factors, plus legacy `transition_type` labeled compatibility.
4. **Across songs** — Module 3, Across-Song Relationship Explorer (“What patterns and relationships appear across many songs?”). Structural scatter, separate from score × popularity.
5. **Validation** — CORE / USEFUL WITH CONDITIONS / EXPLORATORY / DROP-COMPAT from `VALIDATION_FINDINGS.md`
6. **Algorithms** — necklace occupy, sequential T/I, renamed distributional PC metrics, `B_g,t = C·D`
7. **Scores** — sequential 16–17 plus the Part 1 15 with verdicts (`R_s`/`P_s` demoted)

**Legacy Part 1 / exploratory corpus studies** (menu, with banners)

8. **Data / popularity** — LMD × MSD join, sample N, popularity fields
9. **Popularity analysis** — Pearson/Spearman, FDR, OLS; score × popularity only, separate from the Across songs scatter
10. **Windows (generic B_t)** — production mean-of-priors baseline, not a section detector
11. **Studies A–I** — saved descriptive/correlation/genre/PCA tables

Module tests: `Rscript shiny/tests/run_tests.R` (plus `Rscript shiny/smoke.R`).

## What this app is not

- Not an LMD-scale corpus browser
- Not a popularity optimizer
- Not Part 2 (NN / embeddings are DROP)
