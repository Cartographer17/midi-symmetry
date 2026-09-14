# Explore midi-symmetry scores vs MSD popularity

Interactive companion to the Python analysis in `analysis/popularity/`.
The app **does not download LMD**. It loads the committed CSV/JSON tables.

## Packages

| Package | Role |
| --- | --- |
| **shiny**, **bslib** | App + Bootstrap 5 UI |
| **dplyr**, **tidyr**, **tibble**, **readr** | Tables |
| **ggplot2**, **plotly**, **scales** | Scatter + heatmap |
| **DT** | Filterable correlation table |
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
```

Or, from RStudio, open `shiny/app.R` and click **Run App**.

The app binds to a local port (default 3838). Open the URL printed in the console.

## Data the app loads

In order of preference:

1. `analysis/popularity/` (fresh Python output, if you re-ran `midi-symmetry analyze-popularity`)
2. `shiny/data/` (bundled copy of those tables, so the app runs with only this folder)

Required files: `correlations.csv`, `joined.csv`. Optional: `correlations_midi.csv`, `summary.json`, `sample_context.json`, `studies/`.

No MIDI archives, `track_metadata.db`, Taste Profile zip, or HDF5 files are needed at runtime.

## Tabs

1. **The data** — LMD, MSD, LMD-matched join, this sample’s N, popularity fields, bias caveats
2. **Algorithms** — necklace residuals, rhythm/pitch/form, local breaking
3. **The 15 scores** — definitions, ranges, symmetry vs breaking convention
4. **Analysis** — Pearson/Spearman, FDR, OLS, partial r; interactive scatter, heatmap, table
5. **Windows** — time-local table and contextual \(B_t = C_t D\)
6. **Studies A–I** — saved descriptive/correlation/genre/PCA/cluster/event/bootstrap tables and figures
