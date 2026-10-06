# Algorithm map

Equation or concept → file → function. Package 0.8.0. This is a lookup for the talk, not a second specification. Narrative: [`MIDTERM_METHODS.md`](MIDTERM_METHODS.md). Conflicts: [`AUDIT_REPORT.md`](AUDIT_REPORT.md).

Paths are under `src/midi_symmetry/` unless noted.

---

## Parsing and representations

| Concept | File | Function |
| --- | --- | --- |
| MIDI → notes in quarter-note beats | `notes.py` | `parse_midi` |
| Last time signature → one `beats_per_bar`; first tempo only | `notes.py` | `parse_midi` |
| Drum = channel 9 | `notes.py` | `Note.is_drum` |
| Pitch mass = duration × velocity/127 | `notes.py` | `Note.weight` |
| Top-voice contour (code name: melody) | `notes.py` | `melody_contour` |
| Ordered pitch classes of that contour | `pitch.py` | `pitch_class_sequence` |
| 12-bin duration×velocity pitch-class histogram | `pitch.py` | `pitch_class_histogram` |
| 16-bin beat-class histogram | `rhythm.py` | `beat_class_histogram` (`BEAT_CLASS_BINS = 16`) |
| IOI list | `rhythm.py` | `inter_onset_intervals`, `unique_onsets` |
| Equal-time chroma (overlap) | `form.py` | `chroma_windows` |
| Equal-time onset buckets | `form.py` | `notes_by_onset_window` |
| Form \(K \in \{4,6,8,9,12\}\) | `form.py` | `choose_window_count` |
| State \(K\) (default 8) | `symmetry_state.py` | `analyze_state_series` |

---

## Shared numerics

| Concept | File | Function |
| --- | --- | --- |
| L1 normalize | `mathutil.py` | `l1_normalize` |
| Cosine, with both-zero → 1 | `mathutil.py` | `cosine_similarity` |
| Clip to \([0,1]\) | `mathutil.py` | `clamp01` |
| Histogram rotation residual \(r_{\mathrm{rot}}\), identity skipped | `mathutil.py` | `circular_rotation_break` |
| Histogram reflection residual \(r_{\mathrm{ref}}\), \(I_a(p)=(a-p)\bmod n\) | `mathutil.py` | `circular_reflection_break` |
| Sequence L1 break (IOI palindrome, retrograde) | `mathutil.py` | `sequence_l1_break` |
| Population variance of the local series | `mathutil.py` | `population_variance` |
| Runs at or above a cut (metric 15) | `mathutil.py` | `count_threshold_runs` |

---

## Group actions and pitch/rhythm scores

| Concept | File | Function |
| --- | --- | --- |
| Distributional \(T_k\) on pitch classes | `pitch.py` | `pitch_transposition_break` → `circular_rotation_break` |
| Distributional \(I_a\) on pitch classes | `pitch.py` | `pitch_class_break` → `circular_reflection_break` |
| Ordered \(T_k\) / \(I_a\): score \(1-\bar d/6\), exact-match confidence | `pitch.py` | `align_melodic_transform` → `_align_transform` |
| Song-level sequential \(T\)/\(I\), \(k=0\) discarded, alignment ≥ half | `pitch.py` | `melodic_transform_score` → `_best_self_alignment` |
| Retrograde and retrograde-inversion of the contour | `pitch.py` | `retrograde_break`, `retrograde_inversion_break`, `sequential_pitch_break` |
| All pitch components, including vacuous 1 on no pitched notes | `pitch.py` | `pitch_score` |
| Rhythmic rotation / reflection | `rhythm.py` | `beat_class_rotation_break`, `beat_class_break` |
| IOI palindrome | `rhythm.py` | `ioi_palindrome_break` |
| Rhythm bundle and vacuous 1 on no notes | `rhythm.py` | `rhythm_score` |
| Between-window best rotation, **cosine**, shift starts at 1 | `transform_breaking.py` | `_best_rotation` (private; also called from `symmetry_state._continuation`) |
| Between-window best reflection, cosine | `transform_breaking.py` | `_best_reflection` |
| Alias map: old pitch key ↔ distributional name | `schema.py` | `PITCH_CANONICAL`, `alias_payload` |

---

## Song-level 15 and production \(B_t\)

| Concept | File | Function |
| --- | --- | --- |
| \(R_s\), \(P_s\) equal-weight means; sequential \(T\)/\(I\) excluded | `weights.py` | `RHYTHM_SYMMETRY_WEIGHTS`, `PITCH_SYMMETRY_WEIGHTS`, `weighted_mean` |
| \(z=(R_s,P_s,1-R_s,1-P_s)\) | `weights.py` | `song_coords` |
| Phrase reflection, AA, ABA, best lag | `form.py` | `palindrome_similarity`, `repetition_similarity`, `ternary_similarity`, `best_lag_similarity`, `form_score` |
| Local breaking series and the 0.5 event cut | `events.py` | `local_breaking_series`, `breaking_strength_stats`, `MAJOR_EVENT_THRESHOLD` |
| Fifteen-metric `Scores` | `analyze.py` | `analyze_notes`, `analyze_midi` |
| Mean-of-priors \(C_t\), \(D_t\), \(B_t=C_t D_t\) | `contextual.py` | `pattern_confidence`, `predicted_window`, `predicted_distance`, `contextual_breaking` |
| \(C_t=0\) until two live priors | `contextual.py` | `MIN_PRIORS_FOR_CONFIDENCE`, `pattern_confidence` |
| Extract window table (schema 0.6 columns) | `windows.py` | `build_windows`, `window_rhythm_symmetry`, `window_pitch_symmetry` |

---

## Current state (the classifier to present)

| Concept | File | Function |
| --- | --- | --- |
| Occupy scores \(S_{\mathrm{rotation}}, S_{\mathrm{reflection}}\) | `symmetry_state.py` | `_window_occupy`, `_occupy_map` |
| Continuation scores, identity \(T\) zeroed, source `"melody"` or `"chroma"` | `symmetry_state.py` | `_continuation`, `_cont_map` |
| Confidence gate (literal 0.50) on \(T\) and \(I\) only | `symmetry_state.py` | `_gated` |
| Active set at 0.70; ambiguity gap 0.10 | `symmetry_state.py` | `_soft_actives` |
| Constants, including unused `BROKEN_MAX` | `symmetry_state.py` | `ACTIVE_MIN`, `WEAK_DROP`, `BROKEN_MAX`, `AMBIGUITY_GAP`, `RECOVERY_HORIZON`, `PERSISTENCE_MIN` |
| Set-logic types | `symmetry_state.py` | `_transition_type` |
| Occupy override, recovery, persistence | `symmetry_state.py` | `_build_transitions` |
| Current \(B_{g,t}=s_g(t-1)\,(1-s_g(t))\) | `symmetry_state.py` | the \(C,D,B\) loop inside `analyze_state_series` |
| Series entry point | `symmetry_state.py` | `analyze_state_series` |
| Counts of types | `symmetry_state.py` | `summarize_transitions` |
| Lag diagnostic (imported from validation today) | `validation/predictors.py` | `periodicity_lag_detail` |

---

## Legacy labels and the other \(B_g\)

| Concept | File | Function |
| --- | --- | --- |
| Predictive \(C\), \(D\), \(B\) per group | `transform_breaking.py` | `_group_step`, `transform_breaking_series`, `evaluate_transform_breaking` |
| Legacy words `preserved` / `weakened` / `broken` / `transformed` | `states.py` | `label_step`, `label_windows` |
| Component vector for older plots | `states.py` | `component_vector` |
| Driver that still calls the legacy pair | `validation/redesign.py` | `transform_breaking_tables` |

---

## Validation oracles (what the pass counts refer to)

| Concept | File | Function |
| --- | --- | --- |
| 18 construct orderings (17/18 in the committed writeup) | `validation/synthetic.py` | `ordering_checks` |
| 6 sequential-vs-histogram checks | `validation/redesign.py` | `pitch_sequence_checks` |
| 10 state fixtures and the 23 booleans | `validation/state_prototype.py` | `STATE_CASES`, `run_state_synthetics`, `_case_checks` |
| Perturbation monotone counts | `validation/perturb.py` | `run_perturbations`, `summarize_monotonicity` |
| ICC and the multi-MIDI slice | `validation/reliability.py` | `icc1`, `try_lmd_multimidi` |
| Window scale, bins, drums, polyphony | `validation/sensitivity.py` | `window_sensitivity_rows`, `quantization_rows`, `drum_polyphony_rows` |
| Findings markdown | `validation/report.py` | `write_findings`, `upsert_state_findings` |
| Seed 20260915 | `validation/constants.py` | `VALIDATION_SEED` |

---

## Correlations (stdlib)

| Concept | File | Function |
| --- | --- | --- |
| Pearson, Spearman, Fisher \(z\) p, OLS slope, partial \(r\), Bonferroni, BH | `statsutil.py` | `pearson_r`, `spearman_rho`, `fisher_z_pvalue`, `ols_slope`, `partial_correlation`, `bonferroni`, `benjamini_hochberg` |
| Popularity join and FDR | `popularity.py` | callers of those helpers |
| Studies A–I | `studies.py` | callers of those helpers |

---

## Schemas and UI

| Concept | File | Function or note |
| --- | --- | --- |
| Analysis schema 0.8.0, extract schema 0.6.0 | `schema.py` | `SCHEMA_VERSION`, `EXTRACT_SCHEMA_VERSION` |
| CLI text and JSON | `cli.py` | `main`, `format_report` |
| Shiny smoke (state columns, AAAA vs \(T_k\)) | `shiny/smoke.R` | script, not a Python function |
