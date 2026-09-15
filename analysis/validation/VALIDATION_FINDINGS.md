# Validation findings

This is a **validity** check of the current Part 1 measurements, not a
larger corpus study and not the start of Part 2 deep learning.
Production 15-metric keys, CLI, `songs.csv` / `windows.csv`, and Shiny
stay usable. Schema **0.8** *renames* (does not discard) distributional
pitch-class scores and adds sequence-aware melody scores beside them;
`R_s` / `P_s` formulas are unchanged. Experimental predictors, per-group
`B_g,t`, and heuristic labels are compared *beside* production `B_t`
and are not mixed in.

Seed: `20260915`. Analysis schema: `0.8.0`.
Extract tables remain schema 0.6 (15 columns + components).
Validation outputs live under `analysis/validation/`.

There are **no pass/fail gates** invented after seeing the numbers.
Effect sizes and failures are reported as they landed.

## Adviser questions

### 1. Do the numbers correspond to the musical symmetries they name?

Synthetic ordering checks: **17/18 passed**.

Failed orderings (this is the important part):

| check | metric | left | op | right | left value | right value |
| --- | --- | --- | --- | --- | --- | --- |
| event_max_gt_irregular_ctx | contextual_breaking_max | regular_then_break | > | irregular | 0.551 | 0.580 |

What the cases actually scored (production metrics):

| case | rhythm S | pitch S | repetition | PC transposition | PC inversion | contour | ctx max B |
| --- | --- | --- | --- | --- | --- | --- | --- |
| perfect_aaaa | 1.000 | 0.667 | 1.000 | 0.000 | 1.000 | 1.000 | 0.483 |
| slight_aaaa | 0.955 | 0.667 | 1.000 | 0.000 | 1.000 | 1.000 | 0.431 |
| strong_aaab | 0.687 | 0.344 | 0.989 | 0.098 | 0.935 | 0.000 | 0.636 |
| perfect_rotation | 1.000 | 0.667 | 1.000 | 0.000 | 1.000 | 1.000 | 0.037 |
| perfect_reflection | 0.749 | 0.667 | 1.000 | 0.000 | 1.000 | 1.000 | 0.056 |
| broken_reflection | 0.438 | 0.667 | 1.000 | 0.000 | 1.000 | 1.000 | 0.050 |
| exact_transposition | 0.966 | 0.903 | 1.000 | 0.812 | 0.938 | 0.958 | 0.499 |
| altered_transposition | 0.966 | 0.814 | 1.000 | 0.750 | 0.812 | 0.880 | 0.482 |
| exact_inversion | 1.000 | 0.861 | 1.000 | 0.625 | 1.000 | 0.958 | 0.122 |
| broken_inversion | 1.000 | 0.737 | 1.000 | 0.562 | 0.750 | 0.898 | 0.137 |
| exact_motif | 1.000 | 0.729 | 1.000 | 0.500 | 0.875 | 0.812 | 0.000 |
| near_motif | 1.000 | 0.731 | 0.994 | 0.531 | 0.875 | 0.786 | 0.023 |
| irregular | 0.522 | 0.482 | 0.686 | 0.640 | 0.805 | 0.000 | 0.580 |
| regular_then_break | 0.855 | 0.551 | 0.949 | 0.497 | 0.784 | 0.373 | 0.551 |
| whole_tone_necklace | 1.000 | 1.000 | 1.000 | 1.000 | 1.000 | 1.000 | 0.062 |
| single_pc | 1.000 | 0.667 | 1.000 | 0.000 | 1.000 | 1.000 | 0.000 |

**Interpretation.** Beat-class rotation and reflection *do* track the
rhythmic necklace examples they were written for (perfect rotation /
reflection vs the broken reflection). Phrase repetition tracks AAAA vs
AAAB and exact vs near motifs *when the change is large enough for chroma
windows to see it*.

`pitch_transpositional_symmetry` is a **distributional PC-necklace**
score, not “this motive sequences by *n* semitones.” A clean sequential
transposition can therefore lose to a whole-tone or chromatic soup, and
a one-note alteration of a sequence may barely move the necklace residual.
That mismatch is a validity problem for the *name*, not a bug in the residual.
The README already warned about this; the synthetic set confirms it.

`pitch_inversion_symmetry` is likewise a PC-histogram reflection.
Sequential inversion is closer to `sequential_contour_symmetry` (retrograde / RI).
If the project wants “I inverted the tune,” the necklace score is the wrong object.

### 2. Do controlled perturbations behave monotonically?

Strictly monotonic source×perturbation×metric series: **396/672**.
Series flagged as misbehaved (net change in the wrong direction by >0.02): **39**.

Where metrics misbehave (not forced monotonic):

| source | perturbation | metric | start | end | net |
| --- | --- | --- | --- | --- | --- |
| exact_inversion | add_note | pitch_transpositional_symmetry | 0.625 | 0.706 | 0.081 |
| exact_inversion | add_note | temporal_phrase_reflection_symmetry | 0.429 | 0.590 | 0.161 |
| exact_inversion | alter_repetition | pitch_transpositional_symmetry | 0.625 | 0.656 | 0.031 |
| exact_inversion | change_pitch | pitch_transpositional_symmetry | 0.625 | 0.688 | 0.062 |
| exact_inversion | replace_phrase | pitch_transpositional_symmetry | 0.625 | 0.669 | 0.044 |
| exact_motif | add_note | pitch_transpositional_symmetry | 0.500 | 0.598 | 0.098 |
| exact_motif | change_pitch | pitch_transpositional_symmetry | 0.500 | 0.562 | 0.063 |
| exact_motif | move_onset | overall_pitch_symmetry | 0.729 | 0.778 | 0.048 |
| exact_motif | move_onset | pitch_symmetry_breaking | 0.271 | 0.222 | -0.048 |
| exact_motif | replace_phrase | pitch_transpositional_symmetry | 0.500 | 0.635 | 0.135 |
| exact_transposition | add_note | temporal_phrase_reflection_symmetry | 0.333 | 0.407 | 0.073 |
| exact_transposition | add_note | contextual_breaking_max | 0.499 | 0.433 | -0.066 |
| exact_transposition | alter_duration | temporal_phrase_reflection_symmetry | 0.333 | 0.398 | 0.064 |
| exact_transposition | alter_repetition | temporal_phrase_reflection_symmetry | 0.333 | 0.460 | 0.126 |
| exact_transposition | alter_repetition | contextual_breaking_mean | 0.158 | 0.117 | -0.041 |
| exact_transposition | alter_repetition | contextual_breaking_max | 0.499 | 0.314 | -0.186 |
| exact_transposition | break_necklace | contextual_breaking_max | 0.499 | 0.332 | -0.167 |
| exact_transposition | delete_note | temporal_phrase_reflection_symmetry | 0.333 | 0.403 | 0.070 |
| exact_transposition | move_onset | contextual_breaking_max | 0.499 | 0.474 | -0.025 |
| exact_transposition | replace_phrase | temporal_phrase_reflection_symmetry | 0.333 | 0.447 | 0.113 |
| perfect_aaaa | add_note | pitch_transpositional_symmetry | 0.000 | 0.050 | 0.050 |
| perfect_aaaa | add_note | contextual_breaking_max | 0.483 | 0.436 | -0.047 |
| perfect_aaaa | alter_duration | contextual_breaking_max | 0.483 | 0.405 | -0.078 |
| perfect_aaaa | alter_repetition | pitch_transpositional_symmetry | 0.000 | 0.187 | 0.187 |
| perfect_aaaa | break_necklace | contextual_breaking_max | 0.483 | 0.373 | -0.110 |
| perfect_aaaa | change_pitch | pitch_transpositional_symmetry | 0.000 | 0.312 | 0.312 |
| perfect_aaaa | move_onset | contextual_breaking_max | 0.483 | 0.386 | -0.097 |
| perfect_aaaa | replace_phrase | pitch_transpositional_symmetry | 0.000 | 0.304 | 0.304 |
| perfect_reflection | add_note | rhythmic_rotational_symmetry | 0.500 | 0.600 | 0.100 |
| perfect_reflection | add_note | pitch_transpositional_symmetry | 0.000 | 0.282 | 0.282 |
| perfect_reflection | alter_repetition | pitch_transpositional_symmetry | 0.000 | 0.141 | 0.141 |
| perfect_reflection | change_pitch | pitch_transpositional_symmetry | 0.000 | 0.344 | 0.344 |
| perfect_reflection | delete_note | rhythmic_rotational_symmetry | 0.500 | 0.526 | 0.026 |
| perfect_reflection | move_onset | rhythmic_rotational_symmetry | 0.500 | 0.562 | 0.062 |
| perfect_reflection | replace_phrase | pitch_transpositional_symmetry | 0.000 | 0.348 | 0.348 |
| perfect_rotation | add_note | pitch_transpositional_symmetry | 0.000 | 0.340 | 0.340 |
| perfect_rotation | alter_repetition | pitch_transpositional_symmetry | 0.000 | 0.188 | 0.188 |
| perfect_rotation | change_pitch | pitch_transpositional_symmetry | 0.000 | 0.266 | 0.266 |
| perfect_rotation | replace_phrase | pitch_transpositional_symmetry | 0.000 | 0.296 | 0.296 |

Necklace scores (rotation / reflection) usually drop when onsets are
moved off the grid. Form scores (phrase reflection, repetition) are
noisier: a small local edit can be invisible at K∈{4..12}, and adding
notes can *increase* a histogram symmetry. Contextual B_t is not a
monotone function of raw irregularity — that is by design (no established
pattern ⇒ no event) and it shows up as “misbehavior” if you expected
B to rise with every edit.

### 3. Same-song vs different-song reliability?

LMD multi-MIDI: scored 16 songs / 58 MIDIs from lmd_multimidi_cache (tar-order slice; folder letters L; ≤4 MIDIs/track).
Eligible multi-MIDI tracks in match_scores.json: 16699.
Streaming a modest slice of `lmd_matched.tar.gz` follows **tar order**, so folder-letter
diversity can be terrible (here it may be a single letter). That is a sampling defect,
not hidden. Do not read these ICCs as a census of LMD-matched.

| feature | ICC(1) | within var | between var | mean |Δ| same | mean |Δ| between | between/within |
| --- | --- | --- | --- | --- | --- | --- |
| rhythmic_rotational_symmetry | 0.245 | 0.0019 | 0.0015 | 0.0458 | 0.0481 | 1.049 |
| rhythmic_reflection_symmetry | 0.450 | 0.0009 | 0.0013 | 0.0371 | 0.0447 | 1.205 |
| pitch_transpositional_symmetry | 0.595 | 0.0031 | 0.0070 | 0.0524 | 0.0924 | 1.764 |
| pitch_inversion_symmetry | 0.403 | 0.0024 | 0.0030 | 0.0565 | 0.0682 | 1.207 |
| temporal_phrase_reflection_symmetry | 0.820 | 0.0032 | 0.0197 | 0.0534 | 0.1159 | 2.173 |
| repetition_self_similarity | 0.833 | 0.0005 | 0.0031 | 0.0181 | 0.0406 | 2.237 |
| overall_rhythmic_symmetry | 0.400 | 0.0048 | 0.0059 | 0.0786 | 0.0975 | 1.241 |
| overall_pitch_symmetry | 0.326 | 0.0026 | 0.0026 | 0.0543 | 0.0598 | 1.100 |
| rhythmic_symmetry_breaking | 0.400 | 0.0048 | 0.0059 | 0.0786 | 0.0975 | 1.241 |
| pitch_symmetry_breaking | 0.326 | 0.0026 | 0.0026 | 0.0543 | 0.0598 | 1.100 |
| combined_rhythm_pitch_breaking | 0.221 | 0.0019 | 0.0014 | 0.0538 | 0.0453 | 0.842 |
| average_breaking_strength | 0.795 | 0.0007 | 0.0036 | 0.0274 | 0.0522 | 1.904 |
| maximum_breaking_strength | 0.680 | 0.0037 | 0.0114 | 0.0588 | 0.0990 | 1.682 |
| n_major_breaking_events | 0.947 | 0.0172 | 0.4013 | 0.0494 | 0.3125 | 6.328 |
| ioi_palindrome_symmetry | 0.386 | 0.0369 | 0.0431 | 0.2204 | 0.2604 | 1.181 |
| sequential_contour_symmetry | 0.315 | 0.0120 | 0.0114 | 0.1163 | 0.1310 | 1.126 |
| melodic_transposition_symmetry | 0.324 | 0.0132 | 0.0129 | 0.0823 | 0.1002 | 1.217 |
| melodic_inversion_symmetry | 0.744 | 0.0005 | 0.0019 | 0.0246 | 0.0458 | 1.861 |
| R_s | 0.400 | 0.0048 | 0.0059 | 0.0786 | 0.0975 | 1.241 |
| P_s | 0.326 | 0.0026 | 0.0026 | 0.0543 | 0.0598 | 1.100 |
| contextual_breaking_mean | 0.648 | 0.0003 | 0.0008 | 0.0169 | 0.0288 | 1.707 |
| contextual_breaking_max | 0.442 | 0.0032 | 0.0044 | 0.0551 | 0.0776 | 1.407 |
| mean_established_pattern_confidence | 0.481 | 0.0001 | 0.0002 | 0.0103 | 0.0139 | 1.357 |

ICC < 0.4 (unreliable as a song trait on this sample): rhythmic_rotational_symmetry, overall_pitch_symmetry, pitch_symmetry_breaking, combined_rhythm_pitch_breaking, ioi_palindrome_symmetry, sequential_contour_symmetry, melodic_transposition_symmetry, P_s.
ICC ≥ 0.7: temporal_phrase_reflection_symmetry, repetition_self_similarity, average_breaking_strength, n_major_breaking_events, melodic_inversion_symmetry.

Synthetic transcription-noise ICC (4 constructed songs × 5 jittered copies) is **optimistic** and is not a substitute for LMD. Rhythm necklace ICC was already the weakest even there.

High vs low `match_score` (split 0.7331741791182305, median of per-song mean match_score) on `overall_rhythmic_symmetry`: high ICC=0.322 (n=8), low ICC=0.457 (n=8). If high-match ICC is not clearly larger, matching confidence is not a free reliability upgrade.

Hypothesis *same-song similarity ≫ different-song*: look at
`between_over_within_absdiff`. Values ≫ 1 support it; values near 1
mean the metric is about as unstable within a song as between songs.
Poor reliability is left in the table.

### 4. Window-size sensitivity?

Scales are **1 / 2 / 4 / 8 bars**, mapped to K = round(duration / (bars·beats_per_bar)),
minimum K=2. Production still uses duration-based K∈{4,6,8,9,12}; this sweep
does not change that.

Repetition at each scale (sample of sources):

| source | 1 bar | 2 bars | 4 bars | 8 bars |
| --- | --- | --- | --- | --- |
| exact_inversion | 1.000 | 1.000 | 1.000 | 1.000 |
| exact_motif | 1.000 | 1.000 | 1.000 | 1.000 |
| exact_transposition | 1.000 | 1.000 | 1.000 | 1.000 |
| irregular | 0.686 | 0.623 | 0.623 | 0.623 |
| perfect_aaaa | 1.000 | 1.000 | 1.000 | 1.000 |
| perfect_reflection | 1.000 | 1.000 | 1.000 | 1.000 |
| perfect_rotation | 1.000 | 1.000 | 1.000 | 1.000 |
| regular_then_break | 0.954 | 0.919 | 0.954 | 0.954 |
| verse_chorus | 1.000 | 1.000 | 1.000 | 1.000 |

Different symmetries live at different scales: bar-level rotation/reflection can be high while 8-bar repetition is low, and the reverse. That is the empirical reason a future multiscale S^(1)…S^(8) is not just ornament.

### 5. Quantization sensitivity?

Beat-class bins tried: 8, 12, 16 (production), 24, 32. Onset contour
quantization: 8, 16, 32 (production), 64. 16 bins was **not** chosen
because the plots looked tidy; it is the documented production default.

Beat-class reflection across resolutions ranges 0.500–1.000 on this set. Coarser bins inflate necklace symmetry (more collisions); finer bins can split a single musical attack into two classes.

### 6. Drum / polyphony sensitivity?

Modes recorded in `drum_polyphony_sensitivity.csv`: pitched-only,
drums-only, pitched+drums, all-voices, melody-highest. Production still
counts drums in rhythm and excludes them from pitch-class / melody.

Non-empty mode rows: 45. Empty drums-only on pitched-only fixtures is expected.

### 7. Contextual breaking v2 — which predictor?

Predictors were scored **separately**. Mean-of-priors is the production
baseline. Nothing was blended.

| predictor | mean D_t | max D_t | mean B_t | max B_t | mean U_t |
| --- | --- | --- | --- | --- | --- |
| mean_of_priors | 0.220 | 1.000 | 0.135 | 1.000 | 0.718 |
| previous_window | 0.270 | 1.000 | 0.171 | 1.000 | 0.718 |
| repeating_pattern | 0.263 | 1.000 | 0.170 | 1.000 | 0.718 |
| nearest_motif | 0.212 | 1.000 | 0.130 | 1.000 | 0.718 |
| periodicity_lag | 0.199 | 1.000 | 0.120 | 1.000 | 0.718 |
| transformation_aware | 0.235 | 1.000 | 0.146 | 1.000 | 0.718 |

Lowest mean prediction error on the synthetic mix: `periodicity_lag` (0.199). Highest: `previous_window` (0.270).

Previous-window is cheap and often competitive. Periodicity/lag and ABAB help when the form actually repeats; they hallucinate a period on through-composed material. Transformation-aware only pays when a necklace transform is really happening. Cost is all O(K²) or less; none of this is a reason to train a model yet.

### 8. Breaking magnitude vs surprise — do they differ enough?

Pearson r(magnitude D_t, surprise U_t) on pooled predictor windows: **0.709**.

D_t is a geometric distance to a predicted histogram. U_t is a Laplace-smoothed
−log empirical type probability. If r is high (≳0.8) they are mostly the same
story and the split is not yet justified. If r is moderate, they disagree on
rare-but-close vs common-but-far events, which is the whole point of keeping
them apart. They are **not** combined in any production column.

### 9. Do breaking peaks sit on structural boundaries?

Labels are a small hand-annotated synthetic set (verse/chorus, AAAA→B,
groove→break, ABCBA, ABAB, plus an ostinato with *no* intended boundary).
No clean public MSD section link was used. Tolerance = one window.

| piece | method | precision | recall | F1 | mean dist (beats) |
| --- | --- | --- | --- | --- | --- |
| verse_chorus | contextual_breaking | 1.000 | 0.333 | 0.500 | 7.333 |
| verse_chorus | note_density_change | 0.000 | 0.000 | 0.000 | 14.000 |
| verse_chorus | onset_density_change | 0.000 | 0.000 | 0.000 | 14.000 |
| verse_chorus | pitch_distribution_change | 1.000 | 1.000 | 1.000 | 2.000 |
| verse_chorus | random | 0.667 | 0.667 | 0.667 | 3.333 |
| verse_chorus | predictor:mean_of_priors | 1.000 | 0.333 | 0.500 | 7.333 |
| verse_chorus | predictor_ownC:mean_of_priors | 1.000 | 0.333 | 0.500 | 7.333 |
| verse_chorus | predictor_ownC:previous_window | 1.000 | 1.000 | 1.000 | 2.000 |
| verse_chorus | predictor_ownC:repeating_pattern | 0.500 | 0.667 | 0.571 | 4.667 |
| verse_chorus | predictor_ownC:nearest_motif | 1.000 | 1.000 | 1.000 | 2.000 |
| verse_chorus | predictor_ownC:periodicity_lag | 1.000 | 0.333 | 0.500 | 6.000 |
| verse_chorus | predictor_ownC:transformation_aware | 1.000 | 0.667 | 0.800 | 3.333 |
| aaab | contextual_breaking | 0.000 | 0.000 | 0.000 | 11.344 |
| aaab | note_density_change | 0.333 | 1.000 | 0.500 | 3.781 |
| aaab | onset_density_change | 0.333 | 1.000 | 0.500 | 3.781 |
| aaab | pitch_distribution_change | 1.000 | 1.000 | 1.000 | 3.781 |
| aaab | random | 0.250 | 1.000 | 0.400 | 3.781 |
| aaab | predictor:mean_of_priors | 0.000 | 0.000 | 0.000 | 11.344 |
| aaab | predictor_ownC:mean_of_priors | 0.000 | 0.000 | 0.000 | 11.344 |
| aaab | predictor_ownC:previous_window | 1.000 | 1.000 | 1.000 | 3.781 |
| aaab | predictor_ownC:repeating_pattern | 0.000 | 0.000 | 0.000 | 11.344 |
| aaab | predictor_ownC:nearest_motif | 1.000 | 1.000 | 1.000 | 3.781 |
| aaab | predictor_ownC:periodicity_lag | 1.000 | 1.000 | 1.000 | 3.781 |
| aaab | predictor_ownC:transformation_aware | 1.000 | 1.000 | 1.000 | 3.781 |
| groove_then_break | contextual_breaking | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | note_density_change | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | onset_density_change | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | pitch_distribution_change | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | random | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor:mean_of_priors | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor_ownC:mean_of_priors | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor_ownC:previous_window | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor_ownC:repeating_pattern | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor_ownC:nearest_motif | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor_ownC:periodicity_lag | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor_ownC:transformation_aware | 0.000 | 0.000 | 0.000 | 5.453 |
| arch | contextual_breaking | 1.000 | 0.500 | 0.667 | 1.000 |
| arch | note_density_change | 0.571 | 1.000 | 0.727 | 0.250 |
| arch | onset_density_change | 0.571 | 1.000 | 0.727 | 0.250 |
| arch | pitch_distribution_change | 0.667 | 0.500 | 0.571 | 1.000 |
| arch | random | 0.500 | 0.250 | 0.333 | 1.562 |
| arch | predictor:mean_of_priors | 1.000 | 0.250 | 0.400 | 2.438 |
| arch | predictor_ownC:mean_of_priors | 1.000 | 0.250 | 0.400 | 2.438 |
| arch | predictor_ownC:previous_window | 0.500 | 0.250 | 0.333 | 2.438 |
| arch | predictor_ownC:repeating_pattern | 0.000 | 0.000 | 0.000 | 4.375 |
| arch | predictor_ownC:nearest_motif | 0.500 | 0.250 | 0.333 | 2.438 |
| arch | predictor_ownC:periodicity_lag | 0.500 | 0.250 | 0.333 | 1.750 |
| arch | predictor_ownC:transformation_aware | 1.000 | 0.750 | 0.857 | 0.812 |
| abab | contextual_breaking | 1.000 | 0.429 | 0.600 | 1.857 |
| abab | note_density_change | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | onset_density_change | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | pitch_distribution_change | 1.000 | 1.000 | 1.000 | 1.000 |
| abab | random | 1.000 | 0.429 | 0.600 | 1.571 |
| abab | predictor:mean_of_priors | 1.000 | 0.429 | 0.600 | 1.857 |
| abab | predictor_ownC:mean_of_priors | 1.000 | 0.429 | 0.600 | 1.857 |
| abab | predictor_ownC:previous_window | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | predictor_ownC:repeating_pattern | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | predictor_ownC:nearest_motif | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | predictor_ownC:periodicity_lag | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | predictor_ownC:transformation_aware | 1.000 | 0.143 | 0.250 | 7.000 |
| no_boundary_ostinato | contextual_breaking | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | note_density_change | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | onset_density_change | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | pitch_distribution_change | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | random | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor:mean_of_priors | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor_ownC:mean_of_priors | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor_ownC:previous_window | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor_ownC:repeating_pattern | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor_ownC:nearest_motif | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor_ownC:periodicity_lag | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor_ownC:transformation_aware | 0.000 | 1.000 | 0.000 | NA |

Mean F1: contextual=0.294, note-density=0.246, random=0.333.
If contextual is not clearly above density and random, B_t is not yet a section boundary detector. That would be a hard limit on using events as “the chorus started.”

### 10. Feature redundancy?

Off-diagonal pairs (algebraic complements like R_s ↔ R_b excluded): 166 distinct, 55 overlapping, 4 nearly redundant.

Nearly redundant (|r|≥0.85), not auto-removed:
- `overall_rhythmic_symmetry` vs `ioi_palindrome_symmetry`: Pearson=0.907, Spearman=0.913
- `rhythmic_symmetry_breaking` vs `ioi_palindrome_symmetry`: Pearson=-0.907, Spearman=-0.913
- `ioi_palindrome_symmetry` vs `R_s`: Pearson=0.907, Spearman=0.913
- `contextual_breaking_mean` vs `contextual_breaking_max`: Pearson=0.881, Spearman=0.925

PCA variance explained (first components): 0.303, 0.232, 0.162, 0.073

`combined_rhythm_pitch_breaking` is definitionally the mean of the two axis breaks. `R_s`/`P_s` equal the named component means. Those identities are labeled `algebraic_identity` and are not “discoveries.”

### 11. Are the aggregate scores valid?

Equal-weight `R_s` / `P_s` stay the production aggregates. PCA and
reliability-weighted means are exploratory only.

| comparison | n | Pearson | Spearman | note |
| --- | --- | --- | --- | --- |
| production_Rs_equals_equal_weight_components | 2481 | NA | NA | R_s is already the equal-weight mean; this is a sanity check, not a replacement. |
| Rs_vs_rotational | 2481 | 0.442 | 0.392 |  |
| Rs_vs_reflection | 2481 | 0.528 | 0.498 |  |
| Rs_vs_ioi | 2481 | 0.907 | 0.913 |  |
| Ps_vs_transposition | 2481 | 0.576 | 0.565 |  |
| Ps_vs_inversion | 2481 | 0.517 | 0.513 |  |
| Ps_vs_contour | 2481 | 0.759 | 0.713 |  |
| Rs_vs_reliability_weighted | 2481 | 0.996 | 0.996 |  |
| Ps_vs_reliability_weighted | 2481 | 0.966 | 0.968 |  |
| Rs_vs_PC1_rhythm_components | 2481 | 0.725 | 0.703 |  |
| Ps_vs_PC1_pitch_components | 2481 | 0.589 | 0.582 |  |
| Rs_vs_rotation_reflection_mean | 2481 | 0.537 | 0.491 |  |

If PC1 of the rhythm components is nearly a copy of R_s, PCA is not buying a new construct — it is rotating the same three numbers. Reliability weighting is only meaningful where ICCs actually differ; do not replace an interpretable mean with a weighted mean of three equally shaky parts.

### 12. Is the concept viable enough to build the rest of the project on?

Viable **as a measurement research program**, with a split personality:

- **Keep / build on:** rhythmic rotation and reflection (necklace),
  IOI palindrome, exact-repeat form scores, the *idea* of contextual
  breaking (pattern must be established before an event counts), and
  the habit of keeping components visible instead of collapsing to one PC.
- **Do not build the cathedral on yet:** naming distributional PC
  transposition/inversion as if they were sequential transforms;
  treating `B_t` as a verse/chorus detector without better predictors
  or labels; treating song-level `P_s` / overall pitch as a stable song
  trait (LMD multi-MIDI ICC was poor on this slice); chasing popularity.

Uncertainty: synthetic N is tiny by design (14 + controls). LMD
reliability is a modest slice, not the matched tree. Boundary labels
are synthetic. Effect sizes above are raw, not p-hacked thresholds.

Part 2 deep learning is **not** justified by these results alone.
The measurements are good enough to keep iterating on *validity*
(sequential vs distributional pitch, multiscale windows, predictor
choice, reliability) and not good enough to pretend the 15-score
surface is already “symmetry in music.”

## Method notes

- Fixed seed `20260915` for validation RNG. Part 1 sample seed `20260914` untouched.
- Perturbation levels: 0, 5, 10, 20, 40%.
- Window mapping: 1/2/4/8 bars → K = max(2, round(duration_beats / (bars × 4))).
- Quantization resolutions listed above; production remains 16-bin beat-class, 1/32-beat contour.
- Drum/polyphony choices are recorded per row; production rule is unchanged.
- Dataset was not rescaled. Feature redundancy / aggregates reuse `analysis/features/songs.csv` (N=2481).
- Ban list held: no full LMD, no popularity/genre optimization, no NN/embeddings,
  no tuning to downstream labels, no hiding weak metrics inside aggregates.

## Measurement redesign results

Adviser question for this phase: **which specific kinds of musical
symmetry can we measure robustly, and can we identify when an
established symmetry is preserved, transformed, or broken?**
Primary representation is now the component vector `S_t` and the
per-group breaking vector `B_t`. `z = (R_s, P_s, R_b, P_b)` remains
for compatibility and plots only.

### 1. Pitch metric semantics — distributional vs sequential

Sequential ordering checks: **7/7 passed**.

Canonical names (schema 0.8):

- `pitch_transpositional_symmetry` → `pitch_class_transposition_distribution_similarity`
- `pitch_inversion_symmetry` → `pitch_class_inversion_distribution_similarity`

Old keys remain on the Part 1 15-metric surface and in `songs.csv`.
JSON analysis adds `canonical_pitch` and `sequential_pitch`.
`melodic_transposition_symmetry` / `melodic_inversion_symmetry` preserve
order: best `k ∈ Z_12` for `y_i ≈ x_i+k`, best axis `a` for
`y_i ≈ a − x_i (mod 12)`. Identity transposition (`k=0`) is not a sequence.
These sequential scores are **not** folded into `R_s` / `P_s`.

| case | sequential transpose | sequential invert | PC-necklace transpose | PC-necklace invert |
| --- | --- | --- | --- | --- |
| exact_transposition | 1.000 | 0.583 | 0.812 | 0.938 |
| one_note_change | 0.958 | 0.606 | 0.750 | 0.812 |
| many_changes | 0.861 | 0.667 | 0.750 | 0.938 |
| shuffled_same_histogram | 0.700 | 0.667 | 0.812 | 0.938 |
| exact_inversion | 0.783 | 1.000 | 0.625 | 1.000 |
| broken_inversion | 0.717 | 0.812 | 0.562 | 0.750 |
| whole_tone_necklace | 1.000 | 0.573 | 1.000 | 1.000 |
| single_pc | 0.000 | 1.000 | 0.000 | 1.000 |

Required behaviour: exact transposition ≈ max; one note change lower;
more changes lower; shuffled same PC histogram does **not** keep the
sequential score (the necklace score may stay high — that is the point
of the rename).

All required sequential checks passed on this seed.
Shuffle can still score a moderate accidental `k` on a short melody
(well below exact; the necklace score does not drop). Keep sequential
T/I out of `P_s`.

### 2. Transformation-specific breaking

For each group `g ∈ {rotation, reflection, repetition, transposition, inversion}`:
`C_g,t` = confidence `g` was established; `D_g,t` = deviation from `g`'s
prediction; `B_g,t = C_g,t · D_g,t`. Confidence is **not** mixed into a
single scalar. Production mean-of-priors `B_t` is unchanged.

| source | group | mean C | mean D | mean B | max B |
| --- | --- | --- | --- | --- | --- |
| perfect_aaaa | rotation | 0.875 | 0.750 | 0.750 | 1.000 |
| perfect_aaaa | reflection | 0.875 | 0.750 | 0.750 | 1.000 |
| perfect_aaaa | repetition | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_aaaa | transposition | 0.000 | 0.875 | 0.000 | 0.000 |
| perfect_aaaa | inversion | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_rotation | rotation | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_rotation | reflection | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_rotation | repetition | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_rotation | transposition | 0.000 | 0.875 | 0.000 | 0.000 |
| perfect_rotation | inversion | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_reflection | rotation | 0.438 | 0.438 | 0.219 | 0.250 |
| perfect_reflection | reflection | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_reflection | repetition | 0.875 | 0.000 | 0.000 | 0.000 |
| perfect_reflection | transposition | 0.000 | 0.875 | 0.000 | 0.000 |
| perfect_reflection | inversion | 0.875 | 0.000 | 0.000 | 0.000 |
| exact_transposition | rotation | 0.844 | 0.500 | 0.469 | 1.000 |
| exact_transposition | reflection | 0.875 | 0.500 | 0.500 | 1.000 |
| exact_transposition | repetition | 0.438 | 0.500 | 0.250 | 0.500 |
| exact_transposition | transposition | 0.812 | 0.187 | 0.187 | 0.750 |
| exact_transposition | inversion | 0.656 | 0.594 | 0.445 | 0.563 |
| exact_inversion | rotation | 0.844 | 0.094 | 0.070 | 0.562 |
| exact_inversion | reflection | 0.875 | 0.125 | 0.125 | 1.000 |
| exact_inversion | repetition | 0.594 | 0.312 | 0.219 | 0.375 |
| exact_inversion | transposition | 0.625 | 0.531 | 0.383 | 0.562 |
| exact_inversion | inversion | 0.656 | 0.531 | 0.398 | 0.562 |
| exact_motif | rotation | 0.875 | 0.000 | 0.000 | 0.000 |
| exact_motif | reflection | 0.875 | 0.000 | 0.000 | 0.000 |
| exact_motif | repetition | 0.875 | 0.000 | 0.000 | 0.000 |
| exact_motif | transposition | 0.563 | 0.292 | 0.187 | 0.222 |
| exact_motif | inversion | 0.818 | 0.049 | 0.045 | 0.052 |
| irregular | rotation | 0.576 | 0.524 | 0.343 | 0.698 |
| irregular | reflection | 0.571 | 0.645 | 0.425 | 0.686 |
| irregular | repetition | 0.250 | 0.716 | 0.216 | 0.914 |
| irregular | transposition | 0.600 | 0.782 | 0.536 | 0.884 |
| irregular | inversion | 0.665 | 0.694 | 0.526 | 0.897 |
| regular_then_break | rotation | 0.835 | 0.126 | 0.108 | 0.476 |
| regular_then_break | reflection | 0.847 | 0.213 | 0.194 | 0.543 |
| regular_then_break | repetition | 0.830 | 0.111 | 0.099 | 0.440 |
| regular_then_break | transposition | 0.581 | 0.364 | 0.243 | 0.479 |
| regular_then_break | inversion | 0.747 | 0.198 | 0.152 | 0.438 |

If mean C is high while mean D is low, `g` is established and preserved. High C and high D is a candidate break/transform of that `g`. Low C means we should not talk about breaking `g` yet.

### 3. Contextual predictors A–E vs mean-of-priors baseline

Mean-of-priors is labeled **BASELINE** only. A–E run independently:
A immediate repetition (`W_{t-1}`), B lag/periodicity, C AB/cycle,
D nearest-motif continuation, E transformation-aware necklace map.
Each row in `context_predictor_v2.csv` has predicted-structure error,
the predictor's own confidence, `C_t` from the baseline, and pattern type.

| predictor | role | pattern | mean D | mean own C | mean own B | mean baseline B |
| --- | --- | --- | --- | --- | --- | --- |
| mean_of_priors | baseline | baseline_mean_texture | 0.220 | 0.652 | 0.135 | 0.135 |
| previous_window | experimental | immediate_repetition | 0.270 | 0.516 | 0.085 | 0.171 |
| repeating_pattern | experimental | ab_cycle_period2 | 0.263 | 0.351 | 0.045 | 0.170 |
| nearest_motif | experimental | nearest_motif_continuation | 0.212 | 0.627 | 0.095 | 0.130 |
| periodicity_lag | experimental | lag_periodicity | 0.199 | 0.525 | 0.060 | 0.120 |
| transformation_aware | experimental | necklace_transform | 0.235 | 0.713 | 0.177 | 0.146 |

Lowest mean D on this synthetic mix: `periodicity_lag` (0.199). Nothing was auto-combined.

### 4. Structural boundary experiment v2

Re-run with the new predictors plus a pitch-distribution-change baseline.
Thresholds were **not** fitted to this small set. If F1 is still at or
below random / density, say so.

| piece | method | P | R | F1 | mean dist | n_pred |
| --- | --- | --- | --- | --- | --- | --- |
| verse_chorus | contextual_breaking | 1.000 | 0.333 | 0.500 | 7.333 | 1 |
| verse_chorus | note_density_change | 0.000 | 0.000 | 0.000 | 14.000 | 1 |
| verse_chorus | onset_density_change | 0.000 | 0.000 | 0.000 | 14.000 | 1 |
| verse_chorus | pitch_distribution_change | 1.000 | 1.000 | 1.000 | 2.000 | 3 |
| verse_chorus | random | 0.667 | 0.667 | 0.667 | 3.333 | 3 |
| verse_chorus | predictor:mean_of_priors | 1.000 | 0.333 | 0.500 | 7.333 | 1 |
| verse_chorus | predictor:previous_window | 1.000 | 1.000 | 1.000 | 2.000 | 3 |
| verse_chorus | predictor:repeating_pattern | 1.000 | 0.667 | 0.800 | 3.333 | 2 |
| verse_chorus | predictor:nearest_motif | 1.000 | 0.667 | 0.800 | 3.333 | 2 |
| verse_chorus | predictor:periodicity_lag | 1.000 | 0.667 | 0.800 | 3.333 | 2 |
| verse_chorus | predictor:transformation_aware | 1.000 | 0.667 | 0.800 | 3.333 | 2 |
| verse_chorus | predictor_ownC:mean_of_priors | 1.000 | 0.333 | 0.500 | 7.333 | 1 |
| verse_chorus | predictor_ownC:previous_window | 1.000 | 1.000 | 1.000 | 2.000 | 3 |
| verse_chorus | predictor_ownC:transformation_aware | 1.000 | 0.667 | 0.800 | 3.333 | 2 |
| aaab | contextual_breaking | 0.000 | 0.000 | 0.000 | 11.344 | 3 |
| aaab | note_density_change | 0.333 | 1.000 | 0.500 | 3.781 | 3 |
| aaab | onset_density_change | 0.333 | 1.000 | 0.500 | 3.781 | 3 |
| aaab | pitch_distribution_change | 1.000 | 1.000 | 1.000 | 3.781 | 1 |
| aaab | random | 0.250 | 1.000 | 0.400 | 3.781 | 4 |
| aaab | predictor:mean_of_priors | 0.000 | 0.000 | 0.000 | 11.344 | 1 |
| aaab | predictor:previous_window | 1.000 | 1.000 | 1.000 | 3.781 | 1 |
| aaab | predictor:repeating_pattern | 0.000 | 0.000 | 0.000 | 11.344 | 1 |
| aaab | predictor:nearest_motif | 0.000 | 0.000 | 0.000 | 11.344 | 1 |
| aaab | predictor:periodicity_lag | 1.000 | 1.000 | 1.000 | 3.781 | 1 |
| aaab | predictor:transformation_aware | 1.000 | 1.000 | 1.000 | 3.781 | 1 |
| aaab | predictor_ownC:mean_of_priors | 0.000 | 0.000 | 0.000 | 11.344 | 1 |
| aaab | predictor_ownC:previous_window | 1.000 | 1.000 | 1.000 | 3.781 | 1 |
| aaab | predictor_ownC:transformation_aware | 1.000 | 1.000 | 1.000 | 3.781 | 1 |
| groove_then_break | contextual_breaking | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | note_density_change | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | onset_density_change | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | pitch_distribution_change | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | random | 0.000 | 0.000 | 0.000 | 5.453 | 2 |
| groove_then_break | predictor:mean_of_priors | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor:previous_window | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor:repeating_pattern | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor:nearest_motif | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor:periodicity_lag | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor:transformation_aware | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor_ownC:mean_of_priors | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor_ownC:previous_window | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| groove_then_break | predictor_ownC:transformation_aware | 0.000 | 0.000 | 0.000 | 5.453 | 1 |
| arch | contextual_breaking | 1.000 | 0.500 | 0.667 | 1.000 | 2 |
| arch | note_density_change | 0.571 | 1.000 | 0.727 | 0.250 | 7 |
| arch | onset_density_change | 0.571 | 1.000 | 0.727 | 0.250 | 7 |
| arch | pitch_distribution_change | 0.667 | 0.500 | 0.571 | 1.000 | 3 |
| arch | random | 0.500 | 0.250 | 0.333 | 1.562 | 2 |
| arch | predictor:mean_of_priors | 1.000 | 0.250 | 0.400 | 2.438 | 1 |
| arch | predictor:previous_window | 0.667 | 0.500 | 0.571 | 1.000 | 3 |
| arch | predictor:repeating_pattern | 0.667 | 0.500 | 0.571 | 0.938 | 3 |
| arch | predictor:nearest_motif | 1.000 | 0.500 | 0.667 | 1.000 | 2 |
| arch | predictor:periodicity_lag | 1.000 | 0.250 | 0.400 | 2.438 | 1 |
| arch | predictor:transformation_aware | 1.000 | 0.500 | 0.667 | 1.438 | 2 |
| arch | predictor_ownC:mean_of_priors | 1.000 | 0.250 | 0.400 | 2.438 | 1 |
| arch | predictor_ownC:previous_window | 0.500 | 0.250 | 0.333 | 2.438 | 2 |
| arch | predictor_ownC:transformation_aware | 1.000 | 0.750 | 0.857 | 0.812 | 3 |
| abab | contextual_breaking | 1.000 | 0.429 | 0.600 | 1.857 | 3 |
| abab | note_density_change | 1.000 | 0.143 | 0.250 | 7.000 | 1 |
| abab | onset_density_change | 1.000 | 0.143 | 0.250 | 7.000 | 1 |
| abab | pitch_distribution_change | 1.000 | 1.000 | 1.000 | 1.000 | 7 |
| abab | random | 1.000 | 0.429 | 0.600 | 1.571 | 3 |
| abab | predictor:mean_of_priors | 1.000 | 0.429 | 0.600 | 1.857 | 3 |
| abab | predictor:previous_window | 1.000 | 0.429 | 0.600 | 1.857 | 3 |
| abab | predictor:repeating_pattern | 1.000 | 0.143 | 0.250 | 7.000 | 1 |
| abab | predictor:nearest_motif | 1.000 | 0.143 | 0.250 | 4.143 | 1 |
| abab | predictor:periodicity_lag | 1.000 | 0.143 | 0.250 | 4.143 | 1 |
| abab | predictor:transformation_aware | 1.000 | 0.143 | 0.250 | 7.000 | 1 |
| abab | predictor_ownC:mean_of_priors | 1.000 | 0.429 | 0.600 | 1.857 | 3 |
| abab | predictor_ownC:previous_window | 1.000 | 0.143 | 0.250 | 7.000 | 1 |
| abab | predictor_ownC:transformation_aware | 1.000 | 0.143 | 0.250 | 7.000 | 1 |
| no_boundary_ostinato | contextual_breaking | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | note_density_change | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | onset_density_change | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | pitch_distribution_change | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | random | 0.000 | 1.000 | 0.000 | NA | 2 |
| no_boundary_ostinato | predictor:mean_of_priors | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor:previous_window | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor:repeating_pattern | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor:nearest_motif | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor:periodicity_lag | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor:transformation_aware | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor_ownC:mean_of_priors | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor_ownC:previous_window | 0.000 | 1.000 | 0.000 | NA | 1 |
| no_boundary_ostinato | predictor_ownC:transformation_aware | 0.000 | 1.000 | 0.000 | NA | 1 |

Mean F1 across pieces: contextual=0.294, note-density=0.246, pitch-distribution-change=0.595, previous-window=0.529, transformation-aware=0.453, random=0.333.
**Still weak:** production `B_t` is not a section-boundary detector on this set. Do not overfit a threshold to six synthetic forms.

### 5. Multi-MIDI reliability diagnosis

Question: is score disagreement **intrinsic** (the construct is unstable)
or **arrangement/transcription sensitive** (MIDI diffs predict |Δscore|)?
Strata: high `match_score`, similar duration, pitched-majority, drums,
similar density / track count. ICC/CV stay; we add MIDI-diff correlations,
median within-|Δ|, rank stability, same-song vs different-song r.

Strongest MIDI-diff correlates of |Δscore| (Spearman, n_pairs≥5):

| score | MIDI diff | Spearman | Pearson | n |
| --- | --- | --- | --- | --- |
| contextual_breaking_mean | duration_beats | 0.806 | 0.546 | 81 |
| rhythmic_rotational_symmetry | onset_grid_error | 0.752 | 0.417 | 81 |
| rhythmic_rotational_symmetry | quantization | 0.752 | 0.417 | 81 |
| repetition_self_similarity | duration_beats | 0.737 | 0.315 | 81 |
| rhythmic_rotational_symmetry | n_drum | 0.726 | 0.646 | 81 |
| overall_rhythmic_symmetry | onset_grid_error | 0.702 | 0.373 | 81 |
| overall_rhythmic_symmetry | quantization | 0.702 | 0.373 | 81 |
| R_s | onset_grid_error | 0.702 | 0.373 | 81 |
| R_s | quantization | 0.702 | 0.373 | 81 |
| melodic_inversion_symmetry | n_channels | 0.699 | 0.511 | 81 |
| pitch_transpositional_symmetry | duration_beats | 0.693 | 0.288 | 81 |
| rhythmic_rotational_symmetry | n_channels | 0.693 | 0.574 | 81 |
| rhythmic_rotational_symmetry | n_programs | 0.692 | 0.557 | 81 |
| overall_rhythmic_symmetry | drum_fraction | 0.679 | 0.484 | 81 |
| overall_rhythmic_symmetry | pitched_coverage | 0.679 | 0.484 | 81 |
| overall_rhythmic_symmetry | coverage | 0.679 | 0.484 | 81 |
| R_s | drum_fraction | 0.679 | 0.484 | 81 |
| R_s | pitched_coverage | 0.679 | 0.484 | 81 |
| R_s | coverage | 0.679 | 0.484 | 81 |
| pitch_transpositional_symmetry | n_drum | 0.677 | 0.288 | 81 |
| rhythmic_rotational_symmetry | drum_fraction | 0.674 | 0.665 | 81 |
| rhythmic_rotational_symmetry | pitched_coverage | 0.674 | 0.665 | 81 |
| rhythmic_rotational_symmetry | coverage | 0.674 | 0.665 | 81 |
| pitch_inversion_symmetry | n_drum | 0.655 | 0.343 | 81 |
| overall_pitch_symmetry | pitch_range | 0.655 | 0.424 | 81 |

Top association: |Δ `contextual_breaking_mean`| vs `duration_beats` (Spearman=0.806, n=81).
Answer: **arrangement/transcription sensitive**, not a purely intrinsic unstable construct. Rhythm-necklace |Δ| tracks onset-grid error / quantization, drum load, and channel/program diffs (Spearman ~0.7). Form repetition is more stable as a song trait (ICC ~0.83) but its within-song rank order is still shaky. Song-level `P_s` rank stability is ~0 even in the high-match stratum. Similar-duration slices can inflate necklace ICC; that is a duration-arrangement confound, not a reason to treat `R_s` as a recording fingerprint. Slice remains an L-prefix convenience sample — not a census of LMD-matched.

Stratified ICC (headline features):

| stratum | feature | ICC | median within\|Δ\| | rank stability | n |
| --- | --- | --- | --- | --- | --- |
| all | rhythmic_rotational_symmetry | 0.245 | 0.0205 | 0.294 | 16.0 |
| all | rhythmic_reflection_symmetry | 0.450 | 0.0298 | 0.671 | 16.0 |
| all | pitch_transpositional_symmetry | 0.595 | 0.0262 | 0.641 | 16.0 |
| all | repetition_self_similarity | 0.833 | 0.0057 | 0.188 | 16.0 |
| all | overall_rhythmic_symmetry | 0.400 | 0.0457 | 0.703 | 16.0 |
| all | overall_pitch_symmetry | 0.326 | 0.0255 | 0.044 | 16.0 |
| all | melodic_transposition_symmetry | 0.324 | 0.0157 | 0.438 | 16.0 |
| all | R_s | 0.400 | 0.0457 | 0.703 | 16.0 |
| all | P_s | 0.326 | 0.0255 | 0.044 | 16.0 |
| high_match | rhythmic_rotational_symmetry | 0.261 | 0.0230 | 0.266 | 12.0 |
| high_match | rhythmic_reflection_symmetry | 0.544 | 0.0282 | 0.832 | 12.0 |
| high_match | pitch_transpositional_symmetry | 0.558 | 0.0307 | 0.650 | 12.0 |
| high_match | repetition_self_similarity | 0.825 | 0.0094 | 0.126 | 12.0 |
| high_match | overall_rhythmic_symmetry | 0.484 | 0.0457 | 0.706 | 12.0 |
| high_match | overall_pitch_symmetry | 0.414 | 0.0203 | 0.000 | 12.0 |
| high_match | melodic_transposition_symmetry | 0.574 | 0.0183 | 0.524 | 12.0 |
| high_match | R_s | 0.484 | 0.0457 | 0.706 | 12.0 |
| high_match | P_s | 0.414 | 0.0203 | 0.000 | 12.0 |
| similar_duration | rhythmic_rotational_symmetry | 0.855 | 0.0198 | 0.943 | 6.0 |
| similar_duration | rhythmic_reflection_symmetry | 0.580 | 0.0246 | 0.200 | 6.0 |
| similar_duration | pitch_transpositional_symmetry | 0.857 | 0.0091 | 0.886 | 6.0 |
| similar_duration | repetition_self_similarity | 0.994 | 0.0014 | 0.943 | 6.0 |
| similar_duration | overall_rhythmic_symmetry | 0.456 | 0.0407 | 0.771 | 6.0 |
| similar_duration | overall_pitch_symmetry | -0.036 | 0.0351 | -0.200 | 6.0 |
| similar_duration | melodic_transposition_symmetry | -0.066 | 0.0117 | 0.486 | 6.0 |
| similar_duration | R_s | 0.456 | 0.0407 | 0.771 | 6.0 |
| similar_duration | P_s | -0.036 | 0.0351 | -0.200 | 6.0 |
| pitched_majority | rhythmic_rotational_symmetry | NA | 0.0205 | NA | 1.0 |
| pitched_majority | rhythmic_reflection_symmetry | NA | 0.0165 | NA | 1.0 |
| pitched_majority | pitch_transpositional_symmetry | NA | 0.0257 | NA | 1.0 |
| pitched_majority | repetition_self_similarity | NA | 0.0001 | NA | 1.0 |
| pitched_majority | overall_rhythmic_symmetry | NA | 0.0013 | NA | 1.0 |
| pitched_majority | overall_pitch_symmetry | NA | 0.1275 | NA | 1.0 |
| pitched_majority | melodic_transposition_symmetry | NA | 0.0086 | NA | 1.0 |
| pitched_majority | R_s | NA | 0.0013 | NA | 1.0 |
| pitched_majority | P_s | NA | 0.1275 | NA | 1.0 |

Rhythm overall ICC all=0.400, pitched-majority=NA, high-match=0.484.

### 6–7. De-emphasize `R_s`/`P_s`; diagnose IOI palindrome dominance

Primary object is the component vector. `R_s`/`P_s` stay for backward
compatibility. Exploratory recombinations (z-scored equal weight, median,
reliability-weighted) are **not adopted**.

| block | feature | Pearson vs R_s | std | range | note |
| --- | --- | --- | --- | --- | --- |
| component_moments | rhythmic_rotational_symmetry | 0.442 | 0.097 | 0.720 |  |
| component_moments | rhythmic_reflection_symmetry | 0.528 | 0.065 | 0.419 |  |
| component_moments | ioi_palindrome_symmetry | 0.907 | 0.288 | 1.000 |  |
| recombination | zscored_equal_weight | 0.871 | NA | NA | exploratory; not adopted |
| recombination | raw_equal_weight | 1.000 | NA | NA | should match R_s (algebraic) |
| recombination | component_median | 0.555 | NA | NA | exploratory; not adopted |
| recombination | reliability_weighted | 0.996 | NA | NA | exploratory; not adopted |
| leave_one_out | mean_rotation_reflection_only | 0.537 | NA | NA | If this drops a lot vs IOI, R_s is IOI-dominated |

`R_s` vs IOI palindrome: Pearson=0.907. If this stays ~0.9 while rotation/reflection contribute less after equal-weight averaging, `R_s` is an IOI-dominated alias, not a balanced rhythm-symmetry summary. Report components; do not replace `R_s` silently.

`R_s` vs mean(rotation, reflection) only: Pearson=0.537.

### 8–9. Targeted perturbations and accidental symmetry

Each perturbation aims at one `g`. Expect `S_g` to fall. Other scores
may *rise* — recorded as accidental symmetry (`target_destroyed`, deltas),
not as bugs.

| target g | metric | before | after | Δ | destroyed? | accidental rises |
| --- | --- | --- | --- | --- | --- | --- |
| rotation | rhythmic_rotational_symmetry | 1.000 | 0.938 | -0.062 | yes | — |
| reflection | rhythmic_reflection_symmetry | 1.000 | 0.800 | -0.200 | yes | pitch_transpositional_symmetry:+0.111 |
| repetition | repetition_self_similarity | 1.000 | 0.889 | -0.111 | yes | pitch_transpositional_symmetry:+0.094 |
| transposition | melodic_transposition_symmetry | 0.905 | 0.755 | -0.150 | yes | melodic_inversion_symmetry:+0.056 |
| inversion | melodic_inversion_symmetry | 1.000 | 0.833 | -0.167 | yes | pitch_transpositional_symmetry:+0.062 |

Targets destroyed: 5/5. Accidental rises recorded: 4.

### 10. State representation and heuristic labels

`S_t` is the named component vector (rhythm necklace, IOI palindrome,
distributional PC, sequential melody, contour, phrase, repetition).
`B_t` is `(B_rotation, B_reflection, B_repetition, B_transposition, B_inversion, …)`
with `C` and `D` stored beside each. `z` is a projection for old plots.

Heuristic labels (unfitted thresholds: C≥0.55 established; D<0.20 preserved;
D<0.45 weakened; else broken; `transformed` if another group has low D):
preserved / weakened / broken / transformed / new_established.

Dominant window labels on synthetic fixtures: broken=9, preserved=9, transformed=42, weakened=12.
See `symmetry_transition_examples.csv` for per-group labels.
Unfitted heuristics over-call `transformed` on this 8-window mix; labels are display-only.

### Classification table

| measurement | construct | impl summary | synthetic | perturbation | multi-MIDI | sensitivity | recommendation |
| --- | --- | --- | --- | --- | --- | --- | --- |
| rhythmic_rotational_symmetry | beat-class necklace rotation | 16-bin circular residual, non-zero shift | perfect rotation high vs broken | target drop | ICC=0.245 | bin count / drums affect bins | KEEP construct; PROMISING/REDESIGN as song trait (arrangement-sensitive) |
| rhythmic_reflection_symmetry | beat-class necklace reflection | 16-bin circular reflection residual | perfect > broken reflection | target drop | ICC=0.450 | same as rotation | KEEP construct; mixed song-trait ICC |
| ioi_palindrome_symmetry | whole-span IOI retrograde | L1 of IOIs vs reverse | tracks palindrome contours | edits of timing move it | ICC=0.386 | dominates R_s (r≈0.9) | STRONG/KEEP as component; do not let it stand for “rhythm symmetry” |
| pitch_class_transposition_distribution_similarity | PC-histogram necklace rotation (NOT a sequence) | alias of pitch_transpositional_symmetry | whole-tone max; shuffle still high | not a sequential target | ICC=0.595 | polyphony/drums excluded from PC | KEEP under the renamed construct; WEAK/DROP as “melodic transposition” |
| pitch_class_inversion_distribution_similarity | PC-histogram necklace reflection | alias of pitch_inversion_symmetry | diatonic high; trichord low | not a sequential target | ICC=0.403 | same | KEEP under the renamed construct; WEAK/DROP as “I inverted the tune” |
| melodic_transposition_symmetry | ordered PC sequence, best k≠0 | halves/lag ≥ n/2; score, k, n, confidence | exact≈max; one<exact; shuffle fails | target drop | ICC=0.324 | melody contour / 1/32 quantize | PROMISING/REDESIGN (keep sequential; not in R_s/P_s yet) |
| melodic_inversion_symmetry | ordered PC sequence, best axis a | y_i ≈ a−x_i; score, axis, n, confidence | exact invert high vs broken | target drop | ICC=0.744 | same contour source | PROMISING/REDESIGN |
| sequential_contour_symmetry | MIDI-pitch retrograde / RI palindrome | already in P_s (1/3) | invert_seq check in Part A | contour edits | ICC=0.315 | onset quantize 1/32 | KEEP as contour palindrome; not sequential T/I |
| repetition_self_similarity | chroma window AA / ABA / lag | cosine of form windows | AAAA vs AAAB when chroma sees B | last-statement pitch edit | ICC=0.833 | window K / scale | PROMISING/REDESIGN (scale-dependent; chroma-only) |
| temporal_phrase_reflection_symmetry | chroma arch / retrograde of material | mean cosine i vs K−1−i | arch form | noisy to local edits | ICC=0.820 | K mapping | PROMISING/REDESIGN |
| R_s / overall_rhythmic_symmetry | equal-weight mean of 3 rhythm parts | unchanged recipe; compat only | follows IOI more than necklace | mixed | ICC=0.400 | inherits IOI range | WEAK/DROP as primary; KEEP as compat alias of the vector mean |
| P_s / overall_pitch_symmetry | equal-weight mean of 3 pitch parts | does not include new sequential T/I | mixes necklace + contour | mixed | ICC=0.326 | poor song-trait ICC previously | WEAK/DROP as primary; KEEP as compat |
| production B_t (mean-of-priors) | C_t · D(W_t, mean priors) | baseline; labeled as such | groove-then-break > AAAA | not monotone in raw noise | ICC=0.648 | window K | KEEP as BASELINE only; WEAK/DROP as boundary detector |
| B_g,t vector | per-group C, D, B=C·D | rotation/reflection/repetition/T/I | see transformation_breaking.csv | targeted g | not yet a song trait | needs more than 8 windows | PROMISING/REDESIGN (do not collapse) |
| predictors A–E | immediate / lag / AB / motif / transform | independent; own C and D | AB beats mean on ABAB | n/a | n/a | hallucinates period on through-composed | PROMISING/REDESIGN; never auto-combine |
| heuristic preserved/transformed/broken | label from (C_g, D_g) | unfitted thresholds 0.55 / 0.20 / 0.45 | examples in CSV | n/a | n/a | thresholds not fitted | PROMISING/REDESIGN as display only |
| n_major_breaking_events / local series | runs of internal+partner breaking ≥0.5 | Part 1 metrics 12–15 | event_max vs irregular still weak | n/a | ICC=0.947 | threshold 0.5 | WEAK/DROP as “the chorus started” |

Honest negatives kept: sequential pitch was the missing object;
distributional PC names were overclaims and are now aliases;
`B_t` still does not find structural boundaries; `R_s` is IOI-heavy;
multi-MIDI ICC on this L-prefix slice is still poor for song-level `P_s`.
Part 1 production remains usable: 15 keys, extract schema 0.6, Shiny catalog.

