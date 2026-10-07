# Shiny module audit

Follow-up UI for this audit is in `docs/MIDTERM_SHINY_READINESS.md` (this file stays the pre-change audit).

Audit of the current R Shiny app against the three conceptual modules. Sources read for this note: `shiny/app.R`, `shiny/R/load_data.R`, `shiny/R/state_panels.R`, `shiny/R/panels.R`, `shiny/R/context_panels.R`, `shiny/R/catalog.R`, `shiny/README.md`, and the headers of the CSVs those loaders read. The app is still R. This note does not propose a Python port or a redesign.

A cell says **implemented now** only when a control or a column is on a current tab. A CSV column that is loaded and then dropped before display is **partial**.

## How the app is organized today

`shiny/app.R` builds one `page_navbar`. There is no Module 1 / 2 / 3 navigation.

| Current tab | Menu | Role in the current app |
| --- | --- | --- |
| Overview | Primary | Teaching copy for occupy vs continuation, plus verdict counts |
| Symmetry state | Primary | `S_t` lines and active-set tiles for one committed timeline |
| Transitions | Primary | Legacy `transition_type`, per-group `B_g`, recovery columns |
| Validation | Primary | KEEP / DROP cards and fixed check tables |
| Algorithms | Primary | Prose catalog of the scorers. No plot from data |
| Scores | Primary | Prose catalog of the 15 keys and sequential scores 16–17 |
| Data / popularity | Legacy Part 1 | Sample size and popularity-field definitions |
| Popularity analysis | Legacy Part 1 | Interactive score × popularity scatter, heatmap, OLS |
| Windows (generic `B_t`) | Legacy Part 1 | Filterable production window table |
| Studies A–I | Legacy Part 1 | Saved descriptive, correlation, genre, PCA, and uncertainty tables |

Data loading (`shiny/R/load_data.R`):

- No `fileInput`, no upload handler, and no `shinyjs` upload. A search of `shiny/**/*.R` finds neither `fileInput` nor an upload endpoint.
- `find_validation_dir` prefers `analysis/validation/` (from the `shiny/` working directory, `../analysis/validation`), then `shiny/data/validation`.
- `find_data_dir` prefers `analysis/popularity/` when `correlations.csv` and `joined.csv` are both there.
- `load_studies` reads A, B, D, F, G, I, H, `summary.json`, and `FINDINGS.md`. It does not read `E_coords.csv`, `C_nonlinear.json`, `tracks.csv`, or `songs.csv`.
- Windows prefer `analysis/features/windows.csv` (29748 rows in the current tree). `shiny/data/windows_sample.csv` (2000 rows) is the fallback.

## Explicit answers

| Question | Answer |
| --- | --- |
| Is user MIDI upload implemented? | **No.** The app never reads a `.mid` file. Timelines are the `song_id` values already stored in `symmetry_states.csv` (13 ids). |
| Is compatible summary-table upload implemented? | **No.** There is no control that accepts a user CSV. The popularity and studies tabs read the committed joins only. |
| Can a user choose a local window? | **No dedicated control.** The user chooses an example timeline (`selectInput("timeline_id")` / `timeline_id_t`). Every window of that timeline is plotted. The transition DT has a column filter, so `window_index` can be typed there. The state parameter DT does not enable `filter`. There is no start/end time input and no single-window selector. |
| Can a user select symmetry type or threshold? | **No.** The `S_t` plot always draws `S_rotation`, `S_reflection`, `S_repetition`, `S_transposition`, and `S_inversion`. Thresholds are a caption: `ACTIVE_MIN=0.70`, `WEAK_DROP=0.12`, `BROKEN_MAX=0.45`, `AMBIGUITY_GAP=0.10`. Those values are whatever was used when the CSV was written. `BROKEN_MAX` is unused by the classifier (`src/midi_symmetry/thresholds.py`). |
| Does Module 1 expose transformation parameters? | **Partly, and only the raw-best ones.** The parameter table shows `transposition_k`, `transposition_confidence`, `inversion_axis`, `inversion_confidence`, and the periodicity-lag fields. Those `k` and axis values are the raw-best parameters (`source_transposition` / `source_inversion`). They are the parameter of the active supported transformation only when that raw source equals `transposition_activation_source` or `inversion_activation_source`. The table does not show `rotation_offset`, `reflection_axis`, either raw source, either activation source, or any `*_support_*` column. Those columns are in `symmetry_states.csv` (115 columns) and are loaded. |
| Does Module 2 expose the Step 11 fields, or only legacy `transition_type`? | **Only the legacy word on screen.** The Transitions plot maps `transition_type`. The transition DT’s `keep` vector is `window_index`, `transition_type`, `from_g`, `to_g`, `prior_actives`, `current_actives`, a few parameters, `B_repetition`, `B_transposition`, `B_inversion`, `B_max`, `B_argmax`, and the legacy recovery flags. It does not include `occupy_establishment_change`, `occupy_membership_change`, `continuation_establishment_change`, `continuation_membership_change`, or the score-delta columns. Those fields are in `symmetry_transitions.csv` (69 columns) and are loaded, then omitted. The Symmetry state tab does show occupy versus continuation *membership* (`occupy_actives`, `transform_actives`). Membership of the current window is not the Step 11 change label. |
| Is Module 3 general across-song EDA, or mainly popularity analysis? | **Mainly popularity analysis, plus static study tables.** The only interactive scatter is a selected score against a selected popularity field (`song_hotttnesss`, `play_count`, `log_play_count`, `artist_hotttnesss`, `artist_familiarity`), with an OLS smooth. Studies A–I are precomputed tables. There is no control that picks an arbitrary structural feature as `x` and another as `y`. |
| Are genre filters actually available? | **No.** Nothing in the UI is a genre `selectInput` or `checkboxGroupInput`. `D_genre.csv` is rendered as a five-row Kruskal–Wallis table (metrics `R_s`, `P_s`, `contextual_breaking_mean`, `song_hotttnesss`, `artist_hotttnesss`). Per-song `genre` exists on `analysis/features/songs.csv` (762 of 2481 labeled) and on `analysis/studies/E_coords.csv`, and neither file is loaded for a filter. `analysis/popularity/joined.csv` has no `genre` column. |
| Which tabs group under Modules 1, 2, and 3? | **Module 1:** Symmetry state, with Algorithms and Scores as catalogs and the Validation pitch-sequence card as a fixed check. **Module 2:** Transitions, plus the Symmetry state active-set plot and the Overview occupy/continuation copy. **Module 3:** the Legacy Part 1 menu. Validation and Overview are framing, not explorers. The Windows tab is a corpus table of production `B_t`, not an `S_t` explorer and not a relationship plot. |

## Module 1 — Local Symmetry Explorer

Question the module is supposed to answer: what mathematical structure is present here?

| | |
| --- | --- |
| MODULE NAME | Local Symmetry Explorer |
| QUESTION | What mathematical structure is present in this passage? |
| INPUT | Intended: a MIDI or example song, a passage or window, a symmetry type, and a minimum active score. Actual inputs: one `song_id` from the 13 committed timelines. Symmetry type and threshold are fixed. The passage is the whole 8-window timeline. |
| PROCESS | Filter `symmetry_states.csv` to that `song_id`. Plot five `S_t` series. Tile `occupy_actives` and `transform_actives`. Show a column subset of the state row. No Python call and no rescoring. |
| OUTPUT | Intended: local rhythm and melody representation, symmetry scores, the transformation parameter, support, and a short interpretation. Actual: the five scores, the active-set tiles, dominant `g`, ambiguity, raw-best `transposition_k` and `inversion_axis`, their raw-route confidences, and periodicity lag. Interpretation is static prose in the tab and in `example_timelines/<id>.md`, not a generated sentence about the selected window. |
| CURRENT SHINY TAB(S) | **Symmetry state** (the explorer). **Algorithms** and **Scores** explain the objects and do not compute them. **Validation** shows the fixed sequential-vs-distributional check (`pitch_sequence_validation.csv`), not a chosen passage. |
| CURRENT DATA TABLE(S) | `symmetry_states.csv` (loaded in full). Timeline markdown under `example_timelines/`. The production `windows.csv` is not this module. |
| IMPLEMENTED NOW? | **Partial.** Example-timeline local `S_t` is implemented. The intended controls are not. |
| MISSING / PARTIAL ITEMS | User MIDI upload. A window or time-range control. A symmetry-type selector. A threshold control (do not add one that recomputes actives; the CSV is already thresholded). `rotation_offset`, `reflection_axis`, `source_transposition`, `transposition_activation_source`, `source_inversion`, `inversion_activation_source`, and the support flags and reasons are in the loaded table and hidden. Without the source pair, the visible `k` and axis cannot be checked against the active supported route. Beat-class and pitch-class histograms are not drawn; only scalar scores are. `S_ioi_palindrome`, `S_pc_transposition_distribution`, `S_pc_inversion_distribution`, and `S_rhythm_repeat` are in the CSV and not in the line plot. |
| MINIMAL CHANGE NEEDED BEFORE MIDTERM | Keep the committed timelines. Add a `window_index` selector that draws a vertical line on the existing `S_t` plot and filters the existing parameter DT. Add the already-loaded columns `rotation_offset`, `reflection_axis`, `source_transposition`, `transposition_activation_source`, `source_inversion`, `inversion_activation_source`, and the five `*_support_eligible` columns to that DT. Label `transposition_k` and `inversion_axis` as raw-best parameters, and as the active supported parameter only when the two source fields match. Do not add MIDI upload, and do not add a live threshold slider. |

## Module 2 — Symmetry Dynamics Explorer

Question the module is supposed to answer: how does structure evolve through the song?

| | |
| --- | --- |
| MODULE NAME | Symmetry Dynamics Explorer |
| QUESTION | How do occupy and continuation change from window to window? |
| INPUT | Intended: a MIDI or example song, a time range, symmetry types, and a threshold. Actual input: the same 13 timeline ids, synced between this tab and Symmetry state. No time range, no type filter, no threshold. |
| PROCESS | Filter `symmetry_transitions.csv` and the matching state rows. Color a strip by `transition_type`. Plot `B_rotation`, `B_reflection`, `B_repetition`, `B_transposition`, `B_inversion` from the state row. Show the legacy transition columns. |
| OUTPUT | Intended: an active-symmetry timeline, occupy versus continuation, membership changes, score deltas, and persistence or recovery where useful. Actual: the `S_t` timeline and occupy/continuation tiles live on Symmetry state. This tab shows the legacy type strip, `B_g` curves, a committed PNG, the synthetic oracle, periodicity and generic-change tables, and a DT of legacy transition fields including `state_persistence`, `material_recovered`, `temporary_break`, `regime_change`, and `break_duration`. Score deltas and establishment/membership labels are not displayed. |
| CURRENT SHINY TAB(S) | **Transitions** (the dynamics tab). **Symmetry state** for the score timeline and the occupy versus continuation tiles. **Overview** for the definitions of the legacy type words. |
| CURRENT DATA TABLE(S) | `symmetry_transitions.csv`, `symmetry_states.csv` (the `B_*` and active-set columns), `state_transition_synthetics.csv`, `periodicity_analysis.csv`, `state_vs_generic_change.csv`, plus `example_timelines/*.png` and `.md`. |
| IMPLEMENTED NOW? | **Partial.** Legacy dynamics on the 13 timelines are implemented. Step 11 is in the CSV only. |
| MISSING / PARTIAL ITEMS | The UI does not show `occupy_establishment_change`, `occupy_membership_change`, `continuation_establishment_change`, `continuation_membership_change`, kept/lost/gained lists, or `occupy_*_score_delta` / `continuation_*_score_delta`. The tab header already says the type strip is “Legacy / compatibility: combined transition_type (not Step 11 factors).” Persistence and recovery are shown, and they still follow `transition_type`. No user time range. |
| MINIMAL CHANGE NEEDED BEFORE MIDTERM | Add the Step 11 columns already present on `analysis$validation$transitions` to `output$trans_table`, and add one label strip (or a two-row DT) for occupy versus continuation establishment/membership. Do not recompute transitions and do not change what `transition_type` means. Leave recovery and regime columns labeled as legacy. |

The Symmetry state active-set plot is the closest current picture of “occupy versus continuation through time.” It expands `occupy_actives` and `transform_actives` (`shiny/app.R`, `output$state_active_plot`). If those columns are empty it falls back to `active_groups`. That plot is membership, not a delta.

## Module 3 — Across-Song Relationship Explorer

Question the module is supposed to answer: what patterns and relationships appear across many songs?

| | |
| --- | --- |
| MODULE NAME | Across-Song Relationship Explorer |
| QUESTION | How are song-level structural summaries distributed, and how do they relate to each other and to the comparison variables that were actually joined? |
| INPUT | Intended: a prepared summary table or a compatible upload, a structural feature, a comparison variable, and optional filters. Actual input: the committed 2481-row join. The user may pick one of 15 score keys and one of five popularity fields, and may switch the unit from MSD track to MIDI row. The track unit averages sibling MIDIs (`load_analysis`). In this sample the join has one MIDI per track. `checkboxInput("fdr_only")` filters the correlation table. There is no genre filter and no file upload. |
| PROCESS | `paired_points` keeps finite score and popularity pairs with popularity `>= 0`. The server reports Pearson, Spearman, Bonferroni, BH-FDR, OLS, and partial correlation given year from `correlations.csv`. Studies tabs render precomputed CSVs. They do not refit. |
| OUTPUT | Intended: distributions, a scatter or correlation, a group comparison where the data allow it, and a regression where appropriate. Actual: an interactive popularity scatter and heatmap; Studies A (quartiles), B (popularity correlations), D (Kruskal–Wallis, five rows), F (PCA loadings), I (bootstrap intervals); G is loaded (`G_clusters.csv`) but has no `renderDT` output. Saved PNGs for E, F, and H are served if `www/studies` exists. |
| CURRENT SHINY TAB(S) | **Popularity analysis** and **Data / popularity** are the interactive Module 3. **Studies A–I** are the static structural and genre tables. **Windows (generic `B_t`)** is a long window table (rhythm/pitch necklace symmetry and production `contextual_breaking`), grouped here only as corpus data, not as a relationship explorer. |
| CURRENT DATA TABLE(S) | `analysis/popularity/joined.csv`, `correlations.csv`, optional `correlations_midi.csv`, `summary.json`. Studies: `A_descriptive.csv`, `B_correlations.csv`, `D_genre.csv`, `F_pca_loadings.csv`, `G_clusters.csv`, `I_uncertainty.csv`. Windows: `analysis/features/windows.csv` when present. Not loaded: `songs.csv`, `E_coords.csv`, `feature_correlations.csv`. |
| IMPLEMENTED NOW? | **Partial, and the interactive half is popularity.** Distributions and a genre test exist as saved tables. A general structural scatter does not. |
| MISSING / PARTIAL ITEMS | No summary-table upload. No picker for two structural features. No genre filter. `feature_correlations.csv` (score–score Pearson/Spearman, with an algebraic-identity flag) is not loaded. `E_coords.csv` (per-song `genre`) is not loaded. `G_clusters.csv` is loaded and not shown. Popularity results are real and small; they are not a structural finding. `R_s` / `P_s` on the studies tabs are the compatibility aggregates the Overview calls DROP / COMPAT. Several genre cells in `D_genre.csv` have size under 10 (Blues 4, Reggae 5, Folk 7, World 8, New Age 8). |
| MINIMAL CHANGE NEEDED BEFORE MIDTERM | Do not build an uploader. The smallest structural view is one scatter of two columns already on `analysis$joined` (the 15 scores), with the algebraic pairs called out in the caption (`rhythmic_symmetry_breaking` is `1 - overall_rhythmic_symmetry`, and the same for pitch). If a genre color is added, load `analysis/studies/E_coords.csv` and treat blank genre as unlabeled (762 labeled). Do not add a genre control that hides the unlabeled majority. Quoting Studies A, B, and D in the talk is enough if that scatter is not built; call the tab popularity analysis when that is what is on screen. |

## Tab grouping for the presentation

Use the current names. Do not retitle the app in the talk.

**Module 1 — local structure**

- Symmetry state: the only local explorer.
- Algorithms, Scores: definitions to point at while the plot is up.
- Validation, pitch-sequence card: evidence that the distributional pitch score and the sequential score are different objects. It is not a user-selected passage.

**Module 2 — dynamics**

- Transitions: legacy type, `B_g`, persistence and recovery.
- Symmetry state: the `S_t` lines and the occupy/continuation tiles over `window_index`.
- Overview: the six legacy type words and the statement that `B_g,t` is not a section detector.

**Module 3 — across songs**

- Data / popularity: what N is, and which popularity fields are missing.
- Popularity analysis: the only interactive relationship plot.
- Studies A–I: distributions, saved correlations, the genre Kruskal–Wallis table, PCA loadings.
- Windows: production window rows for the extracted sample. Useful as a data slide. Not Module 1 and not a scatter.

**Framing, not a module**

- Overview verdict chips and Validation KEEP / DROP cards. They constrain what the other tabs are allowed to claim.

## Presentation claims that are safe right now

These match the running app and the committed tables.

- The app is an R Shiny reader of committed CSVs. It does not download LMD and it does not score a file the user drops in.
- A timeline control offers 13 committed ids: 10 synthetic cases and 3 real MIDI ids, 8 windows each (104 state rows, 104 transition rows).
- For a selected id, the app plots within-window `S_rotation` and `S_reflection` against continuation `S_repetition`, `S_transposition`, and `S_inversion`, and it tiles `occupy_actives` against `transform_actives`.
- The parameter table shows raw-best `transposition_k` and `inversion_axis`, their raw-route confidences, and periodicity lag for that timeline. It does not show whether that route is the Policy B activation source.
- Thresholds on the Symmetry state tab are the documented constants (`ACTIVE_MIN` 0.70, `WEAK_DROP` 0.12, `AMBIGUITY_GAP` 0.10). The user cannot move them.
- The Transitions tab shows legacy `transition_type` (`preservation`, `weakening`, `breaking`, `transform`, `new_established`, `unestablished`), per-group `B_g`, and legacy persistence, material-recovery, temporary-break, and regime columns. The tab copy already calls `transition_type` a compatibility label.
- `B_g,t` is described in the app as an expected established group failing to continue, not as a chorus detector. Production mean-of-priors `B_t` is isolated on the legacy Windows tab.
- The popularity tabs are a corpus study of the 15 production scores against Echo Nest and Taste Profile fields on the extracted sample (2481 MSD tracks in the bundled join). Track-level N, missingness, FDR, and OLS are what those tabs compute from `correlations.csv` and `joined.csv`.
- Studies A–I are exploratory descriptions of that same Part 1 sample. Genre appears only as the saved Kruskal–Wallis table, with the group sizes stored in `D_genre.csv`.
- `R_s` and `P_s` are labeled compatibility aggregates in the current UI. Sequential transposition and inversion are not inside those averages.
- The validation tab’s synthetic state check is the committed 23/23 count on the legacy case oracle. The app’s own findings excerpt says that oracle does not validate the full Step 11 factorized representation.

## Claims and features that should be described as planned or partial

- “The user uploads a MIDI and inspects a passage.” Planned. Not in the app.
- “The user uploads a compatible summary table.” Planned. Not in the app.
- “The user picks a window, a symmetry type, and a minimum score.” Partial at most: they pick a timeline. Type and threshold are fixed. A window filter exists only as an optional DT search on the transition table.
- “Module 1 shows the parameter of the active supported transformation, and the support.” Partial. The tab shows raw-best `transposition_k` and `inversion_axis`. Those equal the active supported parameter only when `source_transposition` equals `transposition_activation_source` (and the same for inversion). The raw source, the activation source, rotation offset, reflection axis, and the support flags are stored and not shown.
- “Module 2 shows the new factorized Step 11 fields.” The fields are in `symmetry_transitions.csv`. The tab shows `transition_type`. Say “computed and stored; not on the Transitions tab yet.”
- “Occupy versus continuation through time” is fair for the Symmetry state tiles. It is not a claim that establishment change, membership change, and score deltas are on screen.
- “The app explores relationships across songs in general.” Partial. The interactive analysis is score versus popularity. Structural distributions are static tables.
- “Users can filter by genre.” Not true. A precomputed 14-group Kruskal–Wallis on about 760 labeled tracks is displayed. Most of the 2481 tracks have no tagtraum label. Small genres cannot carry a genre conclusion.
- “Symmetry predicts popularity” or any specific genre ranking. Do not add this. The committed study text is the limit of the claim, and that text treats the associations as exploratory and the earlier prefix correlation as a small-sample artifact.
- “Local `S_t` rates from the 13 timelines describe the 2481 songs.” The extracted song and window tables do not contain `S_t` or Step 11 columns.
- “The three real-MIDI timelines represent the 2481-song sample.” They do not. The current `analysis/validation` example timelines, including those three ids, were freshly rescored in Step 12 under current `main`. `docs/STEP_11_FACTORIZED_TRANSITIONS.md` is a historical Step 11 comparison and does not describe the freshness of the current validation CSVs. Three examples still cannot be generalized to 2481 songs.
- G clusters, score–score `feature_correlations.csv`, and per-song `E_coords.csv` genre coloring. The files exist. The app does not show the first as a widget and does not load the other two.
