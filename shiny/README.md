# MIDI Symmetry Explorer

Explore musical patterns within and across songs. Start in **Song List → Prepared collection → Load example collection** and select **symmetric.mid**. The collection contains four ready analyses and one intentional failure. Its ZIP also works through the import picker.

- **Occupation** shows rotation and reflection within each window. **Continuation** shows repetition, transposition, and inversion between adjacent windows.
- **Transform Results** shows expectation, deviation, and breaking for one transformation. **Analyzer Kit** compares songs, groups, or saved transcriptions. Use **View** to switch between a chart and a table.
- **Combined Data** shows structural scores, transformation summaries, and available recording metadata. Use the **User Guide** for workflows and **Methods & Validation** for interpretation.

## Choose a source

- **Examples with histories** contains curated state histories. **Reference corpus** contains a stratified sample of Lakh MIDI files matched to Million Song Dataset tracks. Its 2,481 scored track assignments use 2,307 distinct MIDI hashes. The sample contains 29,748 older window observations and links structural scores to recording metadata where available.
- In **Reference corpus**, select a recording and open **Combined Data → Legacy window trajectory** to see older measurements where available. **Prepared collection** provides newer state and transition histories and works on the hosted app.
- **Uploaded MIDI** analyzes one file when Shiny runs with the local Python engine. Prepare audio analyses locally and import the resulting collection ZIP. The hosted app accepts prepared ZIPs and serves built-in data.

## Run locally

From the repository root:

```bash
Rscript shiny/install.R
Rscript -e 'shiny::runApp("shiny", launch.browser = TRUE)'
```

Install the engine with `python -m pip install -e .` to use raw MIDI upload locally. A local upload is available for the current session. The app prints its local address at startup. The system `zip` command is required for downloadable analysis archives.

Use the full `shiny/` directory for a standalone run or deployment. It includes the example ZIP and the data needed to start the app. Setup for local batches and shinyapps.io is described in [Collection workflow](../docs/COLLECTION_WORKFLOW.md).

## Check the build

```bash
Rscript shiny/smoke.R
Rscript shiny/tests/run_tests.R
bash scripts/check_isolated_shiny.sh
```

Detailed data provenance, experiments, and validation remain in the [research documentation](../docs/MIDTERM_IMPLEMENTATION_WALKTHROUGH.md) and the [feature extract notes](../analysis/features/README.md).
