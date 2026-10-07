# Midterm EDA plan

This note is the exploratory-data-analysis plan for the midterm report. It does not change measurements, thresholds, or the Shiny app. R Shiny stays the interface. Nothing here ports the app to Python or redesigns it.

The midterm shape is: state three hypotheses, work on data the repository has already generated, show the code that produced those tables, write the result, and connect that result to the three conceptual Shiny modules. Those modules keep the original proposal shape:

1. **Local symmetry inspection** — what mathematical structure is present in one passage.
2. **Symmetry dynamics through time** — how that structure changes along a song.
3. **Across-song relationship exploration** — what patterns show up when many songs are compared.

The report should follow the order below, then use the Shiny tabs only as the place those results are (or are not yet) visible. Feature claims that the current app does not implement are listed as partial in [`MIDTERM_SHINY_MODULE_AUDIT.md`](MIDTERM_SHINY_MODULE_AUDIT.md). The pipeline that builds the tables is [`MIDTERM_DERIVED_DATA_WALKTHROUGH.md`](MIDTERM_DERIVED_DATA_WALKTHROUGH.md).

## Proposed report and presentation order

1. **Dataset.** What was scored, at which observation level, and which columns actually exist.
2. **Derived-data generation.** Raw MIDI to notes, to rhythm and pitch representations, to windows, scores, support, active state, and factorized transitions. Show real code and say what each stage is for.
3. **EDA questions.** The three hypotheses below, each tied to one module.
4. **Results.** Tables and plots computed from the committed CSVs. Report the number that is in the file. Do not replace it with a new threshold or a new score.
5. **Module 1.** Local structure on one committed timeline.
6. **Module 2.** How occupy and continuation change along that timeline, including the Step 11 fields.
7. **Module 3.** Song-level distributions and relationships on the 2481-track sample, with popularity and genre kept inside the limits of the columns that exist.

## Dataset the report can use

Two different corpora are already on disk. They answer different questions. Do not treat a column from one as if it lived in the other.

### Song and window sample (across-song tables)

Written by `midi-symmetry extract` into `analysis/features/`. Sampling is recorded in `analysis/features/README.md` and `analysis/studies/FINDINGS.md`.

| Table | Rows | What one row is |
| --- | --- | --- |
| `analysis/features/songs.csv` | 2481 | One scored MIDI, one per MSD track |
| `analysis/features/windows.csv` | 29748 | One equal-time window of one of those MIDIs |
| `analysis/features/exclusions.csv` | 3268 | Unreadable MIDI, or an id that failed a genre or popularity join. The song stays in `songs.csv` unless the MIDI itself was unreadable |
| `analysis/studies/A_descriptive.csv` | 32 features | Mean, sd, and quartiles already computed on the track sample |
| `analysis/studies/B_correlations.csv` | 90 | Score × popularity-field correlations |
| `analysis/studies/D_genre.csv` | 5 | Kruskal–Wallis rows, not a song-level genre filter |
| `analysis/studies/E_coords.csv` | 2481 | `R_s`, `P_s`, `R_b`, `P_b`, and `genre` |
| `analysis/studies/F_pca_loadings.csv` | 3 | PCA loadings on a small set of song-level features |
| `analysis/studies/tracks.csv` | 2481 | Track aggregate used by the studies (here one MIDI per track, so it matches `songs.csv` plus `n_midis`) |
| `analysis/popularity/joined.csv` | 2481 | The 15 production scores plus popularity fields. No genre column |
| `analysis/popularity/correlations.csv` | 90 | The same pairs with FDR, Bonferroni, OLS, and partial correlation given year |
| `analysis/validation/feature_correlations.csv` | 253 | Pearson and Spearman between song-level feature pairs, `n=2481` |

Coverage already written in `analysis/studies/FINDINGS.md` (do not restate these as new discoveries):

- `song_hotttnesss`: 1306 of 2481 tracks.
- Taste Profile `play_count` / `log_play_count` / `n_listeners`: 951.
- `artist_hotttnesss`: 2481. `artist_familiarity`: 2480.
- tagtraum CD2 majority `genre`: 762 labeled. The other tracks are unlabeled, not dropped.

`songs.csv` does **not** contain `S_rotation`, `S_transposition`, `occupy_actives`, or any `occupy_*` / `continuation_*` transition field. `windows.csv` contains production necklace scores and mean-of-priors `contextual_breaking`. It does **not** contain the local `S_t` vector.

### Local state and transitions (Modules 1 and 2)

Written by the validation state prototype (`analyze_state_series` in `src/midi_symmetry/symmetry_state.py`) into:

| Table | Rows | Columns | What one row is |
| --- | --- | --- | --- |
| `analysis/validation/symmetry_states.csv` | 104 | 115 | One window of one example timeline |
| `analysis/validation/symmetry_transitions.csv` | 104 | 69 | The transition description of that same window |

There are 13 timelines and 8 windows each: the 10 synthetic `STATE_CASES` plus three real MIDI ids (`TRLLZRQ128F93309D3`, `TRLLLJH12903CC3D7C`, `TRLLTCK128F9307CEF`). Shiny bundles the same two CSVs under `shiny/data/validation/`. The app loads `analysis/validation/` first when that directory is present (`shiny/R/load_data.R`, `find_validation_dir`).

`symmetry_transitions.csv` already contains the Step 11 factorized columns (`occupy_establishment_change`, `occupy_membership_change`, `continuation_establishment_change`, `continuation_membership_change`, kept/lost/gained group lists, and per-group score deltas) **and** the legacy `transition_type`. The Shiny Transitions tab does not display the factorized columns. The EDA can still use them from the CSV.

The current `analysis/validation` example timelines, including the three real-MIDI ids, were freshly rescored in Step 12 under current `main`, after Steps 10 and 11. `docs/STEP_11_FACTORIZED_TRANSITIONS.md` is a historical Step 11 comparison. Do not use that memo to judge whether the current validation CSVs are fresh. The three real-MIDI rows are still only three examples. Do not generalize them to the 2481-song sample.

### What Shiny actually loads

From `shiny/R/load_data.R` and `shiny/app.R`:

- Validation: `symmetry_states.csv`, `symmetry_transitions.csv`, synthetics, periodicity, multi-MIDI reliability, state-vs-generic change, transformation breaking, pitch-sequence checks, verdicts, timeline markdown.
- Legacy: `correlations.csv`, `joined.csv`, optional `correlations_midi.csv`, `summary.json`, `sample_context.json`.
- Studies: `A_descriptive.csv`, `B_correlations.csv`, `D_genre.csv`, `F_pca_loadings.csv`, `G_clusters.csv`, `I_uncertainty.csv`, `H_events.json`, `summary.json`, `FINDINGS.md`. It does **not** load `E_coords.csv`, `tracks.csv`, or `songs.csv`.
- Windows: `analysis/features/windows.csv` when the app is launched from `shiny/` (the `../analysis/features/windows.csv` candidate). The 2000-row `shiny/data/windows_sample.csv` is only the fallback.

There is no `fileInput` in the Shiny sources. The app does not upload a MIDI file or a summary table.

## Observation levels

Use these names in the report so a song-level mean is not described as a local symmetry.

| Level | Where it exists | Used by |
| --- | --- | --- |
| Note / event | In memory only, as `Note` inside `parse_midi`. No note-level CSV is committed under `analysis/` | The preprocessing that every later table depends on |
| Time window | `windows.csv` (production necklace + generic `B_t`); `symmetry_states.csv` and `symmetry_transitions.csv` (local `S_t` on 13 timelines) | Modules 1 and 2. The Windows tab is the production table, not `S_t` |
| MIDI / song summary | `songs.csv`, `joined.csv`, studies tables | Module 3 |

## Three hypotheses

Each question is a question about the data, answerable from tables that already exist. The result to report is a comparison that is in those tables, or a plot made from those columns without refitting a threshold. The headings below are the three questions. The lists under them are the columns and plots that can address them.

### Hypothesis 1 — Local symmetry structure varies across windows, and within-window occupation does not necessarily identify how the previous passage continues (Module 1)

**Question.** Local symmetry structure varies across windows, and within-window occupation does not necessarily identify how the previous passage continues.

**Why this question.** It is the Module 1 data question (“what mathematical structure is present here?”) on windows the app already shows, without pretending the user can upload a MIDI file or drag a time range.

**Dataset.** `analysis/validation/symmetry_states.csv`. These rows were freshly rescored in Step 12. Compare windows within a timeline, and compare `preservation_aaaa` with `transform_sequence`. Optionally include one real id, `TRLLLJH12903CC3D7C`, as one of the three real examples only.

**Variables.**

- Identity and time: `song_id`, `window_index`, `start_time`, `end_time`, `n_notes`, `n_pitched`, `n_distinct_onsets`.
- Occupy scores and raw necklace parameters: `S_rotation`, `S_reflection`, `rotation_offset`, `reflection_axis`.
- Continuation scores: `S_repetition`, `S_transposition`, `S_inversion`.
- Raw-best continuation parameters and the route that produced them: `transposition_k`, `transposition_confidence`, `source_transposition`, `inversion_axis`, `inversion_confidence`, `source_inversion`.
- Policy B activation route, which can differ: `transposition_activation_fit`, `transposition_activation_source`, `inversion_activation_fit`, `inversion_activation_source`.
- Support: `rotation_support_eligible`, `reflection_support_eligible`, `repetition_support_eligible`, `transposition_support_eligible`, `inversion_support_eligible`, and the matching `*_support_reason` columns.
- Active state already computed at `ACTIVE_MIN = 0.70`: `occupy_actives`, `transform_actives`, `active_groups`, `dominant_g`, `n_active`, `ambiguous`, `competitor_g`.

Do not re-threshold these flags. The CSV is the result of the current code.

`transposition_k` and `inversion_axis` are the raw-best transformation parameters. They describe the active supported transformation only when `source_transposition == transposition_activation_source` (and the same for inversion). Under Policy B, `_support_first_candidate` picks the best *supported* source, so `transposition_activation_source` can be the other route, or `"none"`, while `transposition_k` still belongs to `source_transposition`. Do not read the stored `k` or axis as the parameter of the active supported transformation when those two source fields differ. The same split holds for `inversion_axis`, `source_inversion`, and `inversion_activation_source`.

**Analysis / plot.**

- A line plot of `S_rotation`, `S_reflection`, `S_repetition`, `S_transposition`, and `S_inversion` against `window_index`, one panel per timeline. That is the same split the Symmetry state tab draws. Variation of these five scores across `window_index` is the first half of the question.
- A small table for the same windows: `occupy_actives`, `transform_actives`, the raw-best parameters (`rotation_offset`, `reflection_axis`, `transposition_k`, `inversion_axis`), `source_transposition`, `transposition_activation_source`, `source_inversion`, `inversion_activation_source`, and the support flags. Call `k` or the inversion axis the active supported parameter only on rows where the raw source equals the activation source.

**What would answer it.** Occupation stays high on both `preservation_aaaa` and `transform_sequence` (`S_rotation` near 1, occupy actives `rotation,reflection`). Continuation does not: later windows of `preservation_aaaa` list repetition among `transform_actives`, and later windows of `transform_sequence` list transposition. If occupy can stay saturated while the continuation set changes, within-window occupation does not identify how the previous passage continues. That is a fact about these windows, not a check that a function returns its own input.

**What can be concluded.** Across these committed windows, local scores and active sets are not constant, and a high `S_rotation` does not name the continuation. `source_transposition = "melody"` means the raw comparison preferred the ordered top-voice alignment; `"chroma"` means it preferred the pitch-class histogram rotation. That label matches the route Policy B activated only when it equals `transposition_activation_source`. The Symmetry state tab already shows the five scores, `transposition_k`, and `inversion_axis`. It does not show `rotation_offset`, `reflection_axis`, either source field, the activation source, or the support columns, even though they are in the CSV. A `k` on that tab is the raw-best parameter.

**What cannot be concluded.** That the same split holds for the 2481 extracted songs (`songs.csv` has no `S_*` columns). That a listener hears the active label. That the user can point the app at an arbitrary MIDI or an arbitrary bar: the app only offers the 13 committed `song_id` values, and it does not offer a window picker or a threshold slider. That every displayed `transposition_k` is the parameter of the supported active transposition. Support eligibility is a gate on whether a score may become active. It is not independent evidence that the passage is musically a sequence. The three real-MIDI timelines are three examples from the Step 12 rescore, not a sample of the 2481 songs.

### Hypothesis 2 — Changes in occupation and continuation need not occur at the same time, so a single combined transition label can hide different temporal behaviors (Module 2)

**Question.** Changes in occupation and continuation need not occur at the same time, so a single combined transition label can hide different temporal behaviors.

**Why this question.** Module 2 asks how structure evolves through a song. The current transition table stores occupy change and continuation change separately, and it also stores one combined `transition_type`. The app plots only that combined word.

**Dataset.** `analysis/validation/symmetry_transitions.csv`, joined to `symmetry_states.csv` on `song_id` and `window_index`. Both files are the Step 12 rescore. Read the patterns from these CSVs. Do not treat `docs/STEP_11_FACTORIZED_TRANSITIONS.md` as a description of whether this file is current. Useful timelines in the current CSV: `rotation_to_reflection` and `break_aaab`. Use the other synthetic cases as further windows in the same 13-timeline set, not as a new corpus.

**Variables.**

- Factorized occupy block: `occupy_observed`, `occupy_establishment_change`, `occupy_membership_change`, `occupy_prior_groups`, `occupy_current_groups`, `occupy_kept_groups`, `occupy_lost_groups`, `occupy_gained_groups`, `occupy_rotation_score_delta`, `occupy_reflection_score_delta`.
- Factorized continuation block: `continuation_observed`, `continuation_establishment_change`, `continuation_membership_change`, `continuation_prior_groups`, `continuation_current_groups`, `continuation_kept_groups`, `continuation_lost_groups`, `continuation_gained_groups`, `continuation_repetition_score_delta`, `continuation_transposition_score_delta`, `continuation_inversion_score_delta`.
- Legacy projection, which the Transitions tab does show: `transition_type`, `from_g`, `to_g`, `prior_actives`, `current_actives`.
- Legacy diagnostics that still depend on `transition_type`: `state_persistence`, `material_recovered`, `temporary_break`, `regime_change`, `break_duration`, `recovery_time`.
- Context from the state row: `occupy_actives`, `transform_actives`, and `B_rotation`, `B_reflection`, `B_repetition`, `B_transposition`, `B_inversion`.

**Analysis / plot.**

- For each selected timeline, a table of `window_index`, the two establishment/membership pairs, the score deltas, and `transition_type`.
- A count of windows where the occupy membership change is not `"none"` while the continuation membership change is `"none"`, and the reverse. Window `t0` is occupy `initial` and continuation `unobserved`. Continuation deltas are null at `t0` and `t1`. Do not treat those nulls as zero change.
- The existing Shiny tiles of `occupy_actives` versus `transform_actives` are the picture of membership. The factorized labels are the picture of *how the set changed*. They are not the same plot.

**What would answer it.** A window whose occupy establishment or membership changes while continuation does not, or the reverse, answers the timing half. In the current `rotation_to_reflection` rows, occupy membership moves (`lost` / `contracted`, `newly_established` / `expanded`) on windows whose continuation membership is `partial_reconfiguration` or `none`. In the current `break_aaab` rows, continuation membership contracts and then expands while occupy membership stays `"none"`. On those windows the single `transition_type` is still one word (`transform`, `new_established`, or `breaking`). If one label covers two different block behaviors, the combined label hides a temporal difference that the separate columns show.

**What can be concluded.** On these 13 timelines, occupy change and continuation change are not the same series, and `transition_type` does not preserve that split. `transition_type` remains a continuation-first label with a narrow occupy override (`symmetry_state._build_transitions`). Persistence, recovery, and regime flags are still defined from that legacy word. `B_g` is “an expected established group failed to continue.” It is not a section boundary. The validation write-up already treats boundary F1 for production `B_t` as a dropped claim.

**What cannot be concluded.** A rate of breaking or transformation in the 2481-song sample. Those songs have no factorized transition rows. A claim that `transition_type` equals the occupy block or the continuation block. A claim that the three real-MIDI examples stand in for that sample: they were rescored in Step 12, and they are still three files. A claim that the Transitions tab already exposes the separate fields: the rendered table’s columns are `transition_type`, `from_g`, `to_g`, parameters, a subset of `B_*`, and the legacy recovery flags (`shiny/app.R`, `output$trans_table`).

### Hypothesis 3 — Across songs, rhythmic and pitch structural summaries have distinct distributions and relationships, while observed associations with available popularity variables are weak and exploratory (Module 3)

**Question.** Across songs, rhythmic and pitch structural summaries have distinct distributions and relationships, while observed associations with available popularity variables are weak and exploratory.

**Why this question.** Module 3 asks what patterns appear across many songs: distributions, a scatter or correlation, and a group comparison or regression only where the columns support it. This question uses the extracted sample. It does not treat the local `S_t` timelines as a 2481-song panel, and it does not replace the committed popularity correlations with a stronger claim.

**Datasets and variables.**

- Distributions: `analysis/studies/A_descriptive.csv`, columns `feature`, `n`, `mean`, `std`, `min`, `p25`, `median`, `p75`, `max`. Features that match the question include `rhythmic_rotational_symmetry`, `rhythmic_reflection_symmetry`, `ioi_palindrome_symmetry`, `pitch_transpositional_symmetry`, `pitch_inversion_symmetry`, `sequential_contour_symmetry`, `R_s`, `P_s`, and `contextual_breaking_mean`. The same columns are on `analysis/features/songs.csv` if a histogram is drawn from the raw rows.
- Scatter / correlation among structural features: `analysis/validation/feature_correlations.csv`, columns `a`, `b`, `n`, `pearson`, `spearman`, `class`, `algebraic_identity`. Use pairs whose `algebraic_identity` is false. In particular, compare a rhythm component with a pitch component. Skip pairs such as `R_b` with `R_s`: `R_b = 1 - R_s` by construction (`SCHEMA.md`).
- Popularity association, already computed: `analysis/popularity/correlations.csv` (or `analysis/studies/B_correlations.csv`). Variables: `popularity_field`, `metric`, `n`, `pearson_r`, `pearson_p_fdr`, `spearman_rho`, `ols_slope`, `ols_r2`, `partial_r_given_year`. Fields present: `song_hotttnesss`, `play_count`, `log_play_count`, `artist_hotttnesss`, `artist_familiarity`.
- Optional group comparison, already computed and limited: `analysis/studies/D_genre.csv` (`H`, `n_groups`, `N`, `groups`, `sizes`, `metric`, `n_labeled`) and the `genre` column of `analysis/studies/E_coords.csv`. Metrics in `D_genre.csv` are `R_s`, `P_s`, `contextual_breaking_mean`, `song_hotttnesss`, and `artist_hotttnesss`.

**Analysis / plot.**

- Histograms or the committed quartile table for the rhythm components and the pitch components.
- One scatter of two non-algebraic song-level scores (for example rotational rhythm against distributional pitch transposition), with the Pearson value copied from `feature_correlations.csv`.
- The popularity heatmap the app already draws, reported with N and FDR, not as a second structural result.
- If a regression is shown, use the OLS columns already in `correlations.csv` (`popularity ~ score`) and say what they are. Do not fit a new model that treats genre or hotttnesss as an outcome the project is optimizing.
- If the genre Kruskal–Wallis table is shown, print `N`, the group sizes, and the metric name from `D_genre.csv`.

**What would answer it.** Distinct distributions are the spread and center in `A_descriptive.csv`: rhythm components and pitch components do not share one profile (rotational rhythm sits high; sequential contour sits low). A relationship is a non-identity pair in `feature_correlations.csv`. Pairs with `algebraic_identity` true, such as `R_b` with `R_s`, are the same measurement written twice and do not answer the question. The popularity half is the committed study text, quoted rather than recomputed into a stronger claim: the strongest `|r|` versus `song_hotttnesss` in `analysis/studies/FINDINGS.md` is `contextual_breaking_max` at about −0.051 (N=1306, FDR not small). Song-level listening associations in that file are similarly small. Artist-level familiarity versus `contextual_breaking_mean` is the strongest committed `|r|` among symmetry features (about −0.086, N=2480) and is still an artist-level field. Those associations are weak and exploratory.

**What can be concluded.** On this stratified LMD-matched sample (seed `20260914`, 2481 readable tracks, one MIDI per track), song-level symmetry summaries have the distributions in `A_descriptive.csv`. Associations with Echo Nest buzz and Taste Profile plays are the correlations already stored, on the rows where those fields are non-missing. `R_s` and `P_s` are compatibility averages. `R_s` is not a balanced rhythm summary (the validation notes describe it as IOI-dominated). A genre test exists only for the 760 labeled rows in `D_genre.csv`, and several genres have fewer than 10 tracks.

**What cannot be concluded.** That symmetry predicts popularity. That genre explains symmetry. The app has no genre filter; `D_genre.csv` is a five-row summary, and `joined.csv` has no `genre` column. That local occupy/continuation dynamics from Hypothesis 2 occur at the same rates in this sample. That `windows.csv` `rhythm_symmetry` is `S_rotation`: the production window score is the mean of beat-class rotation and reflection only (`windows.window_rhythm_symmetry`). That the Shiny app is a general across-song explorer: the interactive scatter is score versus a popularity field (`shiny/app.R`, Popularity analysis).

## How the three results connect to Shiny

| Hypothesis | Show in the report from the CSV | What the current app already shows | What to call planned |
| --- | --- | --- | --- |
| 1 | Score lines across windows; occupy actives versus continuation actives; raw-best `k` / axis beside activation source | Symmetry state tab: five `S_t` lines, active-set tiles, raw-best `transposition_k` and `inversion_axis` | MIDI upload, free window choice, symmetry-type picker, threshold slider, support columns, `rotation_offset` / `reflection_axis`, raw source versus activation source |
| 2 | Factorized occupy and continuation labels and score deltas | Transitions tab: `transition_type` strip, `B_g` lines, legacy recovery columns | Step 11 fields on that tab |
| 3 | Distributions, feature–feature correlation, the committed popularity and genre summaries with their N | Popularity analysis scatter and Studies A, B, D, F, I tables | A general feature-vs-feature explorer, a genre filter, summary-table upload |

The smallest app changes that would make those planned items true, without new scores, are in the module audit. The midterm can be given from the CSVs even if those UI edits are not made, as long as the talk does not describe the missing controls as present.

## Code the report should show

Show the excerpts in the derived-data walkthrough, in pipeline order, and say which hypothesis uses the output:

- `notes.parse_midi` — preprocessing, shared by every table.
- `rhythm.beat_class_histogram` and `mathutil.circular_rotation_break` — occupy scores in Hypothesis 1.
- `pitch.pitch_class_histogram` and `pitch.align_melodic_transform` — distributional versus sequential pitch.
- `form.chroma_windows` and `windows.build_windows` — the 29748-row window table behind the Windows tab and Hypothesis 3’s song summaries.
- `symmetry_state._soft_actives` and `_factorized_transition` — Hypotheses 1 and 2.
- `shiny/R/load_data.R` (`load_validation`, `load_studies`) — which of those tables the app reads, and which columns the tabs then drop.

Do not present pseudocode in place of these functions. If a function is too long for a slide, use the shortened excerpt in the walkthrough and say what was left out.
