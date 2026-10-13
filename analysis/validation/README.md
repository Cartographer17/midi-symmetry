# Validation and model evidence

This folder is the output of `midi-symmetry validate`. Read
[`VALIDATION_FINDINGS.md`](VALIDATION_FINDINGS.md) first. That writeup is the
authoritative interpretation. This page is the map of the evidence and the
files that are actually here.

The run does not rewrite the 15-metric extract columns in
`analysis/features/songs.csv` or `windows.csv` (extract schema 0.6). It also
does not retune thresholds. Failed checks stay in the tables. The documented
defaults live in `src/midi_symmetry/thresholds.py`.

Four evidence categories answer different questions. A pass in one category
does not transfer to another. None of them is general musical or perceptual
validation.

1. **Construct validation.** Does the named score move when the named musical object moves? Ordering checks, perturbations, sequential-versus-distributional pitch, and predictive transformation breaking. The synthetic ordering failure is kept.
2. **State / compatibility-oracle validation.** Does the pre-existing synthetic compatibility oracle emit the expected legacy word on a toy piece? **23/23** is only that controlled oracle (`STATE_CASES` / `_case_checks` in `src/midi_symmetry/validation/state_prototype.py`). Several checks inspect legacy `transition_type`, and several of those booleans are disjunctions. **23/23 is not perceptual validation and not general validation on real music.** Step 11 factorized occupy/continuation transition semantics are covered by truth-table and implementation tests. Those tests add no perceptual-validation claim.
3. **Sensitivity.** Do bin count, window scale, drums, and polyphony move the number? The sweep records movement. It does not retune production. This directory has no threshold-sweep table. `python -m midi_symmetry.threshold_sweep` can write a local CSV; that file is not committed here.
4. **Reliability.** How stable is a score across MIDI files matched to the same song, including the conditional multi-MIDI slice? Poor agreement is left in the tables.

## Breaking quantities and compatibility labels

Four objects share this vocabulary. They are not interchangeable.

1. **Production contextual `B_t`.** Mean-of-priors contextual breaking. The committed column is `contextual_breaking` in [`analysis/features/windows.csv`](../features/windows.csv).
2. **Current state `B_g,t`.** For each group, `C_g,t = s_g(t-1)`, `D_g,t = 1 - s_g(t)`, and `B_g,t = clamp(C_g,t * D_g,t)`. Here `s_g` is `_score_map` in `src/midi_symmetry/symmetry_state.py`: the occupy scores plus the confidence-gated continuation scores. With no previous window, `C_g,t` is 0. `C_*`, `D_*`, and `B_*` are stored on rows of `symmetry_states.csv`. The `B_*` values are also copied onto `symmetry_transitions.csv`. This is the breaking quantity used by the current local-state model. A high `B_g` means the group scored high in the previous window and low in the current one.
3. **Predictive transformation-breaking `B_g,t`.** Implemented in `src/midi_symmetry/transform_breaking.py`. `C` is the fit of a transform inferred from earlier windows (`t-2` → `t-1`, with fallback behaviour) that predicts the next window, and `D` is the current window's deviation from that prediction. `B` is that product clamped to [0, 1]. When `t-2` is missing or empty, rotation, reflection, transposition, and inversion fall back to the necklace self-symmetry of window `t-1`; repetition then uses confidence 1 and predicts a repeat of `t-1`. Summaries are in `transformation_breaking.csv`. Window rows are in `transformation_breaking_windows.csv`. This is a separate validation-era construct. It is not the state-row `B_g,t`.
4. **Legacy `transition_type`.** A single compatibility label. It is not a `B` quantity and not the Step 11 factorized occupy/continuation representation.

## Files in this directory

Only paths that are present are listed. `verdicts.csv` is a Shiny bundle file
at `shiny/data/validation/verdicts.csv`. It is not produced in this folder.
`lmd_multimidi_cache/` is a gitignored extract cache and is not part of the
committed tree.

### Construct validation

| File | What |
| --- | --- |
| `synthetic_validation.csv` | Known-structure MIDI scores |
| `synthetic_ordering.csv` | Ordering checks (the failure is kept) |
| `perturbation_results.csv` | Progressive edits |
| `perturbation_monotonicity.csv` | Monotonicity of those series |
| `targeted_perturbations.csv` | Destroy one group; accidental symmetry |
| `pitch_sequence_validation.csv` | Sequential pitch versus distributional pitch-class |
| `transformation_breaking.csv` | Predictive transformation-breaking validation summary, not the current state `B_g,t` |
| `transformation_breaking_windows.csv` | Per-window rows of that same predictive construct |

### State / compatibility-oracle validation

| File | What |
| --- | --- |
| `symmetry_states.csv` | Local occupy/continuation state rows, including current state `C_g`, `D_g`, and `B_g` |
| `symmetry_transitions.csv` | Transition rows, including legacy `transition_type`, factorized fields, and the state-row `B_g` values |
| `state_transition_synthetics.csv` | Synthetic state/transition cases |
| `symmetry_transition_examples.csv` | Preserved / transformed / broken examples |
| `state_vs_generic_change.csv` | State change compared with generic change |
| `periodicity_analysis.csv` | Lag / periodicity diagnostic |
| [`example_timelines/`](example_timelines/) | Synthetic and real-MIDI timeline notes |

### Sensitivity

| File | What |
| --- | --- |
| `window_sensitivity.csv` | 1/2/4/8-bar scales |
| `quantization_sensitivity.csv` | Bin and onset resolutions |
| `drum_polyphony_sensitivity.csv` | Drum and polyphony modes |
| `boundary_detection.csv` | Labeled synthetic section boundaries |
| `contextual_predictor_comparison.csv` | Predictor summaries, not combined into production `B_t` |
| `contextual_predictor_windows.csv` | Window-level predictor rows |
| `context_predictor_v2.csv` | Predictors A–E versus the mean-of-priors baseline |

### Reliability

| File | What |
| --- | --- |
| `multimidi_reliability.csv` | Same-song ICC / CV |
| `conditional_multimidi_reliability.csv` | Conditional multi-MIDI reliability |
| `multimidi_diagnostics.csv` | Which MIDI differences track absolute score gaps |
| `multimidi_scores.csv` | Per-file scores in the reliability slice |
| `multimidi_pairs.csv` | Pairwise comparisons |
| `multimidi_strata.csv` | Reliability by stratum |
| `feature_reliability_summary.csv` | ICC plus redundancy class |
| `feature_correlations.csv` | Pearson and Spearman |
| `feature_clustering.csv` | Feature clustering |
| `feature_pca.json` | PCA summary |
| `match_score_reliability.json` | High versus low `match_score` split |
| `aggregate_comparison.csv` | Aggregate comparison and IOI-dominance diagnosis |

### Run record and figures

| File | What |
| --- | --- |
| [`VALIDATION_FINDINGS.md`](VALIDATION_FINDINGS.md) | Authoritative interpretation |
| `run_meta.json` | Seed, ordering tally, reliability slice note |
| [`plots/`](plots/) | Figures for the tables above |

Seed: `20260915` (`run_meta.json`). Re-run with:

```bash
midi-symmetry validate --out-dir analysis/validation --skip-lmd

midi-symmetry validate --out-dir analysis/validation \
  --lmd-root "$LMD_ROOT" --match-scores "$LMD_ROOT/match_scores.json"
```
