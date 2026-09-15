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

**Primary (symmetry-state story)**

1. **Overview** — occupy vs continuation, soft multi-label, typed transitions, `B_g,t ≠` section detector, classification at a glance
2. **Symmetry state** — local `S_t` explorer on committed example timelines
3. **Transitions** — typed preserve / weaken / break / transform / new established; per-group `B_g,t`; periodicity_lag exploratory vs previous-window baseline; material recovery
4. **Validation** — CORE / USEFUL WITH CONDITIONS / EXPLORATORY / DROP-COMPAT from `VALIDATION_FINDINGS.md`
5. **Algorithms** — necklace occupy, sequential T/I, renamed distributional PC metrics, `B_g,t = C·D`
6. **Scores** — sequential 16–17 plus the Part 1 15 with verdicts (`R_s`/`P_s` demoted)

**Legacy Part 1 / exploratory corpus studies** (menu, with banners)

7. **Data / popularity** — LMD × MSD join, sample N, popularity fields
8. **Popularity analysis** — Pearson/Spearman, FDR, OLS; not a CORE finding
9. **Windows (generic B_t)** — production mean-of-priors baseline, not a section detector
10. **Studies A–I** — saved descriptive/correlation/genre/PCA tables

## What this app is not

- Not an LMD-scale corpus browser
- Not a popularity optimizer
- Not Part 2 (NN / embeddings are DROP)
