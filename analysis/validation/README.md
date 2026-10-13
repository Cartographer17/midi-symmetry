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

1. **Construct validation.** Does the named score move when the named musical object moves? Ordering checks, perturbations, sequential-versus-distributional pitch, and transformation breaking. The synthetic ordering failure is kept.
2. **State / compatibility-oracle validation.** Does the pre-existing synthetic compatibility oracle emit the expected legacy word on a toy piece? **23/23** is only that controlled oracle (`STATE_CASES` / `_case_checks` in `src/midi_symmetry/validation/state_prototype.py`). Several checks inspect legacy `transition_type`, and several of those booleans are disjunctions. **23/23 is not perceptual validation and not general validation on real music.** Step 11 factorized occupy/continuation transition semantics are covered by truth-table and implementation tests. Those tests add no perceptual-validation claim.
3. **Sensitivity.** Do bin count, window scale, drums, and polyphony move the number? The sweep records movement. It does not retune production. This directory has no threshold-sweep table. `python -m midi_symmetry.threshold_sweep` can write a local CSV; that file is not committed here.
4. **Reliability.** How stable is a score across MIDI files matched to the same song, including the conditional multi-MIDI slice? Poor agreement is left in the tables.

## Three breaking quantities

These names sit next to each other in the outputs. They are different objects.

| Name | What it is |
| --- | --- |
| Contextual `B_t` | Production song-level window summary: `C_t · D(W_t, mean of prior windows)`. Columns in `analysis/features/windows.csv` and the predictor comparison tables. |
| Local `B_g,t` | Per-group state breaking, `C_g,t · D_g,t`, inside the symmetry-state model (`transformation_breaking.csv`). High `B_g` means an expected group was violated. It is not a section detector. |
| Legacy `transition_type` | Single-label compatibility projection (`preservation`, `breaking`, `transform`, and the other words). It is not the Step 11 factorized occupy/continuation representation. |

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
| `transformation_breaking.csv` | Per-group C, D, B summaries |
| `transformation_breaking_windows.csv` | Per-window transformation-breaking rows |

### State / compatibility-oracle validation

| File | What |
| --- | --- |
| `symmetry_states.csv` | Local occupy/continuation state rows |
| `symmetry_transitions.csv` | Transition rows, including legacy `transition_type` and factorized fields |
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
