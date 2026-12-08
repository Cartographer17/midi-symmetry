# Collection workflow

This note describes how a set of pieces moves from files on disk into the Shiny app, what the timing labels mean, and how to publish the app. It does not change score definitions, thresholds, or the reference-corpus values.

## What a collection is

A collection is a set of individually analyzed pieces. Each piece has its own directory with one `song.csv` row, `states.csv`, `transitions.csv`, and `manifest.json`. The collection root holds `collection_manifest.json` and an `items/` directory. It does not hold a combined `song.csv`. The bundle loader expects one song row per directory.

Two identifiers are kept apart:

- `source_id` is the recording. Several transcriptions of one recording share it.
- `item_id` is one analysis version. It is stable for the same source, method, and input bytes, and it is different when the method differs.

A failed item is recorded with an error and does not remove items that succeeded. A ZIP that cannot be read, or that contains no ready item, does not replace a collection already on screen. The message is shown next to the import control. A successful import replaces the collection and closes the piece that was open. An Open action that cannot load a piece shows its message next to that button.

## Prepare it locally

Jobs are a CSV with at least `path` and `source_id`. Optional columns include `kind` (`midi`, `audio`, or `saved_midi`), `transcription_method`, `transcription_version`, `model_id`, `decoding_json`, `result_origin`, `group`, `attribution`, `timing_source`, and `velocity_policy`.

`result_origin` is one of `newly_processed`, `imported`, `cached`, or `reference`. Group labels are optional. An imported piece with no group is shown as Ungrouped, so it stays in the comparison instead of disappearing behind a previous Rock or Pop selection. A collection with only one group, including a collection that is entirely Ungrouped, can still be inspected and downloaded. That view is a summary of the group, not a comparison of a group with itself.

```bash
midi-symmetry collection-batch \
  --jobs jobs.csv \
  --out-dir /tmp/my-collection \
  --zip /tmp/my-collection.zip
```

MIDI, including saved Onsets and Frames or MT3 files, goes straight to the existing per-piece exporter. Audio goes through one Basic Pitch session for the whole batch when `--basic-pitch-model` points at an ONNX checkpoint and `basic-pitch` is installed in that Python environment. The session is created once and reused. The Shiny deployment does not include the checkpoint, the Basic Pitch package, or benchmarking dependencies.

Basic Pitch is Spotify software under the Apache License 2.0. The adapter is `src/midi_symmetry/transcription/basic_pitch.py`. Decode settings are the basic-pitch 0.4.0 library defaults. They are not symmetry thresholds.

The app imports the ZIP. It checks that each ready item's `song.csv`, `states.csv`, `transitions.csv`, and `manifest.json` refer to the same item. Ready items can be compared and opened. Failed items stay visible.

Choose **Uploaded MIDI** to process original MIDI files directly. The app analyzes files for the current session with the existing `state-export` command. It keeps successful songs available when another file fails. You can open their per-window results or use the Uploaded MIDI dataset in Analyzer Kit. The hosted build needs a staged runtime to expose this picker.

## Transcribe audio recordings in Shiny

**Song List → Audio recordings** runs the official Magenta MT3 multi-instrument checkpoint and Magenta Onsets and Frames MAESTRO piano checkpoint used in the MIR presentation. Choose one or both models for up to five recordings. It accepts WAV, MP3, FLAC, M4A, OGG, and AIFF, with a five-minute limit per recording, 50 MiB per file, and 100 MiB per batch. Each model receives the complete recording converted to mono WAV at 16 kHz. The app rejects recordings above the duration limit.

The batch creates a separate analysis for each recording and method. Two methods on the same recording share one source ID, so **Analyzer Kit → Transcription comparisons** can pair them. Each ready result has generated MIDI, structural scores, state and transition histories, and model provenance. The bar and beat grid is assumed because these models estimate note events in time. The export is a prepared collection ZIP containing the derived files. You can import it on the hosted app.

For Linux, install R, Python 3.12, `uv`, Git, and `ffmpeg`. From the repository root, set up the app and model runtimes once. Allow several GiB of disk and memory for the isolated model runtimes.

```bash
uv venv --python 3.12 .venv
source .venv/bin/activate
uv pip install -e .
Rscript shiny/install.R
audio_runtime_dir="$PWD/../midi-symmetry-audio-runtime"
python scripts/transcription/mt3_setup.py "$audio_runtime_dir/mt3"
python scripts/transcription/onsets_and_frames_setup.py --runtime "$audio_runtime_dir/onsets-and-frames"
scripts/transcription/run-shiny "$audio_runtime_dir/mt3" "$audio_runtime_dir/onsets-and-frames"
```

Open `http://127.0.0.1:3838/` on the computer running Shiny. The launcher prints the configured models. Run the last command again to restart the app. Keep the model checkpoints and Python environments outside the Shiny application directory. The public backup’s small shinyapps.io instance can open the exported ZIP. The original model runtimes require a separate machine with enough memory. [MIR model and checkpoint details](https://github.com/Cartographer17/mir-transcription-demo/blob/d78e65d7c8a753e57f9917cb7a1e09f152cd0d58/docs/NEURAL_MODELS.md)

## Host the app with live audio

The Docker setup installs both verified model checkpoints and their Python runtimes in a persistent server volume. Visitors upload recordings through Shiny. The worker reads the installed checkpoints and loads each chosen model once per batch. The same volume serves subsequent visitors and app updates. Provision the models once for a new volume and keep it mounted when you update or restart the app.

Build and test on Linux x86-64 with Docker. Start with at least 4 GiB RAM, two CPUs, and 12 GB of free disk space for the image, models, and temporary files. Each instance runs one audio batch at a time to stay within its memory budget.

```bash
docker build --platform linux/amd64 -t midi-symmetry-audio .
docker volume create midi-symmetry-models
docker run --rm --mount source=midi-symmetry-models,target=/opt/models \
  midi-symmetry-audio setup-audio-models
docker run --rm --memory=4g --memory-swap=4g --cpus=2 -p 127.0.0.1:3838:8080 \
  --mount source=midi-symmetry-models,target=/opt/models,readonly midi-symmetry-audio
```

Open `http://127.0.0.1:3838/` and choose **Song List → Audio recordings**. For public hosting, put the same container behind an HTTPS proxy that supports Shiny WebSockets, an incoming request size of at least 50 MiB per file, and connections that can stay open for a 45-minute batch. The image listens on `PORT`, which defaults to 8080. If the host supplies its own volume, allow UID 10001 to write to it during provisioning and run the cached Python interpreters from it. Run model setup with the app stopped if you need to refresh the persistent volume.

## Questions in Analyzer Kit

Analyzer Kit displays one comparison question at a time. The dataset selector and the text filter are shared. Group A and group B apply to the spread question. The other questions use the active dataset after the text filter. Plots, counts, the table, and the download for a question are the same set of rows. A missing value stays missing.

1. **How are the scores spread across groups?** Boxes and a cumulative curve, with counts, medians, and the interquartile range. One group is a summary, not a comparison of a group with itself.
2. **Which pieces sit at opposite ends of length and density?** You set the length cutoff, the density cutoff, and how many extremes to keep. Pieces without a length or a density are counted and left off both lists.
3. **What local histories are actually stored?** Coverage, active proportion, the longest unchanged dominant label, and occupy membership changes come from that piece's own state and transition files. Active proportion is the share of windows with a recorded count that contain any supported active group. The longest unchanged dominant label is counted in windows. Occupy membership changes use the factorized occupy field. They are not the legacy transition label and not the generic whole-song `B_t` baseline. The per-group `B_g,t = C·D` series is a separate construction from that baseline. Missing newer state and transition histories are labeled separately from available older windows. Unsupported counts stay unknown. These history counts are not beat or bar scores. Window numbers are not compared across pieces. Eight windows divide each piece's own note span.
4. **Where do transcriptions of one recording disagree?** Pairs need a shared source id and two method labels. A recording with only one method is listed as unavailable. The difference is a song-level score, not a window-number comparison. Disagreement is not ground truth.
5. **How do two measurements move together?** Pearson r and Spearman rho are supporting summaries of the pieces that have both values. They are not a headline result. The association uses the finite pairs in the active dataset after filtering.
6. **What do the listening proxies show?** Choose MSD song popularity or the Echo Nest Taste Profile play or listener count. The histogram uses available values for that measure. Historical counts and popularity describe different samples. Imported pieces are not joined to those fields.
7. **Linear regression.** Choose an outcome and one to four predictors. View observed versus fitted values or the coefficient table. The fit is descriptive and uses the complete cases. The cohort export includes row inclusion and fitted values for inspection.
8. **Correlation matrix.** Choose two to six measurements and Pearson or Spearman correlation. Every cell uses the same complete cases. The table and cohort downloads identify the measurement sources and usable sample.

The scored reference extract is 2,481 track rows and 2,307 distinct MIDI hashes.

## What the app compares

Use Analyzer Kit to choose a question and compare the reference corpus or imported analyses. **View** switches between the available charts, table, and selected-piece results. The text filter applies to the active dataset. The measurement download uses the rows for the current question.

Select one ready item and click **Open selected piece** to inspect its own results. The group selections stay in place. Select several compatible items to download their side-by-side rows or analysis files. A transcription pair with more than one eligible item for a method is marked ambiguous and retains the compared item IDs.

Reference groups use Tagtraum CD2 genre annotations. Rock and Pop are the defaults. Some track assignments share a MIDI hash. Counts describe usable observations for the selected measurement. A relationship with MSD popularity or a Taste Profile count uses rows with both measurements available. Use **Combined Data → Legacy window trajectory** to inspect older trajectories separately from state and transition histories.

## Rebuild the newer reference histories

Use the official LMD-matched MIDI archive and the existing scored reference table. The backfill verifies each MIDI against its recorded hash and runs the current state and transition analyzer once per distinct file. The same history then serves every track assignment linked to that MIDI. The older trajectory and whole-song scores remain in their existing tables. [Lakh MIDI Dataset](https://colinraffel.com/projects/lmd/)

```bash
python scripts/backfill_reference_histories.py \
  --archive /path/to/lmd_matched.tar.gz \
  --songs shiny/data/songs.csv \
  --work-dir /path/to/checkpoints \
  --out-dir /path/to/new-reference-histories
```

Copy `reference-history-index.csv`, `reference-states.csv.gz`, `reference-transitions.csv.gz`, and `reference-history-provenance.json` into `shiny/data/`. The index records each verified result and any unavailable file or failed analysis. Keep the original MIDI archive and raw MIDI checkpoints outside the app directory.

## Measurements

Each offered measurement has a definition, a range, and a kind.

Pitch-class distribution scores describe a histogram of pitch classes. Shuffling a melody can leave them high. Sequential melodic transposition and inversion describe an ordered melody. They are different measurements and are not renamed into each other.

Equal-time form scores slice each piece's own note span. They do not use the bar grid.

## Timing

The analyzer reads note times as quarter-note beats from MIDI ticks (`ticks / ticks_per_beat`). A tempo event changes how those beats map to seconds. Changing only the tempo event does not move the ticks, so it does not repair beat positions. A conversion onto a new beat grid has to keep each note's time in seconds and write new tick positions from the new tempo.

Timing source is one of:

| Label | Meaning |
| --- | --- |
| `supplied` | The MIDI file contained both a tempo event and a time-signature event. |
| `verified` | The caller explicitly marked the grid as checked. The analyzer still reads ticks. This label is never inferred. |
| `assumed-default` | The file is a transcription, or an original MIDI file was missing tempo or meter. A common library default is 120 BPM and 4/4. That default is not a recovered tempo or meter. |

Where the grid is assumed, beat-class scores and the aggregates that include them are not interpreted as verified beat or bar contrasts. The piece table can still show the stored numbers, with that restriction written on the row. Pitch-class distributions, sequential melodic scores, and equal-time form scores stay available. The reference extract is labeled `supplied` because those scores were computed from each file's stored MIDI timing. This view does not re-estimate that tempo.

A file with more than one tempo event is not eligible for a cross-version alignment claim. The shared-seconds calculation uses one tempo, so it does not describe a tempo change, and it does not show that two versions are the same excerpt of a recording. Same source id means the versions were labeled as one recording. It is not evidence that the excerpts match.

## Versions of one recording

Window numbers are not a shared clock. The state analyzer divides each item's own span from its first note to its last note into eight equal parts. The same window number on two transcriptions is the same audio interval only when both files have a single tempo and the boundaries agree in seconds under those tempos. Seconds are `beats × (60 / tempo_bpm)` using that one tempo. If the tempo is an assumed default, the match is under that assumption. A tempo change, or two different excerpts of one recording, is not covered by that calculation.

Method disagreement on a matched window is disagreement. It is not automatically an error, and it is not ground truth. Versions of one recording stay distinct from independent pieces.

Eight windows is the current analyzer setting. This workflow does not claim that eight is optimal.

Velocity weighting follows the analyzer's existing duration-by-velocity weight. The collection records whether that velocity came from the MIDI file, from a transcription amplitude written into MIDI velocity, or from a saved MIDI file as stored. The formula is unchanged.

## Publish to shinyapps.io

Publish from the repository root after registering the account on the machine that holds the shinyapps.io credentials. The reference views and prepared ZIP importer can run from `shiny/` alone. To include raw MIDI processing, stage a relocatable Linux x86-64 CPython 3.12 runtime and the engine in a fresh copy of the app directory. Run the staging script from a build environment with `mido` and `packaging` installed.

```bash
python scripts/stage_shiny_midi_engine.py \
  --app-dir /path/to/staged/shiny \
  --runtime-python /path/to/relocatable/python3.12
Rscript scripts/deploy_shinyapps.R ACCOUNT APP_NAME /path/to/staged/shiny
```

Staging runs an actual MIDI export before moving the engine into the app directory. The hosted process uses that bundled interpreter. It does not download packages when someone uploads a file. A normal local run also supports a Python environment with `midi-symmetry` installed.

`ACCOUNT` and `APP_NAME` are the shinyapps.io account and the application name you choose. After that command succeeds, the public address has this form:

`https://ACCOUNT.shinyapps.io/APP_NAME/`

That address is a placeholder until the publish succeeds. Do not treat it as a live site before then.

Required R packages for the running app are listed in `shiny/r-package-manifest.json` and installed locally by `Rscript shiny/install.R`. The machine that publishes also needs the `rsconnect` package. Tests need `testthat`, which is not required inside the published app.

The `shiny/` directory is the app. It includes the song table and `data/validation/feature_correlations.csv`, so a copy of that directory can boot without the rest of the repository. Check that with:

```bash
bash scripts/check_isolated_shiny.sh
```

The deployment includes the reference data, example ZIP, and any staged MIDI runtime. Install audio models on a machine sized for inference.

## Presenter path

1. In **Song List**, choose **Prepared collection → Load example collection** or import a prepared ZIP.
2. Select **symmetric.mid** and open **Occupation**, **Continuation**, and **Transform Results**. Use **View → Table** for exact scores.
3. In **Analyzer Kit**, choose a question and view. Compare the usable observation counts and measurements.
4. Open **Combined Data** for structural scores, transformation summaries, and metadata. Download the displayed data as CSV.
5. To inspect older trajectories, choose **Reference corpus** in **Song List**, select **Bread · Make It With You**, and open **Combined Data → Legacy window trajectory**.
