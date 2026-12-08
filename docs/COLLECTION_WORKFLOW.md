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

Live audio transcription inside the app is off. Installing a transcription package does not turn it on. A hosted worker would have to complete transcription and the symmetry analysis on a real input before that control could be enabled. That has not been done.

On shinyapps.io the app processes uploaded `.mid` and `.midi` files with the engine copy in `shiny/engine`. Publishing installs `shiny/requirements.txt`. If that engine cannot start, the upload panel says so and the session stays up. Prepared ZIP import stays available. Audio is not processed there.

## What this app can say

The reference corpus supports song-level structural comparisons, Tagtraum genre comparisons for groups that are large enough, and descriptive Pearson and Spearman summaries of MSD song_hotttnesss and Taste Profile play counts against a structural score. Those listening and genre comparisons were added after the midterm. The midterm relationship view was the structural pair and its Pearson and Spearman summaries. Missing values stay missing. Listening counts are not preference and not a cause. Rows that share a MIDI hash are not independent.

A breaking score is a high prior fit followed by a lower current fit. A peak marks a window worth inspecting. Support and transition membership are what show that an active pattern was actually lost. In the prepared asymmetric.mid example, repetition breaking reaches 0.9205 at window 7 even though repetition lacked support there.

Reference songs open a state and transition history when that MIDI hash was processed: 19,848 state rows and 19,848 transition rows, eight windows on each of the 2,481 track assignments, from 2,307 distinct MIDI hashes. windows.csv remains the older 29,748-row window product. The 104-row example bundle is the small built-in timeline set. A hash that could not be processed is labeled not processed, with the reason. Controlled checks of the state rules are not a claim of human perceptual validity. The Analyzer kit can describe a filtered cohort with group comparisons, correlation intervals, a linear fit and its residual diagnostics, a correlation matrix, and principal components. Those summaries are associations. They are not a cause and not a preference. Missing values stay missing.

Prepared example collections demonstrate occupation, continuation, per-group transform results, and transcription comparisons. They are not the four-source corpus.

Studies A–I, the older score-by-popularity page, and the generic whole-song B_t window page stay in the user-guide menu. They are not required to ask the questions above.

## Working views

The app opens on Song list & import with the reference corpus loaded. That corpus joins LMD-matched MIDI to MSD track and song identifiers, then to optional Taste Profile listening data and Tagtraum genre annotations. Structural scores are derived from the MIDI. The presentation describes an LMD-matched subset of 45,129 files. This app does not process that subset. The bundled sample is 2,481 scored MSD track assignments and 2,307 distinct MIDI hashes. Older stored window trajectories are 29,748 windows on those songs, in quarter-note beats. Genre (Tagtraum CD2) is present for 762 tracks. Taste Profile play_count and n_listeners are present for 951 tracks. song_hotttnesss is present for 1,306 tracks. A recorded year (year > 0) is present for 1,348 tracks. A repeated MIDI hash shares the MIDI-derived features and can carry different recording metadata. A missing source field reads “not matched in” that source.

Prepared example collections, including Grouped demo and Ungrouped demo, are a separate workflow for occupation, continuation, transform results, and transcription comparisons. They are not part of the four-source corpus, and their group labels are not Tagtraum genres. MSD, Tagtraum, and Taste Profile questions say they are not available for those collections.

The reference corpus is already loaded. Saved analyses load a bundled demo collection without an upload. The song list and the Open candidates follow the active dataset and the text filter. They do not follow the Analyzer kit question. Changing the question keeps the selected songs. Clear selection removes them.

- **Song list & import** is the catalogue: dataset, saved analyses, import, text filter, and a table that reports whether each song has a state history, an older window trajectory, or no history. Select songs there. Open occupation opens one song.
- **Occupation analysis** shows that song. A prepared item uses its state and transition files. A reference song uses its older stored window trajectory. That trajectory is quarter-note beats along the song's own windows. It is not the state and transition history. A symmetry value with no note onsets is marked.
- **Continuation analysis** keeps the window selected in Occupation analysis. Continuation is unobserved at the first window. A trajectory-only song says continuation is unavailable.
- **Transform results** shows that song's stored per-group `B_g,t = C·D` series. A missing series is marked not available. It is not the legacy transition label and not the generic whole-song `B_t` baseline.
- **Analyzer kit** asks one question at a time about the active dataset and compares the selected songs with that dataset. Plots, counts, and the question download are the same set of rows. A missing value stays missing.
- **Combined data viewer** shows structural measurements, transform fields, and metadata for the selected songs. A missing field reads "not stored for this piece". Export follows that selection. When the songs have stored files, the ZIP is a collection you can reopen with Prepared collection import.

Overview, algorithms, scores, validation, and the older popularity studies are under User guide.

## Questions in Analyzer kit

Analyzer kit asks one question at a time. The dataset and the text filter live on Song list & import. Group A and group B apply to the spread question. The other questions use the active dataset after the text filter. Plots, counts, and the question download are the same set of rows. A missing value stays missing. The selected songs stay selected when the question changes.

1. **How are the scores spread across groups?** Boxes and a cumulative curve, with counts, medians, and the interquartile range. One group is a summary, not a comparison of a group with itself.
2. **Which pieces sit at opposite ends of length and density?** You set the length cutoff, the density cutoff, and how many extremes to keep. Pieces without a length or a density are counted and left off both lists.
3. **What local histories are actually stored?** Coverage, active proportion, the longest unchanged dominant label, and occupy membership changes come from that piece's own state and transition files. Active proportion is the share of windows with a recorded count that contain any supported active group. The longest unchanged dominant label is counted in windows. Occupy membership changes use the factorized occupy field. They are not the legacy transition label and not the generic whole-song `B_t` baseline. The per-group `B_g,t = C·D` series is a separate construction from that baseline. A piece with no files is marked as having no history. Unsupported counts stay unknown. These history counts are not beat or bar scores. Window numbers are not compared across pieces. Eight windows divide each piece's own note span.
4. **Where do transcriptions of one recording disagree?** Pairs need a shared source id and two method labels. A recording with only one method is listed as unavailable. The difference is a song-level score, not a window-number comparison. Disagreement is not ground truth.
5. **How do two measurements move together?** Pearson r and Spearman rho are supporting summaries of the pieces that have both values. They are not a headline result. The scatter uses the same active filters as the song list.
6. **What do the listening proxies show?** Hotttnesss and play count are historical proxies, not individual preference. Missing proxies stay unknown. Imported pieces are not joined to those fields.

The scored reference extract is 2,481 track rows and 2,307 distinct MIDI hashes.

## What the app compares

Analyzer kit has two layers.

The structural scatter is the full reference table for the relationship question. An uploaded MIDI is drawn as an overlay and is not included in the pair count, Pearson r, or Spearman rho.

The question on screen uses the active dataset after the text filter. Group A and group B apply to the spread question. For that question, the boxes and the cumulative curve use the same rows, and both stay blank when a beat or bar score meets an assumed default grid. The song list does not follow the question. Open occupation uses the song selected in the catalogue. A download does not write an empty file. Export on Combined data viewer writes the selected songs. A transcription pair with more than one item for a method is marked ambiguous and keeps every compared item id.

Selecting songs, or opening one song in Occupation analysis and Continuation analysis, does not change the two groups. Reference-corpus rows are summaries. They do not have per-piece state files. A ready collection item loads through the same bundle reader as a one-file analysis, and the screen labels it newly processed, imported, cached, or reference.

On the reference corpus the useful group contrast is genre. Rock and Pop are the default. Blank genre is not a group. Counts below are usable finite observations for the selected measurement, not a claim about every row in the extract.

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

Publish from the repository root after `rsconnect::setAccountInfo(...)` on the machine that holds the account credentials. This repository does not contain those credentials, and the publish command is not run from here.

```bash
Rscript scripts/deploy_shinyapps.R ACCOUNT APP_NAME
```

`ACCOUNT` and `APP_NAME` are the shinyapps.io account and the application name you choose. After that command succeeds, the public address has this form:

`https://ACCOUNT.shinyapps.io/APP_NAME/`

That address is a placeholder until the publish succeeds. Do not treat it as a live site before then.

Required R packages for the running app are listed in `shiny/r-package-manifest.json` and installed locally by `Rscript shiny/install.R`. The machine that publishes also needs the `rsconnect` package. Tests need `testthat`, which is not required inside the published app.

The `shiny/` directory is the app. It includes the song table and `data/validation/feature_correlations.csv`, so a copy of that directory can boot without the rest of the repository. Check that with:

```bash
bash scripts/check_isolated_shiny.sh
```

The published directory includes the song table, the reference histories, and the engine copy in `shiny/engine`. Do not upload ONNX checkpoints or audio. `scripts/deploy_shinyapps.R` passes a Python interpreter to `rsconnect::deployApp`, and shinyapps.io installs `shiny/requirements.txt` (`mido`). The published app serves the reference corpus, imported collections, and uploaded MIDI. It does not run Basic Pitch.

## Presenter path

1. Open Song list & import. Stay on the reference corpus, or choose Grouped demo under Saved analyses. None (reference corpus) and Built-in examples return to the reference list together.
2. Click a song to select it. Click another to add it. Open this song names the one song Open occupation opens. Continuation follows that song. A reference song opens its stored window trajectory. A Grouped demo song opens its state and transition files. A failed import is counted beside the table and is not a row.
3. Open Transform results for the opened song's per-group `B_g,t`, or the not-available notice when the song has no state files.
4. Open Analyzer kit. The comparison uses every selected song. Change the question. The selection stays. For the corpus, start the spread question with Rock and Pop. A saved analysis that cannot support a measurement pair, or that has no listening metadata, says so on the chart.
5. Open Combined data viewer. Columns are grouped into metadata, structural measurements, transform results, and provenance. Export table (CSV) writes the table. Export collection (ZIP) writes the selected songs.
