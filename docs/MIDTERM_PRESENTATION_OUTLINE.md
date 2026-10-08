# Midterm presentation outline

About 16 slides. This is a speaking outline, not a slide file. The app is the current R Shiny app. Built-in examples read committed tables and are not rescored. A researcher can upload one MIDI file in the current session and inspect the derived tables. Summary-table upload and batch MIDI upload are not implemented. Upload analysis does not join MSD, Taste Profile, or tagtraum metadata.

Figures cited below are produced by `Rscript analysis/midterm/midterm_eda.R`.

## 1. Problem and project goal

- Symbolic music can be symmetric in more than one way at the same time.
- The project measures those patterns in MIDI, then asks how they change, then how they vary across songs.
- Two local questions, in plain language:
  - **Occupy:** what rhythmic symmetries does this passage itself have?
  - **Continuation:** how does this passage continue the one before it?
- A single song-level average cannot answer either question.
- Today’s three exploratory questions match the three modules. Say up front that the local examples are 13 timelines, not the 2,481 MSD track rows.

## 2. What MIDI data are

- MIDI is a list of timed messages, not a recording.
- A note message has a pitch number, a velocity, a channel, and a time in ticks.
- The parser turns ticks into quarter-note beats and pairs each note-on with its note-off.
- Pitch class is the pitch number modulo 12, so octave is set aside when we ask about pitch class.
- Drums are channel 9. They can mark rhythm. They are left out of pitch histograms.
- Point at `src/midi_symmetry/notes.py`, `parse_midi` and `Note`.

## 3. Data sources and this sample

- **LMD-matched:** MIDI files linked to Million Song Dataset track ids. MSD here is metadata, not audio.
- Frame recorded in `analysis/features/manifest.json`: 31,034 tracks, 116,189 MIDI files. Stratified draw of 2,500 tracks, seed `20260914`, one MIDI per track.
- Counted from the committed tables (`analysis/midterm/tables/dataset_coverage.csv`):
  - 2,481 MSD track rows with 2,307 distinct MIDI hashes, plus 19 unreadable tracks. 147 hashes appear on more than one row.
  - 29,748 windows.
  - `song_hotttnesss` on 1,306 rows; Taste Profile plays on 951; genre label on 762; artist familiarity on 2,480.
  - 1,133 rows have `year <= 0`. That value is missing/unknown. It is not a historical year and is not analyzed as a numeric year.
- Optional joins: Echo Nest hotttnesss, Taste Profile play counts, tagtraum genre. A missed join does not drop the track row, except when the MIDI itself could not be read.
- Local \(S_t\) lives in a different file: 13 timelines × 8 windows = 104 rows, including 3 real MIDI ids. Do not generalize those three files.

## 4. Three observation levels

- **Note.** One sounding event. In memory only. No note-level analysis CSV.
- **Window.** One time slice. Production windows (29,748) are not the local \(S_t\) rows (104).
- **MSD track.** One scored track row. This sample selects one MIDI path per track, but 2,481 rows share 2,307 distinct MIDI hashes. Module 3 uses this level. The primary unit is the track row.
- Say the sentence: a song-level mean is not a claim about one bar.

## 5. Raw data to derived data

Walk the pipeline once, left to right:

1. MIDI messages → `Note` (`notes.py`).
2. 16-bin beat-class histogram (`rhythm.py`) and 12-bin pitch-class histogram (`pitch.py`).
3. Top-voice contour: highest non-drum pitch at each quantized onset (`melody_contour`).
4. Equal-time chroma windows (`form.py`).
5. Local scores, support flags, active sets (`symmetry_state.py`).
6. Factorized occupy and continuation transitions, then the legacy compatibility word.
7. R only reads the CSVs. Shiny only reads the CSVs.

## 6. Code: notes and the 16 rhythm bins

Show two short excerpts.

- `parse_midi`: note-on is stacked; note-off builds a `Note` with onset and duration in beats.
- `beat_class_histogram`: `onset % bar`, then `int((pos / bar) * 16)`.
- Say why: later math never sees ticks. Sixteen bins are a fixed grid, not a tuned parameter. In 4/4 a bin is one sixteenth of the bar. The cut is truncation, not the nearest bin.
- Rotation ignores the do-nothing shift, because every histogram matches itself at shift 0.

## 7. Code: pitch class, top voice, and windows

Show three short excerpts.

- `pitch_class_histogram`: 12 bins, drums skipped, mass = duration × velocity/127.
- `melody_contour`: one pitch per quantized onset, the highest one. That is the top voice. Inner voices are invisible to \(k\).
- `_align_transform`: \(T_k(x) = x + k \pmod{12}\), score \(1 - (\text{mean distance})/6\).
- `chroma_windows`: overlap of each note with each time slice.
- Say why: a histogram symmetry and an ordered transposition are different claims. Windows exist so continuation can compare a slice with the previous slice.

## 8. Code: support and active state

Show `_transform_support` and the `ACTIVE_MIN` lines of `_soft_actives`.

- Raw score: the stronger of the ordered (melody) route and the chroma route. `S_transposition` and `S_inversion` store that raw value. `transposition_k` and `inversion_axis` are its parameters.
- Support, melody: alignment length ≥ 3, confidence ≥ 0.50, at least two exact matches.
- Support, chroma: pitched chroma energy in both windows, and at least 3 occupied pitch classes in each.
- Activation: supported scores at or above 0.70. Policy B keeps the strongest *supported* route, which can be the other route, or `none`.
- `ACTIVE_MIN = 0.70` is a documented default in `thresholds.py`. It was not fitted to labels.
- Several groups may be active. None may be active.

## 9. H1 result — local structure

**Question.** Local structure varies across windows, and occupation does not necessarily identify the continuation.

Slide figure (16:9): `analysis/midterm/figures/h1_slide_occupy_vs_continuation.png`. Full report figure, if needed: `analysis/midterm/figures/h1_local_st_scores.png`. Table: `analysis/midterm/tables/h1_example_windows.csv`.

- Put the slide figure on the slide. It shows `preservation_aaaa` beside `transform_sequence`: occupy is the same, continuation differs. `rotation_to_reflection` stays the worked Module 1 / demo example, not this slide.
- Say these are example timelines, not the 2,481 MSD track rows.
- `preservation_aaaa` and `transform_sequence`, windows 1–7: both have `S_rotation = 1.0`, `S_reflection = 1.0`, occupy actives `rotation,reflection`.
- Continuation differs. Preservation: `S_repetition = 1.0`, active continuation `repetition,inversion`. Transposition score is 0.6666666666666669, below 0.70, so it is not active even though \(k = 2\) matches the chroma activation source.
- Transform sequence: `S_transposition = 1.0`, \(k = 2\), source and activation source both `melody`, and transposition is active.
- Stronger window: `rotation_to_reflection` window 3. Occupy actives empty (`S_rotation` 0.4285714285714287, `S_reflection` 0.5714285714285715). Continuation actives `transposition,inversion`. Raw route chroma (\(k = 3\), axis 11, scores about 0.9284766908852594). Activation route melody, fit 0.8571428571428572. The displayed \(k\) is not the active supported parameter.

## 10. H2 result — change over time

**Question.** Occupy and continuation need not change together, so one combined label can hide the difference.

Figure: `analysis/midterm/figures/h2_occupy_vs_continuation.png`. Table: `analysis/midterm/tables/h2_divergence_windows.csv`.

- Occupy is the top row. Cell text is establishment, then membership.
- Window 0 is the first observation: occupy `initial`, continuation `unobserved`, kept/lost/gained empty. Do not treat those blanks as zero change.
- Point at `rotation_to_reflection` window 3:
  - Occupy: `lost` / `contracted` (lost `rotation,reflection`).
  - Continuation: `remains_established` / `partial_reconfiguration` (kept inversion, lost repetition, gained transposition).
  - Legacy compatibility word: `transform` (`repetition` → `transposition`).
- Point at `break_aaab` window 6: occupy membership stays `none` (still `rotation,reflection`, score deltas 0) while continuation `contracted`. Legacy word: `breaking`.
- Also name window 5 and window 7 of `rotation_to_reflection`, and window 7 of `break_aaab`, if asked for the full list (6 later divergences on these two timelines).
- The 23/23 oracle checks the legacy word on synthetic cases. It is not evidence that Step 11 matches perception.

## 11. H3 result — across songs

**Question.** Rhythm and pitch summaries have their own distributions and relationships. Popularity associations that were already computed are weak.

- Distributions: `analysis/midterm/figures/h3_structural_distributions.png`. \(N = 2481\) MSD track rows. The spoken comparison is the scatter pair, with both the mean and the median:
  - Beat-class rotational symmetry: mean 0.8516692901699653, median 0.8695950583390526.
  - Pitch-class transposition distribution similarity (`pitch_transpositional_symmetry`): mean 0.6670020885851606, median 0.6799717954279385. This is the song-level 12-bin histogram measure, not local `S_transposition`.
- The six-panel figure also shows beat-class reflection, the IOI palindrome, pitch-class inversion distribution similarity, and sequential contour as context. Sequential contour (mean 0.14914850814958786, median 0.055933163409798925) is an additional contrast, not the pitch variable in the scatter. The IOI palindrome is wide (median 0.368421052631579).
- Scatter, chosen for interpretation rather than for a large correlation: beat-class rotational symmetry × pitch-class transposition distribution similarity.
  - Pearson \(r = 0.00627780353525151\)
  - Spearman \(\rho = 0.0186042918200326\)
  - \(N = 2481\) MSD track rows
  - `algebraic_identity = false`
- Say why this pair: one rhythm component, one distributional pitch-class component. The largest non-identity \(|r|\) in the correlation file is about 0.9066465149776136 and is a near-duplicate rhythm pair, so it was not used.
- If asked about duplicate MIDI hashes: the primary result stays the 2,481 track rows. A unique-MIDI table (`h3_unique_midi_sensitivity.csv`) uses one row per hash (\(N = 2307\)). Repeated hashes agreed on both selected columns (0 of 147 groups disagreed). Deduplicated Pearson is −0.000264208929689667 and Spearman is 0.01910274966408832. Do not replace the primary \(r\).
- Optional teaching figure, labeled on the slide: **Algebraic identity, not a discovery.** \(R_b = 1 - R_s\) on all 2,481 MSD track rows (maximum absolute gap 0).
- Popularity, from `analysis/popularity/correlations.csv`: for each popularity field, the figure shows the largest observed \(|r|\) among the 15 precomputed metrics. It is a descriptive ceiling, not a selected predictive model or a confirmatory effect. Largest \(|r|\) versus `song_hotttnesss` is 0.0322781 (\(N = 1306\), FDR \(p = 0.852666\), \(R^2 = 0.00104188\)), tied by the algebraic complement overall pitch symmetry. Largest \(|r|\) in that file is `temporal_phrase_reflection_symmetry` versus `artist_familiarity`, \(r = 0.0725272\) (\(N = 2480\), FDR \(p = 0.00448807\), \(R^2 = 0.00526019\)). Small \(R^2\) is the claim. Do not say symmetry causes popularity.

## 12. Module 1 — input, process, output

**Local Symmetry Explorer.** Tab: Symmetry state.

- **Input.** A committed timeline id and a stored `window_index`, or one uploaded `.mid` / `.midi` file and one of its eight windows. Not a threshold slider. Not a summary table.
- **Process.** For a built-in example, filter `symmetry_states.csv`. For an upload, read the session tables from `midi-symmetry state-export` (the existing Python analysis, 8 windows). Plot the five scores. Show active sets, raw-best \(k\) and axis, activation source, and support.
- **Output.** What is active in this window, and whether the displayed \(k\) is the raw-best parameter or also the active supported parameter.
- Still not in the app: a symmetry-type switch, a live threshold, summary-table upload, and batch MIDI upload.

## 13. Module 2 — input, process, output

**Symmetry Dynamics Explorer.** Tab: Transitions.

- **Input.** The same timeline and window. The selector is synced with Module 1.
- **Process.** Read the Step 11 columns already on `symmetry_transitions.csv`. Draw occupy and continuation (establishment, then membership). Keep `transition_type`, recovery, and regime columns under **Legacy / compatibility**.
- **Output.** Whether occupy and continuation changed together. Current membership and membership change are different questions.
- The compatibility word remains available for comparison. It is not the Step 11 description.

## 14. Module 3 — input, process, output

**Across-Song Relationship Explorer.** Tab: Across songs.

- **Input.** `songs.csv`, 2,481 MSD track rows with 2,307 distinct MIDI hashes. Two numeric structural columns. Popularity fields are not on this picker. The default pair’s pitch axis is pitch-class transposition distribution similarity, not local `S_transposition`.
- **Process.** Scatter, with Pearson \(r\), Spearman rho, and \(N\). Warn on algebraic identities, including \(R_b = 1 - R_s\).
- **Output.** A structural relationship, or an explicit identity warning. No new regression.
- Popularity, if someone asks, is the legacy Popularity analysis tab: the committed correlations, with their \(N\). Summary-table upload is not implemented. An uploaded MIDI is not joined to popularity or genre, and there is no genre filter.

## 15. Demo path (about two minutes)

Follow `docs/MIDTERM_SHINY_READINESS.md`. One window carries both a source mismatch and a real membership change.

1. **Symmetry state.** Timeline `rotation_to_reflection`, window `3` (about 17.70–23.60; 7 notes, all pitched).
   - Scores: rotation 0.4285714285714287, reflection 0.5714285714285715, repetition 0.3713906763541037, transposition and inversion both 0.9284766908852594.
   - Occupy actives empty. Continuation actives `transposition,inversion`.
   - Raw route chroma (\(k = 3\), axis 11). Activation route melody, fit 0.8571428571428572. Say that \(k\) is not the active supported parameter. Support reason for transposition: `eligible:melody`.
2. **Transitions.** Same timeline and window.
   - Occupy: `lost` / `contracted`. Continuation: `remains_established` / `partial_reconfiguration`.
   - Legacy strip: `transform`, labeled compatibility.
   - If there is time, window 0 of the same timeline: occupy `initial`, continuation `unobserved`.
3. **Across songs.** Leave the default pair, beat-class rotational symmetry × pitch-class transposition distribution similarity (`pitch_transpositional_symmetry`), and read \(r\), rho, and \(N\). Then set X to `R_b` and Y to `R_s` and read the identity warning. That pair is not a finding.
4. Open Popularity analysis only if asked. Do not treat it as the structural result.

A second stored contrast, if needed: `transform_then_repeat` window 3 has continuation `partial_reconfiguration`, and there the raw transposition source matches the activation source (`melody`).

## Researcher-use demo

Do this after the `rotation_to_reflection` demo. Do not replace that example. It is still the window that shows Policy B and Step 11.

1. Set **Data source** to **Uploaded MIDI**. Upload the bundled file `samples/symmetric.mid` (or another single `.mid` / `.midi` file). The privacy note says the file is analyzed for this session only and is not added to the committed corpus.
2. **Symmetry state.** The timeline picker steps aside. The sidebar shows the filename, `beats_per_bar`, note counts, and the selected window’s start and end. Move `window_index` across 0–7. Read the five local scores, occupy and continuation actives, support, and the raw-best `transposition_k` / `inversion_axis` warning.
3. **Transitions.** The window selector stays on the same index. Read occupy and continuation establishment, membership change, and score deltas. `transition_type` stays under **Legacy / compatibility**.
4. **Across songs.** The corpus scatter is unchanged. The uploaded file is a distinguished point, labeled with the filename, and a summary card lists its structural row. N, Pearson \(r\), and Spearman rho stay the corpus values (the default pair is still \(N = 2481\)). The algebraic-identity warning still appears for \(R_b\) versus \(R_s\).
5. Download `uploaded_symmetry_states.csv` and `uploaded_symmetry_transitions.csv` (and the song summary, or the ZIP). Those files are the session tables just shown.

Say the limits out loud: one file, eight equal-time windows, one `beats_per_bar` for the whole file, fixed thresholds, no perceptual claim, and no automatic popularity or tag join.

## 16. What this cannot conclude

- These local timelines do not estimate rates for the 2,481 MSD track rows.
- The primary across-song analysis uses MSD track rows. Because some track rows share the same MIDI hash, identical MIDI-derived structural values can receive more than one track-level observation. A unique-MIDI sensitivity analysis is reported separately.
- `year <= 0` on 1,133 rows is missing/unknown. It is not a historical year and is not analyzed as a numeric year.
- The scores have not been shown to match what listeners hear. The 23/23 count does not do that.
- The popularity correlations do not show that symmetry causes popularity.
- \(r = -1\) for \(R_b\) versus \(R_s\) is the definition \(R_b = 1 - R_s\).
- Users can upload one MIDI file in the current session. They cannot upload a summary table, and they cannot upload a batch of MIDI files. The upload is not added to the 2,481-row corpus.
- Thresholds were not fitted. Do not offer to “optimize” 0.70 in the room.
