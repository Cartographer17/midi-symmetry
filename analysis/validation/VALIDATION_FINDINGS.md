# Validation findings

This is a **validity** check of the current Part 1 measurements, not a
larger corpus study and not the start of Part 2 deep learning.
Production feature definitions, CLI, `songs.csv` / `windows.csv`, and
Shiny are unchanged. Experimental predictors and surprise scores are
compared *beside* the mean-of-prior-windows baseline and are not mixed in.

Seed: `20260915`. Schema: production extract remains 0.6;
validation outputs live only under `analysis/validation/`.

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

LMD multi-MIDI: scored 16 songs / 58 MIDIs from streamed_lmd_matched_tar (tar-order slice; folder letters L; ≤4 MIDIs/track).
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
| R_s | 0.400 | 0.0048 | 0.0059 | 0.0786 | 0.0975 | 1.241 |
| P_s | 0.326 | 0.0026 | 0.0026 | 0.0543 | 0.0598 | 1.100 |
| contextual_breaking_mean | 0.648 | 0.0003 | 0.0008 | 0.0169 | 0.0288 | 1.707 |
| contextual_breaking_max | 0.442 | 0.0032 | 0.0044 | 0.0551 | 0.0776 | 1.407 |
| mean_established_pattern_confidence | 0.481 | 0.0001 | 0.0002 | 0.0103 | 0.0139 | 1.357 |

ICC < 0.4 (unreliable as a song trait on this sample): rhythmic_rotational_symmetry, overall_pitch_symmetry, pitch_symmetry_breaking, combined_rhythm_pitch_breaking, ioi_palindrome_symmetry, sequential_contour_symmetry, P_s.
ICC ≥ 0.7: temporal_phrase_reflection_symmetry, repetition_self_similarity, average_breaking_strength, n_major_breaking_events.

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
| verse_chorus | random | 0.667 | 0.667 | 0.667 | 3.333 |
| verse_chorus | predictor:mean_of_priors | 1.000 | 0.333 | 0.500 | 7.333 |
| aaab | contextual_breaking | 0.000 | 0.000 | 0.000 | 11.344 |
| aaab | note_density_change | 0.333 | 1.000 | 0.500 | 3.781 |
| aaab | onset_density_change | 0.333 | 1.000 | 0.500 | 3.781 |
| aaab | random | 0.250 | 1.000 | 0.400 | 3.781 |
| aaab | predictor:mean_of_priors | 0.000 | 0.000 | 0.000 | 11.344 |
| groove_then_break | contextual_breaking | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | note_density_change | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | onset_density_change | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | random | 0.000 | 0.000 | 0.000 | 5.453 |
| groove_then_break | predictor:mean_of_priors | 0.000 | 0.000 | 0.000 | 5.453 |
| arch | contextual_breaking | 1.000 | 0.500 | 0.667 | 1.000 |
| arch | note_density_change | 0.571 | 1.000 | 0.727 | 0.250 |
| arch | onset_density_change | 0.571 | 1.000 | 0.727 | 0.250 |
| arch | random | 0.500 | 0.250 | 0.333 | 1.562 |
| arch | predictor:mean_of_priors | 1.000 | 0.250 | 0.400 | 2.438 |
| abab | contextual_breaking | 1.000 | 0.429 | 0.600 | 1.857 |
| abab | note_density_change | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | onset_density_change | 1.000 | 0.143 | 0.250 | 7.000 |
| abab | random | 1.000 | 0.429 | 0.600 | 1.571 |
| abab | predictor:mean_of_priors | 1.000 | 0.429 | 0.600 | 1.857 |
| no_boundary_ostinato | contextual_breaking | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | note_density_change | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | onset_density_change | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | random | 0.000 | 1.000 | 0.000 | NA |
| no_boundary_ostinato | predictor:mean_of_priors | 0.000 | 1.000 | 0.000 | NA |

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

