# Midterm Shiny readiness

The R app now has a visible path through the three modules in the proposal. Built-in examples still read committed tables. Those tables are not rescored, thresholds are not recomputed, and Step 10 / Step 11 semantics are unchanged. A researcher can also analyze one MIDI file for the current session by calling the existing Python package. `docs/MIDTERM_SHINY_MODULE_AUDIT.md` is the pre-change audit. The speaking outline is `docs/MIDTERM_PRESENTATION_OUTLINE.md`. The code to open during that talk is `docs/MIDTERM_IMPLEMENTATION_WALKTHROUGH.md`. The one-page course report is `docs/MIDTERM_COURSE_REPORT.md`.

## Module 1 — Local Symmetry Explorer

Question: **What mathematical structure is present here?**

Tab: **Symmetry state**.

- A `window_index` selector for the selected timeline. For a built-in example, choices are the `window_index` values already stored on that song in `symmetry_states.csv`. For an uploaded MIDI, choices are the eight session windows. Changing the timeline, or finishing an upload, resets the selector to the first window. The same control is synced with Transitions.
- The existing five `S_t` curves stay (`S_rotation`, `S_reflection`, `S_repetition`, `S_transposition`, `S_inversion`). A dotted line and a ring mark the selected window. Scores and thresholds are the stored values (`ACTIVE_MIN=0.70`, `WEAK_DROP=0.12`, `BROKEN_MAX=0.45`, `AMBIGUITY_GAP=0.10`).
- The selected-window table lists, when the column is present: window bounds and note counts; the five scores; current active state (`occupy_actives`, `transform_actives`, and the related active-set fields); occupy parameters (`rotation_offset`, `reflection_axis`); raw continuation measurement (`source_transposition`, `transposition_k`, `transposition_confidence`, `source_inversion`, `inversion_axis`, `inversion_confidence`); Policy B diagnostics (`transposition_activation_source`, `transposition_activation_fit`, `inversion_activation_source`, `inversion_activation_fit`); and the five `*_support_eligible` / `*_support_reason` pairs.
- Wording on that card: raw score = strongest numerical measurement route; support = whether enough evidence exists; activation source = strongest supported route.
- `transposition_k` and `inversion_axis` are labeled RAW-BEST parameters from `source_transposition` / `source_inversion`. The reading calls a value the active supported parameter only when that raw source equals the activation source and the source is not `none`.

## Module 2 — Symmetry Dynamics Explorer

Question: **How does structure evolve through the song?**

Tab: **Transitions**.

- The legacy `transition_type` strip, the six type cards, and the bottom table stay. They are headed **Legacy / compatibility**. `transition_type`, `recovery_time`, `material_recovered`, `temporary_break`, `regime_change`, and `break_duration` are unchanged compatibility diagnostics.
- A Step 11 strip has two rows over `window_index`: Occupy on top, Continuation below. Cell text is establishment, then membership change. Color is membership change (`expanded`, `contracted`, `partial_reconfiguration`, `total_reconfiguration`, `none`, plus `initial` and `unobserved` on a first observation).
- A filterable Step 11 table shows the occupy and continuation columns already on `symmetry_transitions.csv` (observed, establishment, membership change, prior/current/kept/lost/gained groups, and the score deltas), plus `occupy_actives` and `transform_actives` from the matching state row.
- **Current membership** is the active set in the window (`occupy_actives` / `transform_actives`). **Membership change** is the Step 11 comparison with the prior window. The tab states those as different questions.
- The dotted line and the highlighted table row follow the Module 1 window.

## Module 3 — Across-Song Relationship Explorer

Question: **What patterns and relationships appear across many songs?**

Tab: **Across songs**. Legacy Part 1 → **Popularity analysis** is still the score × popularity scatter, with a pointer to this tab.

- Song-level table: `analysis/features/songs.csv` (2481 rows in this tree). `analysis/popularity/joined.csv` is the fallback if `songs.csv` is absent. An uploaded MIDI is not appended to that table. When both selected columns exist on its one-row summary, the scatter draws it as a distinguished overlay labeled with the filename. Corpus N, Pearson *r*, and Spearman rho do not include it. A summary card shows the uploaded structural row. The corpus is not a normative population.
- X and Y selectors list numeric structural columns only. Ids, paths, artist/title, year, genre, match score, and popularity fields (`song_hotttnesss`, `play_count`, `log_play_count`, `artist_hotttnesss`, `artist_familiarity`, and the listener count) are excluded. Columns with fewer than two distinct finite values are excluded, including the constant `contextual_event_threshold`.
- The plot is a scatter with Pearson *r*, Spearman rho, and N of finite pairs. It does not fit a new regression and it does not draw the popularity OLS line.
- Algebraic identities show a warning, **Algebraic identity, not a discovery.** The explicit list includes `rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry`, `pitch_symmetry_breaking = 1 - overall_pitch_symmetry`, `R_b = 1 - R_s`, and `P_b = 1 - P_s`, plus the equal-by-construction aliases among `R_s` / `R_b` / `overall_rhythmic_symmetry` / `rhythmic_symmetry_breaking` and the pitch counterparts. Those identities hold on all 2481 rows of `songs.csv`. Pairs flagged `algebraic_identity` in `analysis/validation/feature_correlations.csv` are warned as well. `R_b` and `P_b` are not in that correlation file, so the explicit list covers them.

## Single-MIDI researcher path

**Data source** at the top of the app is **Built-in examples** or **Uploaded MIDI**. Built-in examples are the committed timelines and the 2,481-row corpus. Uploaded MIDI accepts one `.mid` or `.midi` file through `fileInput`. The file is copied into a session temporary directory under a generated name, analyzed with `midi-symmetry state-export`, and removed when the session ends. The command is `system2()` with separated arguments. The original client filename is a display label, not a shell string. Failures stay in the page as a short message. A Python traceback is not the message.

The Python command is `midi-symmetry` after `pip install -e .`, or `python3 -m midi_symmetry` when the console script is not on `PATH`. `MIDI_SYMMETRY_BIN` overrides the executable. This was verified locally. Cloud deployment is not claimed.

Downloads, enabled after a successful analysis, are `uploaded_song_summary.csv`, `uploaded_symmetry_states.csv`, `uploaded_symmetry_transitions.csv`, and a ZIP of those three files plus `manifest.json`. They are the tables the modules are showing.

Near the upload control, the page states that the MIDI is analyzed for the current session, is not added to the committed corpus, and is separate from the built-in examples. The same panel lists the MVP limits: one file; 8 equal-time windows; one `beats_per_bar` for the performance; no listener or perceptual validation; fixed documented thresholds (`ACTIVE_MIN = 0.70`); no automatic MSD, Taste Profile, or tagtraum join; the Module 3 point is an overlay, not a new corpus member; summary-table upload is not implemented; batch upload is future work.

## Intentionally partial / planned

Not in this pass:

- Summary-table or CSV upload
- Batch MIDI upload
- Live threshold recomputation or threshold sliders
- A symmetry-type selector that hides curves or rescores
- Genre filters
- New regression models
- Beat-class or pitch-class histograms for the selected window
- Drawing `S_ioi_palindrome`, the distributional pitch necklaces, or `S_rhythm_repeat` on the `S_t` line plot (they stay in the component catalog)

Validation, Algorithms, Scores, and Studies A–I are unchanged readers of committed tables.

## Tabs to show

| Order | Tab | What to point at |
| --- | --- | --- |
| 1 | Overview | The three-module list, then occupy vs continuation |
| 2 | Symmetry state | Module 1. Timeline, window, five scores with the window line, selected-window table |
| 3 | Transitions | Module 2. Step 11 strip and table, then the legacy `transition_type` strip labeled compatibility |
| 4 | Across songs | Module 3 structural scatter, then an identity warning |
| 5 | Legacy Part 1 → Popularity analysis | Only if asked how popularity was studied. It is a different plot |

Algorithms and Scores are there if a definition question comes up. Validation is the KEEP / DROP frame, not one of the three explorers.

## Demo path (about two to three minutes)

Verified from `analysis/validation/symmetry_states.csv` and `symmetry_transitions.csv`. One window shows both a raw-source / activation-source split and a non-trivial membership change.

**Timeline `rotation_to_reflection`, window 3** (times about 17.70–23.60 quarter-note beats; 7 notes, all pitched).

1. **Inspect one window.** Symmetry state → timeline `rotation_to_reflection` → window `3`. The line sits on window 3. Scores in that row: `S_rotation` about 0.429, `S_reflection` about 0.571, `S_repetition` about 0.371, `S_transposition` and `S_inversion` both about 0.928. Current membership: `occupy_actives` empty, `transform_actives` `transposition,inversion`, `dominant_g` transposition. Raw route is chroma for both transposition and inversion (`transposition_k` 3, `inversion_axis` 11, confidence about 0.928). Policy B activation source is `melody` for both, with activation fit about 0.857. The reading says those raw-best parameters are not the active supported parameters. All five symmetry groups are support-eligible. For transposition and inversion, only the melody measurement route is eligible; the chroma route fails its occupied-pitch-class requirement. Policy B therefore uses the supported melody fit for activation. Rotation and reflection are support-eligible but inactive because their scores stay below 0.70.
2. **Trace the transition.** Transitions (same timeline and window; the selector is synced). Step 11 at window 3: occupy establishment `lost`, membership change `contracted` (prior `rotation,reflection`, current empty, lost `rotation,reflection`). Continuation establishment `remains_established`, membership change `partial_reconfiguration` (prior `repetition,inversion`, current `transposition,inversion`, kept `inversion`, lost `repetition`, gained `transposition`). The legacy strip at that window is `transition_type` `transform` (`repetition` → `transposition`), labeled compatibility. Window 0 of the same timeline is the first-observation case: occupy `initial`, continuation `unobserved`, kept/lost/gained empty.
3. **Compare songs.** Across songs. Leave the default pair (`rhythmic_rotational_symmetry` × `pitch_transpositional_symmetry`) and read N, Pearson *r*, and Spearman rho. Then set X to `R_b` and Y to `R_s`. The algebraic-identity warning appears (`R_b = 1 - R_s`). That pair is not a finding. Popularity stays on the legacy Popularity analysis tab.

A second stored contrast, if there is time: `transform_then_repeat` window 3 has continuation membership change `partial_reconfiguration`, and there the raw transposition source matches the activation source (`melody`). Window 3 of `rotation_to_reflection` is the one to use when the question is about a mismatch.

## Researcher-use demo

Run this after the `rotation_to_reflection` demo. That committed example stays the Policy B / Step 11 teaching case.

1. Switch **Data source** to **Uploaded MIDI** and upload `samples/symmetric.mid`.
2. On **Symmetry state**, read the file context and a selected window’s five scores, actives, support, and raw-best parameter warning.
3. On **Transitions**, keep that window and read the Step 11 occupy and continuation rows. Leave `transition_type` under **Legacy / compatibility**.
4. On **Across songs**, show the uploaded point on the corpus scatter and the summary card. Read N, *r*, and rho and say they are still the corpus. Then set X to `R_b` and Y to `R_s` and read the algebraic-identity warning.
5. Download the states and transitions tables.

## noUiSlider

`filter = "top"` on a numeric or integer column calls jQuery `noUiSlider`. In this DataTables build that plugin is not a function (`TypeError: $x.noUiSlider is not a function` at `datatables.js:645`). The Step 11 table and the legacy transition table already show their columns as text, so their filters do not call the slider. A console trace while opening each tab showed the remaining exceptions on four outputs, one per tab:

| Tab | Output | Fix |
| --- | --- | --- |
| Validation | `multimidi_table` | removed `filter = "top"` |
| Legacy Part 1 → Popularity analysis | `corr_table` | removed `filter = "top"` |
| Legacy Part 1 → Windows | `window_table` | removed `filter = "top"` |
| Legacy Part 1 → Studies A–I | `study_B` | removed `filter = "top"` |

`bg_table` (Validation, transform-specific C/D/B) has the same numeric `filter = "top"` pattern. It did not initialize in the browser passes, so it did not throw, and its `filter = "top"` was removed as well so a later init cannot call `noUiSlider`. No other `filter = "top"` calls remain except the two Transitions tables, whose columns are text.

## S_transposition / S_inversion wording

Those scores are not “sequential T/I,” and Policy B activation is not “confidence ≥ 0.5.” The UI now says they compare a melodic candidate and a chroma candidate. The raw score keeps the stronger numerical fit. Policy B activates the strongest candidate with sufficient source-specific support. Melodic support, from `_transform_support` in `symmetry_state.py`, requires alignment length at least 3, confidence at least 0.50, and at least two exact matches (`n * confidence`). Chroma support requires pitched chroma energy in both windows and at least three occupied pitch classes in each. The Scores tab still describes the ordered top-voice method and that melodic confidence requirement on its own. `transposition_k` and `inversion_axis` stay the raw-best parameters.
