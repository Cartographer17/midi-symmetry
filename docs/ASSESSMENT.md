# Independent audit of midi-symmetry (STA 6106)

Revision examined: `04d37e72b57893df26d28deb9d89fc68b616ed3a` (`main` at the time of the audit; “docs: label window-3 times as quarter-note beats; clarify support routes (#26)”).

Report reconciled: `Musical_Symmetry_Report.pdf` (Kevin Filomi, November 2026, 35 pages, LibreOffice writer; uploaded as `Musical_Symmetry_Report_f17e.pdf`). The teaching companion is `STA6106_Report_and_Code.zip`. It is not this repository. Its README states that the extract was taken from this commit.

This note does not change `ACTIVE_MIN` (0.70), the other classifier cuts, or any score formula. Passing tests are not evidence that the measures match musical perception or that structure predicts preference.

## 1. What the repository actually implements

The Python package parses MIDI to note events (`notes.py`), folds onsets into a 16-bin beat-class histogram (`rhythm.py`), builds 12-bin duration-weighted chroma (`form.chroma_windows`), and scores five local families in `symmetry_state.py`.

- **Meter.** One `beats_per_bar` for the file. The parser keeps the last `time_signature` message and the first `set_tempo`. Default before any time-signature message is 4/4. Later meter changes are not windowed separately.
- **Local windows.** Eight equal spans on `[earliest onset, latest offset)`. Onset exactly equal to the end time is placed in the last bucket (`notes_by_onset_window`). Rhythm uses the onset bucket. Chroma uses the overlap of the sounding interval with each window, weighted by `velocity / 127`, and skips drums. If every window has zero pitched energy, chroma falls back to a one-number drum-onset weight per window.
- **Rhythm bins.** `b = int((onset mod bar) / bar * 16) mod 16`, weight `velocity/127` (or 1 if velocity is missing or zero). The residual normalizes the histogram to sum to 1 and uses half the L1 distance, which is total variation and lies in `[0, 1]`. Rotation skips the identity shift. Reflection tries every axis.
- **Continuation.** Repetition is chroma cosine similarity, returned as 0 when either vector has no energy (the raw cosine helper would return 1 for two zero vectors; the state scorer does not use that). Transposition and inversion compare an ordered top-voice sequence (`melody_contour`, 1/32-beat onset buckets, highest pitch) with a chroma candidate. Displayed `S_transposition` / `S_inversion` are the stronger raw route. Policy B activation (`_support_first_candidate`) keeps only supported routes, and the active set uses that activation fit against 0.70.
- **Support.** Rotation and reflection share one check: positive onset weight, at least three distinct onsets, at least three occupied bins. Repetition requires pitched chroma energy in both windows and at least two pitched attacks in each. Melodic transposition/inversion require alignment length at least 3, exact-match confidence at least 0.50, and at least two exact matches. Chroma transposition/inversion require pitched energy and at least three occupied pitch classes in each window.
- **Ambiguity.** Among supported scores that reach 0.70, a runner-up within 0.10 of the leader and at least 0.65 is flagged. `BROKEN_MAX = 0.45` is defined and is not read by the classifier (`thresholds.py`).
- **Transitions.** Step 11 compares occupy sets and continuation sets separately (kept / lost / gained, establishment, membership change). `transition_type` is a legacy single label. `B_g` is a different diagnostic (expected established group that failed to continue).
- **Whole-song surface.** `analyze_notes` writes the 15 production scores. `R_s` is the equal-weight mean of rhythmic rotation, reflection, and IOI palindrome. `P_s` is the equal-weight mean of distributional pitch-class transposition, distributional pitch-class inversion, and sequential contour symmetry. `R_b = 1 - R_s` and `P_b = 1 - P_s`. Sequential melodic transposition and inversion are not inside `P_s`. Production window count is the nearest of `{4, 6, 8, 9, 12}` to `max(n_bars, 4)`, except files with fewer than two notes, which get 2. The stored production window table has 29,748 rows. Those rows are not the eight-window state classifier.
- **Corpus units, from `analysis/features/songs.csv`.** 2,481 matched-track rows, 2,481 distinct `msd_track_id` values, 2,307 distinct `midi_md5` values (147 hashes repeated; 174 extra rows; maximum multiplicity 6). `song_hotttnesss` is present on 1,306 rows, `play_count` on 951, `genre` on 762. `year` is numeric on every row; 1,348 are positive and 1,133 are 0. Year 0 is an unknown-year sentinel, not a calendar year. Popularity and play count are historical listening proxies, not individual preference ratings.
- **Local histories are not on those 2,481 rows.** `symmetry_states.csv` has 104 rows: 13 timelines × 8 windows (10 synthetic, 3 real MIDI ids). The same count is in `symmetry_transitions.csv`.

Shiny is a reader of those tables, plus an upload path that calls the Python exporter. It does not rescore when the window selector moves.

| Module | Question on screen | Inputs | Calculation in the app | Output |
| --- | --- | --- | --- | --- |
| 1 Symmetry state | What mathematical structure is present here? | Built-in timeline or an uploaded state bundle; one `window_index` | Filters stored rows. Does not recompute scores. | Five raw `S_t` lines, occupy vs continuation tiles, selected-window field table (scores, raw parameters, activation source and fit, support flags and reasons) |
| 2 Transitions | How does structure evolve through the song? | Same timeline and window, kept in sync with Module 1 | Reads stored Step 11 fields and legacy `transition_type` | Two-row establishment/membership strip, Step 11 table, legacy type strip, `B_g` lines |
| 3 Across songs | What patterns appear across many songs? | Two numeric song-level structural columns from `songs.csv` | Finite-pair Pearson and Spearman. Uploaded song is an overlay and is excluded from the coefficients. Algebraic identities warn. | Scatter and three summary numbers. No genre filter, no listening axis, no state histories |

## 2. Confirmed Module 1 `S_t` plot defects

Both reported defects are in the plotting code. Scores in the CSV were not wrong.

### (a) Lines joined equal scores, not consecutive windows

`output$state_s_plot` mapped a character tooltip, `text = paste0(component, ": ", fmt_num(score))`, together with `color` and `linetype`, and did not set `group`. ggplot2’s default group is the interaction of discrete aesthetics. `text` is discrete, so two windows of the same component were connected only when their formatted scores matched.

Evidence on stored `break_aaab`, component `S_repetition` (scores at windows 5, 6, 7 are 1, 0.680, 1). Before the fix, the plotly line trace was:

```
x: 0, NA, 6, NA, 1, 2, 3, 4, 5, 7
y: 0, NA, 0.68, NA, 1, 1, 1, 1, 1, 1
```

Window 7 was joined to the other 1.000 windows, and window 6 was a separate segment. The same mechanism dropped the link from window 0 to window 1 on `preservation_aaaa` wherever the score changed (`S_repetition` 0 then 1). ggplot2 3.4.4, plotly 4.10.4.

The same tooltip grouping was present on the Module 2 `B_g` chart. That chart now sets `group = group` and sorts by `window_index`. The regression test covers the `S_t` case, which is the one that was observed.

### (b) The dotted selected-window line was never drawn

The card header says “dotted line marks the selected window.” `mark_selected_window` sent the line through `plotly::layout(shapes = ...)`. In plotly 4.10.4, `layout()` only queues attributes. `plotly_build` merges them with `modifyList`, which updates named elements only. ggplotly had already stored an unnamed full-paper rectangle in `layout$shapes`, so the unnamed line was dropped. After `plotly_build`, the only shape was that rectangle (`type = "rect"`, transparent). The annotation is concatenated on a separate path, so the text “window N” could appear while the line did not. `geom_vline` is also dropped by this ggplotly build: a plot with `geom_vline(xintercept = 3)` still had only the paper rectangle and no vertical trace.

The fix builds the figure, then appends the dotted line as another unnamed shape. A second `plotly_build`, which Shiny performs at render, keeps the shape and does not duplicate traces. Checked on `break_aaab` with the selected window at 6: the repetition series is `x = 0,1,2,3,4,5,6,7` in that order, y matches the stored scores, and one shape has `type = "line"`, `dash = "dot"`, `x0 = x1 = 6`. A headless Chrome screenshot of that widget shows the dotted line labeled “window 6” and the repetition series dipping at window 6 instead of bridging across it (`/opt/cursor/artifacts/st_break_aaab_window6.png`).

Open rings at the selected window were already drawn with `geom_point` and were not the missing indicator the header describes.

## 3. Commands and results

Python, from the repository root, after `pip install -e ".[dev,analysis]"` and `pip install 'h5py>=3'` (the `datasets` extra; CI installs it):

```
python3 -m pytest -q --tb=line
```

Result: **459 passed, 1 skipped** in 15.48s. The skip is `tests/test_statsutil_equivalence.py::test_rankdata_matches_scipy` because `scipy` is not installed. An earlier run without `h5py` was **1 failed, 457 passed, 2 skipped**. The failure was `tests/test_popularity.py::test_load_summary_hotttnesss_row_aligned` (`ModuleNotFoundError: h5py`). That test passed after `h5py` was installed. These tests check the Python implementation against its own fixtures. They do not establish perceptual validity or a preference result.

R 4.3.3, ggplot2 3.4.4, plotly 4.10.4, shiny 1.8.0, testthat 3.2.1:

```
Rscript shiny/smoke.R
```

Result: exit 0. `smoke ok: 2481 tracks, 2481 MIDI rows`. Validation bundle: 104 `S_t` rows, 13 songs, 104 transitions, 16 verdicts. Upload smoke scored `samples/symmetric.mid`.

```
Rscript shiny/tests/run_tests.R
```

Result: exit 0 with `stop_on_failure = TRUE` (9 tests in `test-midterm-modules.R`, 15 in `test-researcher-upload.R`, including the new `S_t` regression). One warning during the upload server test: `Ignoring unknown aesthetics: text`. ggplot2 does not know the tooltip aesthetic; plotly still reads it. That warning is a consequence of putting `text` in `aes()`, which both the old and new charts do so the hover text exists.

## 4. Report versus repository

Quotes are short. Page numbers follow the PDF’s printed page.

### Incorrect or over-precise mathematics

- **Section 6.1, p. 13.** “It lies in `[0, 1)`.” Half the L1 distance between normalized histograms is total variation and can equal 1. The code documents “at most 1” (`mathutil.circular_rotation_break`). Perfect disagreement is inside the interval.
- **Section 7.4, p. 17.** “A fit score is a unitless scalar in `[0, 1)`.” Stored scores reach 1. On `preservation_aaaa`, `S_rotation` and `S_reflection` are 1 at every window. Section 6.1’s later sentence, “between zero and one,” is the closed interval and matches the code. The half-open interval should be `[0, 1]`.
- **Section 6.1 formula is otherwise the implemented residual.** `S = 1 - min r(g)` over non-identity rotations, and over reflections, after L1 normalization. Identity rotation is excluded. That part should stay.

### Algorithm descriptions that need a qualifier

- **Section 5.3.** “Typically `v_i / 127`” is right. A missing or zero velocity is weight 1 in the rhythm histogram and weight 0 in the chroma overlap. The MIDI parser does not keep note-on events with velocity 0, so the rhythm fallback matters for notes built outside that parser.
- **Section 5.6.** Drums are omitted from pitched chroma. The unstated fallback: if no window has pitched energy, the chroma series becomes a one-entry drum-onset weight. Cosine is then comparing those scalars.
- **Section 5.2 / 11.1.** The single bar length is the last time signature in the file, not a summary of every signature. The first tempo is kept and later tempo messages are ignored.
- **Section 5.8.** `K ∈ {4, 6, 8, 9, 12}` with a floor near four bars matches `choose_window_count`, except a file with fewer than two notes returns 2.
- **Section 6.3.** The local melody score is `1 - mean(d_12) / 6` on the shared prefix of the two top-voice sequences. That matches `_align_transform`. If fewer than two positions exist, that helper returns score 1. Support still requires three aligned positions, so the vacuous 1 does not activate. The whole-song sequential score is a different search (halves, adjacent statements, self-lag) and is not this local score.
- **Section 6.4 support table matches the code**, including Policy B: unsupported routes do not compete, neither route yields activation fit 0 and source `none`, and a group is active only when the supported fit is at least 0.70. Do not “correct” this table.
- **Empty rhythm windows.** If a window has no notes, `S_rotation` and `S_reflection` are stored as 1 and support fails. The report’s mismatch formula assumes a histogram that is being compared.

### Visualization versus calculation

- **Section 12.1, pp. 27–28, `rotation_to_reflection` window 3.** The table is numerically the stored raw scores, and the active flags match `transform_actives`:

  | Group | Stored `S_*` | Support eligible? | Activation fit | Active? |
  | --- | --- | --- | --- | --- |
  | Rotation | 0.4286 | yes | same raw score | no (below 0.70) |
  | Reflection | 0.5714 | yes | same raw score | no |
  | Repetition | 0.3714 | yes | same raw score | no |
  | Transposition | 0.9285 | melody yes, chroma no | **0.8571 melody** | yes |
  | Inversion | 0.9285 | melody yes, chroma no | **0.8571 melody** | yes |

  `source_transposition` is `chroma`, `transposition_activation_source` is `melody`, chroma support reason is `ineligible:prior_occupied_pitch_classes,current_occupied_pitch_classes` (1 and 2 occupied classes). Section 6.5 already says the 0.928 chroma scores fail chroma support and the supported melodic fit is about 0.857. The section 12.1 table puts 0.9285 in the “Recorded fit” column next to “Active? Yes.” A reader can think 0.9285 is the fit that crossed 0.70. The plotted Module 1 line is also the raw `S_*` value, not `transposition_activation_fit`. Say that explicitly next to the table.
- **Section 12.1.** “The 0.70 line” is the companion `plot_module1` reference line. The original Shiny chart does not draw a horizontal 0.70 line. Adding one on the raw-score chart would be misleading for transposition and inversion, because the number on the chart is not always the activation fit.
- **Section 11.6, p. 26.** The report already names the `S_t` line defect (equal labels joined; selected-window indicator missing). That description matches the code at `04d37e7`. This branch fixes both. The sentence should be updated after review to say the defect was in the plot construction, not in the stored scores, and that it is fixed only on the review branch until merged.
- **Module 1 sidebar.** It listed `BROKEN_MAX=0.45` beside the cuts the classifier uses. The classifier does not read it. The sidebar text on this branch says so. `WEAK_DROP` is used by the legacy `transition_type` weakening rule, not by the Step 11 membership labels.

### Local window versus whole song

The report’s sections 1.2, 5.8, 7.3, and 10.1 draw this distinction correctly. Keep it. The 29,748 production windows, the 104 example state rows, and the 2,481 song rows are three populations. Module 3 correlates whole-song columns. It does not correlate local `S_t`.

### Corpus numbers that match the stored table

Recomputed from `analysis/features/songs.csv` on this revision:

- Rhythmic rotational symmetry vs pitch-class transpositional symmetry, 2,481 finite pairs: Pearson **0.006278**, Spearman **0.018604**. The report’s 0.0063 and 0.0186 are the same figures rounded (section 10.3, p. 20).
- Same rhythm score vs `song_hotttnesss`, 1,306 pairs: Pearson **−0.02336**, Spearman **−0.03102**. Report section 10.6: −0.0234 and −0.0310.
- Same rhythm score vs `play_count`, 951 pairs: Pearson **−0.02348**, Spearman **−0.02892**. Report: −0.0235 and −0.0289.
- 2,307 MIDI hashes, 1,306 hotttnesss values, 951 play counts, 762 genre labels, 1,348 positive years. All match section 10.5.

These are descriptive associations on a matched, non-random extract. They are not a preference model. Near zero is not a proof of independence. Duplicate hashes reweight some files.

### Overstated completeness

The report’s own sections 11 and 12 are mostly careful. Statements that still need to stay qualified, including if a later draft shortens them:

- The original objective, structure against preference, is not achieved. Local supported-state histories do not exist for the 2,481 tracks. Section 10.6 and 11.5 already say this. Do not drop that sentence.
- “23 passing Boolean checks over ten synthetic timelines” matches `state_transition_synthetics.csv`: 23 named checks, all `passed=True`, plus 10 unlabeled case summaries. That is a check of specified synthetic behavior, including legacy labels. It is not a listening study. Section 11.2 says this. Keep it next to any slide that shows 23/23.
- Shiny has not been shown here to be free of every display defect. The `S_t` lines and the selected-window marker were defective at `04d37e7`. Deployment to shinyapps.io is not claimed by the repository and was not tested.
- The companion README says no R interpreter was available when that package was authored. This audit did run the repository’s R tests. It did not render the companion `.Rmd` (that file lives outside the repo).

### Reproducibility notes worth adding to the report

- Pin the git revision. The companion README already cites `04d37e72b57893df26d28deb9d89fc68b616ed3a`. The report body should cite it in the same sentence as the 2,481-row extract.
- State that year 0 is stored on 1,133 rows and is not a calendar year. “1,348 positive known release years” is correct only with that gloss.
- State that Module 1 lines are raw `S_*`, while transposition and inversion activation can be a different number (`*_activation_fit`).
- Give the commands that regenerate the Python tests and the Shiny tests, and say that a green run is not musical validation.
- The companion’s `verify_data.py` checks the packaged CSV. It does not execute the Python symmetry engine.

## 5. Where each claim lives

**(A) Implemented in this repository**

- MIDI parse, 16-bin rhythm, 12-bin chroma, five local scores, support rules, 0.70 activation, Policy B, factorized Step 11, legacy `transition_type`, eight-window upload export.
- Shiny Modules 1–3 as in the table in section 1, including algebraic-identity warnings on Module 3.
- Whole-song 15 scores, `R_s` / `P_s` / `R_b` / `P_b`, 29,748 production windows, 2,481-row song table.
- Legacy popularity scatter (separate tab), Studies A–I tables, validation verdicts.
- Synthetic state checks stored under `analysis/validation/`.

**(B) Only in the teaching companion**

- `R/module_demos.R`, `run_demos.R`, `app.R`, and the Rmd chunks: a second, smaller Shiny app.
- Module 1 bar chart with an explicit 0.70 reference line and active/inactive colors.
- Module 3 distribution histogram, listening-proxy scatter, genre boxplots for large labeled groups, and a “one row per MIDI hash” checkbox that recomputes the displayed association.
- `verify_data.py` and `generate_reference_figures.py`.

**(C) Offline analyses already stored in this repository**

- `analysis/studies/` (descriptive quartiles, correlations, nonlinear fit JSON, genre Kruskal–Wallis, PCA loadings, clusters, uncertainty, event timing).
- `analysis/popularity/` correlations, including the multiplicity and missingness summaries.
- `analysis/midterm/` H1–H3 tables and figures (example windows, transitions, structural pair, popularity comparison, unique-MIDI sensitivity).
- `analysis/validation/` reliability, periodicity, boundary, and synthetic tables.
- The report’s section 10.4 description of these studies matches that split: they are not all widgets on the Across songs tab.

**(D) Proposed or unfinished**

- Corpus-wide eight-window supported-state histories for the 2,481 tracks, and any regression of those histories on listening proxies.
- Perceptual calibration of 0.70, a 48-bin rhythm sensitivity on the study corpus, phrase-aligned windows, and a hosted shinyapps.io app with a working Python upload.
- A Module 3 contrast finder. The companion’s guided panels are a teaching view of existing columns, not that corpus-history pass.

## 6. Module 3: what belongs in the original app

The companion expansions are useful in the teaching package because a reader can change the question without reading the studies CSVs. They should not be copied into the research app as a second implementation.

| Companion feature | Recommendation |
| --- | --- |
| Structural scatter, Pearson, Spearman, identity warning | Already in Module 3. Leave the math alone. |
| One-sentence unit warning: 2,481 rows, 2,307 hashes, year 0, not a state history, not preference | **Added on this branch.** The old sentence said “each point is one song,” which hides repeated MIDI hashes. |
| Distribution histogram | Stay in the companion. Studies A already stores quartiles. |
| Listening-proxy scatter | Stay on the existing Legacy popularity tab and in the companion. Do not add it to the structural Module 3 card. The proxies are not preference. |
| Genre boxplots | Stay in the companion. The research app already shows a small Kruskal–Wallis table; most tracks have no genre label, and several genres have fewer than 15 songs. |
| Checkbox that recomputes after keeping one row per hash | Stay in the companion. The representative row is order-dependent. The original app now states the repeated-hash count instead of offering a silent dedupe. |
| Invented local-state histories for the 2,481 songs | Do not add. The columns do not exist. |

Identity warnings are unchanged: `R_b = 1 - R_s`, `P_b = 1 - P_s`, and the breaking complements still raise the alert, and an uploaded point is still excluded from the correlation.

## 7. What this branch changes

- `state_score_plotly`: lines grouped by component, rows ordered by window, dotted selected-window line appended after `plotly_build`.
- `B_g` chart: same grouping fix.
- Module 3 copy: matched-track rows, distinct MIDI hashes, year ≤ 0, and the preference disclaimer.
- Module 1 sidebar: `BROKEN_MAX` is recorded and unused by the classifier.
- Regression test on `break_aaab` for window order, stored y values, the dotted shape, and a second `plotly_build`.

No threshold, support rule, or score formula changed.

## 8. Still open

- The original objective is open: supported local histories have not been computed for the matched corpus, so structure has not been shown to track preference.
- The `S_t` chart still plots raw scores. Transposition and inversion activation fits can differ, as in the window-3 example. The table has both numbers; the line does not.
- Hover legend names are the ggplot interaction `(component, split)`, which is hard to read. Pre-existing. Not changed here.
- Step 11 row highlight is `DT::formatStyle` on the character `window_index` (`#fdebd0`). It is not the plotly shape bug. This audit did not do a separate browser pass on that table. The Step 11 strip’s dotted line is a static ggplot `geom_vline`, which does not go through `mark_selected_window`.
- Support flags are columns in the selected-window table, with a one-line glossary. There is no single sentence on the plot that says “supported but below 0.70” or “raw chroma 0.928, activating melody 0.857.”
- `scipy` is not installed in this environment, so one Python equivalence test was skipped.
- Tests passing does not validate the musical or statistical claims.
