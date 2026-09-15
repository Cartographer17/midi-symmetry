# Validity suite (Part 1 measurements)

This folder is the output of `midi-symmetry validate`. It does **not** change
production feature definitions or `analysis/features/{songs,windows}.csv`.

Read [`VALIDATION_FINDINGS.md`](VALIDATION_FINDINGS.md) first. It answers the
twelve adviser questions from the validity pass, then a **Measurement redesign
results** section (schema 0.8) with a KEEP / REDESIGN / DROP table.

Production 15-metric keys and `analysis/features/{songs,windows}.csv` are
unchanged (extract schema 0.6). Sequential pitch and per-group `B_g,t` are
extra.

| File | Priority |
| --- | --- |
| `synthetic_validation.csv` | 1 known-structure MIDI scores |
| `synthetic_ordering.csv` | 1 ordering checks (failures kept) |
| `perturbation_results.csv` | 2 progressive edits |
| `pitch_sequence_validation.csv` | redesign: sequential vs distributional PC |
| `transformation_breaking.csv` | redesign: per-group C, D, B |
| `context_predictor_v2.csv` | redesign: predictors A–E vs baseline |
| `boundary_detection.csv` | 9 / v2 labeled synthetic sections |
| `multimidi_reliability.csv` | 3 same-song ICC / CV |
| `multimidi_diagnostics.csv` | redesign: which MIDI diffs predict \|Δscore\| |
| `aggregate_comparison.csv` | 11 + IOI-dominance diagnosis |
| `targeted_perturbations.csv` | redesign: destroy one g; accidental symmetry |
| `symmetry_transition_examples.csv` | redesign: preserved / transformed / broken |
| `window_sensitivity.csv` | 4 1/2/4/8-bar scales |
| `quantization_sensitivity.csv` | 5 bin / onset resolutions |
| `drum_polyphony_sensitivity.csv` | 6 mode metadata |
| `contextual_predictor_comparison.csv` | 7 v2 predictors, not combined |
| `feature_correlations.csv` | 10 Pearson + Spearman |
| `feature_reliability_summary.csv` | 3+10 ICC + redundancy class |
| `plots/` | figures for the above |

Seed: `20260915`. LMD MIDI extracted for reliability is cached under
`lmd_multimidi_cache/` and is gitignored.
