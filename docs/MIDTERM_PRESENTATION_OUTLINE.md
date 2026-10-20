# Midterm presentation outline

About 12 sections. This is a speaking outline, not a slide file. The code to put on screen is `docs/MIDTERM_IMPLEMENTATION_WALKTHROUGH.md`. The one-page course report is `docs/MIDTERM_COURSE_REPORT.md`. The long EDA draft stays `docs/MIDTERM_REPORT_DRAFT.md`.

Dr. Chang’s five requirements, and where each one is answered:

1. **What the underlying mathematical music symmetry research is.** Sections 2 and 3.
2. **What the Statistical Computing project is.** Section 4.
3. **How the project’s data and derived variables are obtained.** Section 5.
4. **What each of the three application modules specifically does.** Sections 6–8, the “What the module does” lines.
5. **How the modules actually operate, through their implementation.** Sections 6–8, the function lists, and the live path in section 9. Open the walkthrough for the excerpts.

The app is the current R Shiny app. The three modules are tabs (`nav_panel` in `shiny/app.R`), not namespaced Shiny modules. Built-in examples read committed tables and are not rescored. A researcher can upload one MIDI file in the current session. Summary-table upload and batch MIDI upload are not implemented. Upload analysis does not join MSD, Taste Profile, or tagtraum metadata.

H1–H3, the popularity correlations, and the corpus distributions are backup. Use them when a question asks for a result. Do not lead with them.

Figures cited below are produced by `Rscript analysis/midterm/midterm_eda.R`.

## 1. Title

**Slide.** midi-symmetry. Three questions: what structure is in this passage, how that structure changes, and how song-level summaries vary across a corpus.

**Speaking notes.** Say that the talk follows the five requested points: the mathematics, the computing project, the data, what each module does, and the code that does it. The local examples are 13 timelines. They are not the 2,481 MSD track rows.

**Figure.** None.

**Sources.** `shiny/app.R` (`nav_panel` for Symmetry state, Transitions, Across songs). `docs/MIDTERM_IMPLEMENTATION_WALKTHROUGH.md`.

## 2. The mathematical research

**Requirement 1.**

**Slide.**

- A MIDI passage can be symmetric under more than one action at once.
- Two local questions, kept separate on purpose:
  - **Occupy:** what rhythmic symmetries does this passage itself have? Rotation and reflection of the beat-class histogram.
  - **Continuation:** how does this passage continue the one before it? Repetition, transposition, and inversion.
- A song-level average such as \(R_s\) cannot answer either question.
- Several groups may be active. None may be active. Activation is a documented threshold plus a support check, not a fitted label.

**Speaking notes.** The research object is the group action, not a listener survey. Rotation and reflection here are cyclic matches of a 16-bin onset histogram. Transposition and inversion here are matches on pitch class, either of the top-voice contour or of a chroma vector. Repetition is the same material again. Identity transposition (shift 0) is not called transposition.

**Figure.** None on this slide. The contrast figure is in the backup section.

**Sources.** `src/midi_symmetry/symmetry_state.py` (`_window_occupy`, `_continuation`). `src/midi_symmetry/thresholds.py` (`ACTIVE_MIN = 0.70`). `docs/MIDTERM_METHODS.md`.

## 3. The mathematical model that the code implements

**Requirement 1, continued.**

**Slide.**

- Five local scores: `S_rotation`, `S_reflection`, `S_repetition`, `S_transposition`, `S_inversion`.
- Raw transposition and inversion scores keep the stronger of two routes (top voice, chroma). `transposition_k` and `inversion_axis` are that raw-best parameter.
- Policy B activates the strongest *supported* route. That route can be the other one, or neither. The stored `k` is not rewritten.
- Step 11 reports occupy and continuation separately: kept, lost, and gained groups; establishment; membership change; raw-fit deltas.
- `transition_type` remains a legacy compatibility word. It is not the Step 11 description.

**Speaking notes.** Support is not the same thing as a high score. A window can have eligible occupy support and still have empty occupy actives, because both scores are below 0.70. Walk through that distinction on the demo window, not as a new formula.

**Figure.** Optional, if you need a picture before the app: `analysis/midterm/figures/h2_occupy_vs_continuation.png`.

**Sources.** `_soft_actives`, `_support_first_candidate`, `_factorized_transition`, `_build_transitions`, `_transition_type` in `src/midi_symmetry/symmetry_state.py`. `docs/STEP_10_SOURCE_SELECTION.md`. `docs/STEP_11_FACTORIZED_TRANSITIONS.md`.

## 4. What the Statistical Computing project is

**Requirement 2.**

**Slide.**

- Python performs the measurements, the state classification, the transitions, and the MIDI export.
- R Shiny is the interactive application: reactive selection, the three explorers, the scatter, and the correlation statistics.
- The instructor permits either framework. This project keeps both, because the split already runs.
- The three modules are conceptual modules presented as tabs. They are not formal namespaced Shiny modules.

**Speaking notes.** Do not offer a migration. If asked why not Shiny for Python: the Python package already owns the measurements, and the R app already presents them. Moving the UI would not change a score. If asked whether the tabs are formal Shiny modules: no. `shiny/app.R` has one `server` function and three `nav_panel` pages. Flag formal namespaced-module encapsulation only if the syllabus requires it. That packaging would not change the analysis.

**Figure.** None. The app is the figure.

**Sources.** `shiny/app.R`. `shiny/R/state_panels.R` (`state_tab_ui`, `transitions_tab_ui`). `shiny/R/panels.R` (`structural_tab_ui`). `src/midi_symmetry/state_export.py` (`export_one_midi`).

## 5. How the data and the derived variables are obtained

**Requirement 3.**

**Slide.** Left to right, and name which layer you are in:

1. Raw MIDI messages → `Note` (`parse_midi`). In memory only.
2. `beat_class_histogram`, `pitch_class_histogram`, `melody_contour`, `chroma_windows`. In memory only.
3. `_window_occupy` and `_continuation`, then `_soft_actives`, then `_factorized_transition`.
4. `export_one_midi` writes `song.csv`, `states.csv`, `transitions.csv`, `manifest.json`.
5. The corpus tables are an earlier Python extract: `analysis/features/songs.csv` and `analysis/features/windows.csv`.
6. R reads those files. An upload calls the Python CLI through `system2()` and loads the session tables. The session files are not added to the corpus.

**Counts to say out loud.**

- 2,481 MSD track rows, 2,307 distinct MIDI hashes, 19 unreadable tracks. 147 hashes appear on more than one row. These rows are not 2,481 unique MIDI files.
- 29,748 production windows. They are not local Step 10/11 state rows.
- Local examples: 13 timelines × 8 windows = 104 state rows, including 3 real MIDI ids.
- `song_hotttnesss` on 1,306 rows; Taste Profile plays on 951; genre label on 762; artist familiarity on 2,480.
- 1,133 rows have `year <= 0`. That value is missing/unknown. It is not a historical year.

**Speaking notes.** A song-level mean is not a claim about one bar. Production windows and local state windows are different tables. The sampling frame in `analysis/features/manifest.json` is 31,034 tracks and 116,189 MIDI files, stratified draw of 2,500 tracks, seed `20260914`, one MIDI path per track.

**Figure.** None required. Coverage table: `analysis/midterm/tables/dataset_coverage.csv`.

**Sources.** `src/midi_symmetry/notes.py`, `rhythm.py`, `pitch.py`, `form.py`, `symmetry_state.py`, `state_export.py`. `shiny/R/upload.R` (`run_state_export`). `docs/MIDTERM_DERIVED_DATA_WALKTHROUGH.md`.

## 6. Module 1 — Local Symmetry Explorer

**Requirements 4 and 5.** Tab: **Symmetry state**.

**Slide.**

- **Does:** shows the five local scores for one window, which groups are active, and whether the displayed `k` is the raw-best parameter or also the active supported parameter.
- **Input:** one committed timeline and one `window_index`, or one uploaded MIDI and one of its eight windows.
- **Code path:** `_window_occupy`, `_continuation`, `_soft_actives`, `analyze_state_series` write the row. `states_sel` and `window_state` choose it. `module1_window_detail` labels it. `state_tab_ui` lays out the tab. The plot is `output$state_s_plot`.
- Changing the window filters the stored table. It does not rescore.

**Speaking notes.** Point at the walkthrough excerpts for `_soft_actives` and for `window_state`. Say that `S_transposition` is the raw-best score and `transposition_activation_fit` is the supported score. They are allowed to disagree.

**Figure.** The app. Backup still: `analysis/midterm/figures/h1_local_st_scores.png`.

**Sources.** `src/midi_symmetry/symmetry_state.py`. `shiny/app.R`. `shiny/R/midterm_modules.R`. `shiny/R/state_panels.R`.

## 7. Module 2 — Symmetry Dynamics Explorer

**Requirements 4 and 5.** Tab: **Transitions**.

**Slide.**

- **Does:** shows whether occupy and continuation changed together, as kept / lost / gained groups, establishment, and membership change.
- **Input:** the same timeline and window. The selector is synced with Module 1.
- **Code path:** `_factorized_transition` and `_build_transitions` write the columns. `step11_strip_data`, `step11_strip_plot`, and `step11_table_frame` display them. `transitions_tab_ui` lays out the tab.
- `transition_type` stays under **Legacy / compatibility**. It is not the Step 11 description.

**Speaking notes.** Current membership and membership change are different questions. Window 0 is the first observation: occupy `initial`, continuation `unobserved`. Do not read those blanks as zero change.

**Figure.** The app. Backup: `analysis/midterm/figures/h2_occupy_vs_continuation.png`. Table: `analysis/midterm/tables/h2_divergence_windows.csv`.

**Sources.** `src/midi_symmetry/symmetry_state.py`. `shiny/R/midterm_modules.R`. `shiny/R/state_panels.R`. `shiny/app.R` (the two `observeEvent` blocks that sync `window_index` and `window_index_t`).

## 8. Module 3 — Across-Song Relationship Explorer

**Requirements 4 and 5.** Tab: **Across songs**.

**Slide.**

- **Does:** scatters two song-level structural columns and reports Pearson \(r\), Spearman rho, and \(N\). Warns when the pair is an algebraic identity, including \(R_b = 1 - R_s\).
- **Input:** `analysis/features/songs.csv`. Popularity fields are not on this picker. The default pitch axis is `pitch_transpositional_symmetry`, the song-level distributional measure, not local `S_transposition`.
- **Code path:** Python wrote the columns (`flatten_song` / the extract). R filters columns in `structural_numeric_columns`, drops non-finite pairs in `structural_points`, and correlates in `structural_association`. `corpus_association_ignoring_overlay` ignores the uploaded row. `algebraic_identity_note` writes the warning. `structural_tab_ui` lays out the tab.
- An uploaded MIDI is a distinguished point. It is excluded from the corpus \(N\), \(r\), and rho.

**Speaking notes.** Say why a column can be missing from the picker: it is an id, a path, a genre, a year, a popularity field, or it does not have two distinct finite values. Say why a point can be missing from the cloud: one of the two values is not finite. Say why the identity warning matters: the correlation restates the definition. It is not a relationship found across songs. Do not describe \(r\) as a cause.

**Figure.** The app. Backup scatter: `analysis/midterm/figures/h3_structural_scatter.png`. Identity figure: `analysis/midterm/figures/h3_algebraic_identity_Rb_Rs.png`. Distributions: `analysis/midterm/figures/h3_structural_distributions.png`.

**Sources.** `shiny/R/midterm_modules.R`. `shiny/R/upload.R`. `shiny/R/panels.R`. `shiny/app.R` (`structural_stats`, `output$struct_scatter`). `src/midi_symmetry/extract.py` (`flatten_song`).

## 9. Live demonstration

**Requirement 5.** Follow the procedure in `docs/MIDTERM_IMPLEMENTATION_WALKTHROUGH.md`. The spoken numbers below are rounded from the stored row. The verification table keeps the exact CSV values. Those values were checked in `analysis/validation/symmetry_states.csv` and `analysis/validation/symmetry_transitions.csv` for `rotation_to_reflection`, window 3. The `shiny/data/validation/` copies of those two rows match.

**Slide.** Timeline `rotation_to_reflection`, window 3, about 17.7 to 23.6 quarter-note beats. Seven notes, all pitched. Rotation about 0.43, reflection about 0.57, repetition about 0.37. Transposition and inversion both about 0.93. Occupy actives empty. Continuation actives transposition and inversion. The raw route is chroma, with \(k = 3\) and axis 11. The activation route is melody, fit about 0.86.

**Speaking notes.**

1. **Symmetry state.** Say the rounded scores above. Occupy support is still eligible. The occupy scores are below 0.70, so the occupy active set is empty. Chroma support is false because the prior window has 1 occupied pitch class and the current window has 2. Melody is the route Policy B activates, so the displayed \(k\) is not the active supported parameter.
2. **Transitions.** Same window. Occupy is lost and contracted: it loses rotation and reflection. Continuation remains established and is only partly reconfigured: it keeps inversion, loses repetition, and gains transposition. The legacy strip says `transform`, from repetition to transposition, and that strip is labeled compatibility.
3. **Across songs.** Leave the default pair and read \(r\), rho, and \(N\). Then set X to `R_b` and Y to `R_s` and read the identity warning.
4. If there is time: **Uploaded MIDI**, file `samples/symmetric.mid`. Walk windows 0–7 in Module 1, confirm Module 2 stays on the same index, and show the Module 3 overlay sitting outside the corpus statistics. Download `uploaded_symmetry_states.csv` and `uploaded_symmetry_transitions.csv`.

**Verification table.** Exact stored values for this window. Do not read these digits aloud.

| Field | Stored value |
| --- | --- |
| `start_time`, `end_time` | `17.700000000000003`, `23.600000000000005` |
| `S_rotation`, `S_reflection` | `0.4285714285714287`, `0.5714285714285715` |
| `S_repetition` | `0.3713906763541037` |
| `S_transposition`, `S_inversion` | `0.9284766908852594`, `0.9284766908852594` |
| `transposition_activation_fit`, `inversion_activation_fit` | `0.8571428571428572`, `0.8571428571428572` |

**Fallback.** If the upload fails, stop at step 3. The built-in timeline does not need a live Python call. The same rows are in the validation CSVs.

**Sources.** The walkthrough’s checked table. `shiny/R/upload.R` (`researcher_privacy_note`, the download buttons).

## 10. Backup results, if asked

These are not the spine of the talk. They illustrate the modules. Do not add a causal sentence.

**H1.** Local structure varies, and occupy does not identify continuation. Figure: `analysis/midterm/figures/h1_slide_occupy_vs_continuation.png`. Table: `analysis/midterm/tables/h1_example_windows.csv`. Example timelines only.

- `preservation_aaaa` and `transform_sequence`, windows 1–7: both have `S_rotation = 1.0`, `S_reflection = 1.0`, occupy actives `rotation,reflection`.
- Preservation continuation: `S_repetition = 1.0`, active continuation `repetition,inversion`. Transposition score is `0.6666666666666669`, below 0.70.
- Transform sequence: `S_transposition = 1.0`, \(k = 2\), source and activation source both `melody`.

**H2.** Occupy and continuation need not change together. Figure: `analysis/midterm/figures/h2_occupy_vs_continuation.png`. The worked case is the demo window. Also, if asked: `break_aaab` window 6 keeps occupy membership `none` while continuation contracts, and the legacy word is `breaking`. The 23/23 oracle checks the legacy word on synthetic cases. It is not evidence that Step 11 matches perception.

**H3.** \(N = 2481\) MSD track rows. Spoken pair, beat-class rotational symmetry × pitch-class transposition distribution similarity: mean `0.8516692901699653` and median `0.8695950583390526` against mean `0.6670020885851606` and median `0.6799717954279385`. Pearson \(r = 0.00627780353525151\), Spearman \(\rho = 0.0186042918200326\), `algebraic_identity = false`. A unique-MIDI table uses \(N = 2307\); do not replace the primary \(r\). \(R_b = 1 - R_s\) holds on all 2,481 rows (maximum absolute gap 0).

**Popularity.** From `analysis/popularity/correlations.csv`. Largest \(|r|\) versus `song_hotttnesss` is `0.0322781` (\(N = 1306\), FDR \(p = 0.852666\), \(R^2 = 0.00104188\)). Largest \(|r|\) in that file is `temporal_phrase_reflection_symmetry` versus `artist_familiarity`, \(r = 0.0725272\) (\(N = 2480\), FDR \(p = 0.00448807\), \(R^2 = 0.00526019\)). Small \(R^2\) is the claim. Do not say symmetry causes popularity.

## 11. What this cannot conclude

**Slide.**

- These local timelines do not estimate rates for the 2,481 MSD track rows.
- Some track rows share a MIDI hash, so identical MIDI-derived values can appear on more than one row. The primary across-song analysis still uses the track rows.
- `year <= 0` on 1,133 rows is missing/unknown.
- The scores have not been shown to match what listeners hear. The 23/23 count does not do that.
- The popularity correlations do not show that symmetry causes popularity.
- \(r = -1\) for \(R_b\) versus \(R_s\) is the definition \(R_b = 1 - R_s\).
- One session MIDI can be uploaded. A summary table cannot. A batch of MIDI files cannot. The upload is not added to the corpus.
- Thresholds were not fitted. Do not offer to tune 0.70 in the room.
- The three modules are tabs. Formal namespaced Shiny modules are not part of this app.

**Speaking notes.** Stop on the claim that was asked. Do not widen it.

**Sources.** `docs/MIDTERM_QA_PREP.md`. `analysis/validation/VALIDATION_FINDINGS.md`. `shiny/README.md`.
