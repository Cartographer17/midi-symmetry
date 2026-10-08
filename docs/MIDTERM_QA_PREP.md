# Midterm question prep

Answers match the code and the committed tables on current `main`. Numbers below are the ones `analysis/midterm/midterm_eda.R` wrote, or the committed CSV strings those tables copy. Do not upgrade a heuristic into a fitted result in the room.

## What exactly is one row of your dataset?

Say which table.

- **`analysis/features/songs.csv`:** one MSD track row. The sampler selected one MIDI path per track, but the file has 2,481 MSD track rows with 2,307 distinct MIDI hashes. The row holds song-level symmetry summaries and the joined metadata. It does not hold local \(S_t\). Do not call these rows 2,481 unique MIDI files.
- **`analysis/features/windows.csv`:** one equal-time window of one of those files. 29,748 rows. Production necklace scores and generic breaking, not the five local \(S_t\) scores.
- **`analysis/validation/symmetry_states.csv`:** one window of one example timeline. 104 rows, 13 timelines, 8 windows each. The transition file has the same 104 windows.
- A **note** is not a committed row. It exists only inside `parse_midi`.

## Why are there 2481 track rows but only 2307 distinct MIDI files?

The sample was drawn by MSD track: one selected MIDI path per track, the highest match score, with MD5 as the tie-break. `songs.csv` therefore has 2,481 MSD track rows and 2,481 distinct `msd_track_id` values. Those rows contain only 2,307 distinct `midi_md5` values. 147 hashes appear on more than one row. The same MIDI file can be the best match for more than one MSD track, so identical MIDI-derived structural values can receive more than one track-level observation.

The primary H3 result stays the 2,481 track rows. A separate table, `analysis/midterm/tables/h3_unique_midi_sensitivity.csv`, keeps one deterministic representative per hash (smallest `song_id`, then smallest `msd_track_id`). Before that step, all 147 repeated hashes had identical values on both `rhythmic_rotational_symmetry` and `pitch_transpositional_symmetry` (0 groups disagreed). Deduplicated \(N = 2307\), Pearson \(r = -0.000264208929689667\), Spearman \(\rho = 0.01910274966408832\). Absolute differences from the primary estimates are 174 rows, \(6.54201 \times 10^{-3}\) in Pearson, and \(4.98458 \times 10^{-4}\) in Spearman. That check does not replace the primary correlation.

## What did you download versus what did you derive?

Downloaded or joined, then stored: LMD-matched MIDI, the MSD track link and `match_scores.json` confidence, and the optional Echo Nest, Taste Profile, and tagtraum fields. The sampling frame recorded in `analysis/features/manifest.json` is 31,034 tracks and 116,189 MIDI files. The draw is 2,500 tracks, seed `20260914`.

Derived by the Python package, and already written to CSV: notes in memory, 16-bin rhythm histograms, 12-bin pitch-class histograms, the top-voice contour, window scores, song-level scores, support flags, active sets, and factorized transitions. The midterm R script does not derive those again. It only reads the CSVs. Shiny does not derive them either.

## Why 16 rhythm bins?

`BEAT_CLASS_BINS = 16` in `src/midi_symmetry/rhythm.py`. It is a fixed choice, not a fitted resolution. The bin is `int((onset % bar) / bar * bins)`, so the cut is truncation, not the nearest bin. In 4/4 each bin is one sixteenth of the bar. In 3/4 the bar is still split into sixteen equal pieces of that bar. Sixteen is enough to see a quarter-note grid as every fourth bin, and coarse enough to glue nearby attacks into one bin. A sensitivity sweep over other bin counts exists and does not change this production value.

## Why pitch class mod 12?

`Note.pitch_class` is `pitch % 12`. MIDI pitch numbers already encode the chromatic scale as 12 semitones per octave. Mod 12 drops octave. A C major chord and the same chord an octave higher land in the same histogram bins. Transposition \(k\) runs through \(0,\ldots,11\). \(k = 0\) is the identity. The state code does not call that identity a transposition; that case is repetition, and the transposition score is set to 0 when the winning ordered shift is 0.

## What is the top-voice contour?

`melody_contour` in `src/midi_symmetry/notes.py`. Drums are dropped. Onsets are quantized to 1/32 beat. At each quantized onset the function keeps the highest MIDI pitch. `pitch_class_sequence` then reduces that line to pitch classes. Inner voices never enter \(k\) or the inversion axis. “Melody” in the source column means this top-voice route, not a claim that a listener would call the line the melody.

## What are rotation, reflection, transposition, inversion, and repetition here?

All five are scores in \([0, 1]\), not listening labels.

- **Rotation (occupy).** How well the 16-bin beat-class histogram matches a non-zero circular shift of itself. The do-nothing shift is excluded.
- **Reflection (occupy).** How well that same histogram matches a flip \(I_a(p) = (a - p) \bmod 16\).
- **Repetition (continuation).** How similar this window’s chroma is to the previous window’s chroma (cosine). It is not a group element. There is no previous window at index 0, so the score is 0 there.
- **Transposition (continuation).** The stronger of two candidates: an ordered top-voice shift \(T_k(x) = x + k \pmod{12}\), and a non-zero rotation of the chroma histogram. The stored `S_transposition` is that raw winner. Identity \(k = 0\) is not called transposition.
- **Inversion (continuation).** The same split for an axis: ordered \(I_a(x) = a - x \pmod{12}\), or a chroma reflection.

Song-level `pitch_transpositional_symmetry` is pitch-class transposition distribution similarity: the canonical name `pitch_class_transposition_distribution_similarity`, equal to one minus the circular rotation break of the 12-bin pitch-class histogram. It is not this local continuation score. Use the full song-level name wherever the two could be confused.

## Why separate occupy from continuation?

They answer different questions. Occupy asks what symmetries the current window’s own rhythm histogram has. Continuation asks how this window relates to the previous one. A steady bar can keep a high rotation score while the pitch line transposes. On `preservation_aaaa` and `transform_sequence`, windows 1–7 both have occupy actives `rotation,reflection` at scores 1.0. Their active continuations differ: `repetition,inversion` versus `transposition,inversion` (`analysis/midterm/tables/h1_example_windows.csv`).

## What does “support” mean?

Support is a gate on whether there is enough material for a score to become active. It is not a second musical score, and it is not proof that a listener hears a sequence.

Current Policy B, in `_transform_support`:

- **Melody route:** alignment length \(n \ge 3\), confidence \(\ge 0.50\), and at least two exact matches (\(n \times \text{confidence} \ge 2\)).
- **Chroma route:** pitched chroma energy in both windows, and at least three occupied pitch classes in each.
- **Rotation and reflection:** positive rhythm energy, at least three distinct onsets, and at least three occupied beat classes.

The raw score is still stored when support fails.

## Why can the raw source differ from the activation source?

The raw source is whichever route scored higher before support: `melody` (ordered top voice) or `chroma` (pitch-class histogram). Policy B then keeps the higher fit among routes that pass support. If the numerical winner fails support and the other route passes, the activation source is the other route. If neither passes, the activation source is `none`.

Worked row: `rotation_to_reflection` window 3. `S_transposition = 0.9284766908852594` from `source_transposition = chroma` with `transposition_k = 3`. `transposition_activation_source = melody` and `transposition_activation_fit = 0.8571428571428572`. The same split holds for inversion (raw axis 11, chroma; activation melody). Support reason: `eligible:melody`.

## Why is `transposition_k` sometimes not the active supported parameter?

`transposition_k` is always the parameter of the raw-best route (`source_transposition`). It is the parameter of the route Policy B activated only when `source_transposition` equals `transposition_activation_source` and that source is not `none`. The same rule applies to `inversion_axis`.

On window 3 of `rotation_to_reflection`, \(k = 3\) fails that test. The active continuation still includes transposition, because the melody activation fit 0.8571428571428572 is at least 0.70 and melody support passed. The active parameter is the melody route’s parameter, which is not the stored \(k\).

A second, different case: `preservation_aaaa` windows 1–7 have \(k = 2\), and both sources are `chroma`, so \(k\) does name the activation route. The activation fit is 0.6666666666666669, below 0.70, so transposition is not in `transform_actives`. Matching sources are not the same thing as clearing 0.70.

## What does `ACTIVE_MIN = 0.70` mean, and was that threshold fitted?

It means a supported group is active when the score presented to `_soft_actives` is at least 0.70. For transposition and inversion that score is the Policy B activation fit, not automatically the raw `S_*` column. Several groups may pass. None may pass.

It was **not fitted**. `src/midi_symmetry/thresholds.py` says the named thresholds are documented, not fitted. `symmetry_state.py` says the same. The validation suite does not estimate 0.70. `threshold_sweep.py` can rerun the synthetic cases on a grid around 0.70; that sweep does not replace the constant. The 23/23 synthetic oracle was not used to choose it. `BROKEN_MAX = 0.45` sits in the same file and is not read by the classifier.

## What is the difference between \(S_t\) and \(R_s\) / \(P_s\)?

\(S_t\) is the local five-vector on one window: rotation, reflection, repetition, transposition, inversion. It exists on the 104 example-timeline rows.

\(R_s\) (`overall_rhythmic_symmetry`) is a song-level equal-weight mean of beat-class rotation, beat-class reflection, and the IOI palindrome. \(P_s\) (`overall_pitch_symmetry`) is a song-level mean of pitch-class transposition distribution similarity, pitch-class inversion distribution similarity, and the sequential contour. Ordered melodic transposition and inversion are not inside \(P_s\). \(R_b = 1 - R_s\) and \(P_b = 1 - P_s\) by construction. On the 2,481 MSD track rows the maximum of \(|R_b - (1 - R_s)|\) is 0.

## Why is `transition_type` now legacy / compatibility?

Step 11 writes two descriptions first: occupy, and continuation. Each has an establishment change and a membership change, plus kept, lost, and gained names. Only after that does `_build_transitions` project one word, `transition_type`, from the continuation sets, with a narrow occupy override. Recovery time, material recovered, temporary break, regime change, and break duration are still computed from that word. The Transitions tab labels the word **Legacy / compatibility**.

The word can hide a split the two blocks show. On `rotation_to_reflection` window 3 the word is `transform`, while occupy is `lost` / `contracted` and continuation is `remains_established` / `partial_reconfiguration`. On `break_aaab` window 6 the word is `breaking`, while occupy membership is `none` and continuation membership is `contracted`.

## What does Module 3 actually analyze?

The **Across songs** tab. Input is `analysis/features/songs.csv` (2,481 MSD track rows with 2,307 distinct MIDI hashes). The user picks two numeric structural columns. The output is a scatter with Pearson \(r\), Spearman rho, and \(N\), plus a warning when the pair is an algebraic identity. It does not fit a new regression, and the picker excludes popularity fields. The midterm scatter’s pitch axis is pitch-class transposition distribution similarity (`pitch_transpositional_symmetry`), not local `S_transposition`.

The legacy **Popularity analysis** tab is a different plot: one of the 15 production scores against a popularity field, using `analysis/popularity/correlations.csv`. Studies A–I are precomputed tables. Module 3 is not a general claim about local \(S_t\) rates, because those columns are not on `songs.csv`.

## What does \(r = -1\) for \(R_b\) versus \(R_s\) mean?

It means the two columns are the same measurement written as complements. \(R_b\) is defined as \(1 - R_s\). On all 2,481 MSD track rows the maximum absolute gap from that definition is 0. Spearman’s rho is −1. The computed Pearson prints as −0.9999999999999999 because of floating-point centering. The figure is titled **Algebraic identity, not a discovery.** The same kind of identity holds for \(P_b\) and \(P_s\), and for `rhythmic_symmetry_breaking` with `overall_rhythmic_symmetry`.

## Does this measure what listeners perceive?

The repository does not contain a listening study. The scores are mathematical fits: histogram residuals, chroma cosine, and circular distance on a top-voice line. The 23/23 result in `analysis/validation/VALIDATION_FINDINGS.md` is a synthetic compatibility oracle. Several of its checks inspect legacy `transition_type`. The findings text says that count does not validate the Step 11 representation and is not general musical or perceptual validation. Support eligibility is a gate on activation. It is not independent evidence that a passage is musically a sequence.

## Can this prove symmetry causes popularity?

No. The design is an observational join with missing outcomes. In `analysis/popularity/correlations.csv`, the largest \(|r|\) against `song_hotttnesss` is 0.0322781 (\(N = 1306\), FDR \(p = 0.852666\), OLS \(R^2 = 0.00104188\)), and that value is shared by `pitch_symmetry_breaking` and `overall_pitch_symmetry` because one is 1 minus the other. The largest \(|r|\) in that 15-metric file is 0.0725272 (`temporal_phrase_reflection_symmetry` versus `artist_familiarity`, \(N = 2480\), FDR \(p = 0.00448807\), \(R^2 = 0.00526019\)). For each popularity field, that largest \(|r|\) is the largest observed \(|r|\) among the 15 precomputed metrics. It is a descriptive ceiling, not a selected predictive model or a confirmatory effect. The studies write-up, which also includes contextual-breaking features, still reports small correlations (the largest \(|r|\) it quotes against artist familiarity is −0.08627888385722247, \(N = 2480\)). A small correlation, even with a small FDR, is not a causal effect of symmetry on popularity.

## Can users upload MIDI right now?

One MIDI file, yes. Choose **Uploaded MIDI**, then one `.mid` or `.midi` file. The app copies it into a session temporary directory and runs `midi-symmetry state-export` (`system2`, separate arguments). That command calls the existing `parse_midi`, `analyze_notes`, and `analyze_state_series` once, with `n_windows = 8` and `beats_per_bar` from the parse. Symmetry state and Transitions then read those session tables. Across songs draws the file as an overlay and leaves corpus N, Pearson \(r\), and Spearman rho on the original 2,481 rows. Downloads are `uploaded_song_summary.csv`, `uploaded_symmetry_states.csv`, `uploaded_symmetry_transitions.csv`, and a ZIP that also contains `manifest.json`.

The built-in examples are unchanged: the 13 `song_id` values in `symmetry_states.csv`. Summary-table upload is not implemented. Batch MIDI upload is not implemented. An upload is not written into `analysis/` or `shiny/data/`, and it is not joined to MSD popularity, Taste Profile, or tagtraum. The Python command has to be available in the environment that runs Shiny (`midi-symmetry`, or `python3 -m midi_symmetry`). That path was verified locally. Cloud deployment is not claimed.

## What are the main limitations?

- Local results are 13 example timelines. Three real MIDI files in that set are still three files.
- `songs.csv` has no \(S_t\) and no Step 11 fields, so H2 has no rate in the 2,481 MSD track rows.
- The primary across-song analysis uses MSD track rows. Because some track rows share the same MIDI hash, identical MIDI-derived structural values can receive more than one track-level observation. A unique-MIDI sensitivity analysis is reported separately.
- Thresholds and support cuts are documented defaults, not fitted.
- There is no listener validation. The 23/23 oracle does not supply it.
- Popularity fields are missing for many track rows (song hotttnesss 1,306 / 2,481; Taste Profile 951 / 2,481), and the correlations are small.
- Genre is labeled for 762 tracks. The app has no genre filter.
- 1,133 rows have `year <= 0`. That value is missing/unknown. It is not a historical year and is not analyzed as a numeric year.
- \(R_s\) and \(P_s\) are compatibility averages. Ordered melodic transposition is outside \(P_s\).
- LMD-matched is a transcription corpus, not a census of MSD, and not audio.
- The app can score one MIDI file the user supplies, for the current session only, with the fixed defaults. It cannot score a batch, and it cannot accept a summary table.
