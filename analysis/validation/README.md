# Validity suite (Part 1 measurements)

This folder is the output of `midi-symmetry validate`. It does **not** change
production feature definitions or `analysis/features/{songs,windows}.csv`.

Read [`VALIDATION_FINDINGS.md`](VALIDATION_FINDINGS.md) first. It answers the
twelve adviser questions without a made-up pass mark.

| File | Priority |
| --- | --- |
| `synthetic_validation.csv` | 1 known-structure MIDI scores |
| `synthetic_ordering.csv` | 1 ordering checks (failures kept) |
| `perturbation_results.csv` | 2 progressive edits |
| `multimidi_reliability.csv` | 3 same-song ICC / CV |
| `window_sensitivity.csv` | 4 1/2/4/8-bar scales |
| `quantization_sensitivity.csv` | 5 bin / onset resolutions |
| `drum_polyphony_sensitivity.csv` | 6 mode metadata |
| `contextual_predictor_comparison.csv` | 7 v2 predictors, not combined |
| `boundary_detection.csv` | 9 labeled synthetic sections |
| `feature_correlations.csv` | 10 Pearson + Spearman |
| `feature_reliability_summary.csv` | 3+10 ICC + redundancy class |
| `plots/` | figures for the above |

Seed: `20260915`. LMD MIDI extracted for reliability is cached under
`lmd_multimidi_cache/` and is gitignored.
