# MIDI Symmetry Explorer

Explore musical patterns within and across songs. Start in **Song List → Prepared collection → Load example collection** and select **symmetric.mid**. The collection contains four ready analyses and one intentional failure. Its ZIP also works through the import picker.

- **Occupation** shows rotation and reflection within each window. **Continuation** shows repetition, transposition, and inversion between adjacent windows.
- **Transform Results** shows expectation, deviation, and breaking for one transformation. **Analyzer Kit** compares songs, groups, or saved transcriptions and offers descriptive regression and correlation matrices. Use **View** to switch between a chart and a table.
- **Combined Data** shows structural scores, transformation summaries, and available recording metadata. Use the **User Guide** for workflows and **Methods & Validation** for interpretation.

## Choose a source

- **Examples with histories** contains curated state histories. **Reference corpus** uses the existing links in LMD-matched, which contains 45,129 distinct MIDIs linked to Million Song Dataset recordings. Explorer’s scored sample contains 2,481 MSD track assignments, 2,307 distinct MIDI hashes, and 29,748 older window observations. The sample has Tagtraum CD2 genres for 762 tracks, MSD song popularity for 1,306, and Echo Nest Taste Profile play and listener counts for 951. [Lakh MIDI Dataset](https://colinraffel.com/projects/lmd/)
- In the reference Song List, use **Show** to switch between genre, LMD structure, MSD metadata, and Taste Profile listening. **Analyzer Kit** can compare Tagtraum genres or pair a structural measurement with an MSD or Taste Profile measurement. **Combined Data** shows the source and availability of each reference field.
- In **Reference corpus**, select a recording to inspect any newer state and transition history in Occupation, Continuation, and Transform Results. Open **Combined Data → Legacy window trajectory** for older measurements. **Prepared collection** opens separate prepared histories on the hosted app.
- **Uploaded MIDI** runs the existing Python engine for .mid and .midi files. Successful analyses are available for the current session in Song List and Analyzer Kit.
- **Audio recordings** runs configured MT3 and Onsets and Frames models on a batch of full audio files and creates the MIDI analyses. Use **Transcription comparisons** in Analyzer Kit to compare the models. The prepared collection ZIP can be opened on the hosted app. [Configure audio transcription](../docs/COLLECTION_WORKFLOW.md#transcribe-audio-recordings-in-shiny)

## Run locally

From the repository root:

```bash
Rscript shiny/install.R
Rscript -e 'shiny::runApp("shiny", launch.browser = TRUE)'
```

Install the engine with `python -m pip install -e .` to use raw MIDI upload locally. The app prints its local address at startup. The system `zip` command is required for downloadable analysis archives.

Use the full `shiny/` directory for a standalone run. It includes the example ZIP and the data needed to start the app. To deploy with MIDI processing, stage the Python runtime with the app. [Collection workflow](../docs/COLLECTION_WORKFLOW.md#publish-to-shinyappsio)

## Check the build

```bash
Rscript shiny/smoke.R
Rscript shiny/tests/run_tests.R
bash scripts/check_isolated_shiny.sh
```

Detailed data provenance, experiments, and validation remain in the [research documentation](../docs/MIDTERM_IMPLEMENTATION_WALKTHROUGH.md) and the [feature extract notes](../analysis/features/README.md).
