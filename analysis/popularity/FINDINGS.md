# midi-symmetry scores vs MSD popularity

This is a **sample** analysis, not a population claim about all music.

- Analysis unit (this table): **msd_track** (N=2481)
- Unique MSD track ids: **2481**
- MIDI transcriptions scored (sensitivity table): **2481**

Several LMD files can match one MSD track. **Track-level mean scores** are the
inferential sample; transcription-level correlations are extra and anti-conservative.

## Popularity variables

MSD does not include Spotify streams. Echo Nest fields below are ~2010 buzz/recognition
proxies; Taste Profile ``play_count`` / ``log_play_count`` are song-level listening when joined.

- `song_hotttnesss`: N=1306 / 2481 — Track-level Echo Nest 'hotttnesss' (how much buzz the recording has). Closest MSD field to song popularity; often missing even in the summary HDF5.
- `artist_hotttnesss`: N=2481 / 2481 — Artist-level Echo Nest hotttnesss. More complete than song_hotttnesss; measures the artist rather than the recording.
- `artist_familiarity`: N=2480 / 2481 — Artist-level Echo Nest familiarity (how well-known the artist is). Related to popularity but closer to recognition than current buzz.
- `play_count`: N=951 / 2481 — Echo Nest Taste Profile train-set play count (sum of user–song triplets, ~2011). Song-level listening, not artist buzz. Heavy-tailed; prefer log_play_count for r.
- `n_listeners`: N=951 / 2481 — Number of Taste Profile users who played the song at least once (train triplets).
- `log_play_count`: N=951 / 2481 — log1p(play_count) from Taste Profile triplets. Song-level listening with compressed tail.

Primary target: **song_hotttnesss** and Taste Profile listening when N is large enough;
**artist_hotttnesss** is a secondary artist-level proxy. `artist_familiarity` is recognition.

## Method

- Pearson r and Spearman ρ between each of the 15 scores and each popularity field.
- Two-sided p-values via Fisher z transform.
- Bonferroni and Benjamini–Hochberg FDR within each popularity field (15 tests),
  plus FDR across all field×metric tests.
- OLS slope of popularity ~ score, and Pearson partial r controlling for MSD `year`
  when year > 0.
- Primary N is unique MSD tracks after averaging scores of matched MIDI files.

## Results

| popularity | metric | N | Pearson r | p | p (FDR within field) | Spearman ρ |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| song_hotttnesss | `rhythmic_rotational_symmetry` | 1306 | -0.023 | 0.399 | 0.853 | -0.031 |
| song_hotttnesss | `rhythmic_reflection_symmetry` | 1306 | 0.015 | 0.588 | 0.853 | 0.013 |
| song_hotttnesss | `pitch_transpositional_symmetry` | 1306 | -0.025 | 0.358 | 0.853 | -0.035 |
| song_hotttnesss | `pitch_inversion_symmetry` | 1306 | -0.031 | 0.269 | 0.853 | -0.028 |
| song_hotttnesss | `temporal_phrase_reflection_symmetry` | 1306 | -0.013 | 0.633 | 0.853 | -0.018 |
| song_hotttnesss | `repetition_self_similarity` | 1306 | 0.016 | 0.571 | 0.853 | -0.014 |
| song_hotttnesss | `overall_rhythmic_symmetry` | 1306 | 0.013 | 0.647 | 0.853 | 0.013 |
| song_hotttnesss | `overall_pitch_symmetry` | 1306 | -0.032 | 0.244 | 0.853 | -0.021 |
| song_hotttnesss | `rhythmic_symmetry_breaking` | 1306 | -0.013 | 0.647 | 0.853 | -0.013 |
| song_hotttnesss | `pitch_symmetry_breaking` | 1306 | 0.032 | 0.244 | 0.853 | 0.021 |
| song_hotttnesss | `combined_rhythm_pitch_breaking` | 1306 | 7.96e-03 | 0.774 | 0.853 | 2.35e-03 |
| song_hotttnesss | `average_breaking_strength` | 1306 | 5.14e-03 | 0.853 | 0.853 | 0.017 |
| song_hotttnesss | `maximum_breaking_strength` | 1306 | -6.32e-03 | 0.820 | 0.853 | 9.11e-03 |
| song_hotttnesss | `variance_breaking_strength` | 1306 | 7.99e-03 | 0.773 | 0.853 | -1.51e-03 |
| song_hotttnesss | `n_major_breaking_events` | 1306 | 0.017 | 0.534 | 0.853 | -3.81e-03 |
| artist_hotttnesss | `rhythmic_rotational_symmetry` | 2481 | -5.95e-04 | 0.976 | 0.976 | -0.012 |
| artist_hotttnesss | `rhythmic_reflection_symmetry` | 2481 | -6.82e-03 | 0.734 | 0.787 | 8.06e-03 |
| artist_hotttnesss | `pitch_transpositional_symmetry` | 2481 | 8.77e-03 | 0.662 | 0.764 | 7.16e-03 |
| artist_hotttnesss | `pitch_inversion_symmetry` | 2481 | 0.013 | 0.521 | 0.651 | 9.44e-03 |
| artist_hotttnesss | `temporal_phrase_reflection_symmetry` | 2481 | 0.049 | 0.014 | 0.103 | 0.020 |
| artist_hotttnesss | `repetition_self_similarity` | 2481 | 0.026 | 0.195 | 0.325 | -0.011 |
| artist_hotttnesss | `overall_rhythmic_symmetry` | 2481 | 0.029 | 0.147 | 0.275 | 0.034 |
| artist_hotttnesss | `overall_pitch_symmetry` | 2481 | 0.022 | 0.281 | 0.383 | 0.015 |
| artist_hotttnesss | `rhythmic_symmetry_breaking` | 2481 | -0.029 | 0.147 | 0.275 | -0.034 |
| artist_hotttnesss | `pitch_symmetry_breaking` | 2481 | -0.022 | 0.281 | 0.383 | -0.015 |
| artist_hotttnesss | `combined_rhythm_pitch_breaking` | 2481 | -0.036 | 0.076 | 0.190 | -0.038 |
| artist_hotttnesss | `average_breaking_strength` | 2481 | -0.046 | 0.023 | 0.113 | -0.025 |
| artist_hotttnesss | `maximum_breaking_strength` | 2481 | -0.043 | 0.034 | 0.121 | -0.017 |
| artist_hotttnesss | `variance_breaking_strength` | 2481 | -0.053 | 8.70e-03 | 0.103 | -0.012 |
| artist_hotttnesss | `n_major_breaking_events` | 2481 | -0.041 | 0.040 | 0.121 | -0.054 |
| artist_familiarity | `rhythmic_rotational_symmetry` | 2480 | 2.49e-03 | 0.901 | 0.901 | -0.019 |
| artist_familiarity | `rhythmic_reflection_symmetry` | 2480 | 0.020 | 0.318 | 0.477 | 0.018 |
| artist_familiarity | `pitch_transpositional_symmetry` | 2480 | -0.014 | 0.472 | 0.564 | -0.023 |
| artist_familiarity | `pitch_inversion_symmetry` | 2480 | -0.013 | 0.503 | 0.564 | -0.014 |
| artist_familiarity | `temporal_phrase_reflection_symmetry` | 2480 | 0.073 | 2.99e-04 | 4.49e-03 | 0.037 |
| artist_familiarity | `repetition_self_similarity` | 2480 | 0.040 | 0.047 | 0.078 | -0.011 |
| artist_familiarity | `overall_rhythmic_symmetry` | 2480 | 0.059 | 3.55e-03 | 0.013 | 0.050 |
| artist_familiarity | `overall_pitch_symmetry` | 2480 | 0.013 | 0.526 | 0.564 | -8.57e-05 |
| artist_familiarity | `rhythmic_symmetry_breaking` | 2480 | -0.059 | 3.55e-03 | 0.013 | -0.050 |
| artist_familiarity | `pitch_symmetry_breaking` | 2480 | -0.013 | 0.526 | 0.564 | 8.57e-05 |
| artist_familiarity | `combined_rhythm_pitch_breaking` | 2480 | -0.054 | 7.25e-03 | 0.017 | -0.044 |
| artist_familiarity | `average_breaking_strength` | 2480 | -0.063 | 1.82e-03 | 0.013 | -0.037 |
| artist_familiarity | `maximum_breaking_strength` | 2480 | -0.053 | 7.70e-03 | 0.017 | -0.021 |
| artist_familiarity | `variance_breaking_strength` | 2480 | -0.053 | 7.71e-03 | 0.017 | -9.69e-03 |
| artist_familiarity | `n_major_breaking_events` | 2480 | -0.041 | 0.041 | 0.076 | -0.055 |
| play_count | `rhythmic_rotational_symmetry` | 951 | -0.023 | 0.470 | 0.875 | -0.029 |
| play_count | `rhythmic_reflection_symmetry` | 951 | -0.027 | 0.407 | 0.875 | -0.014 |
| play_count | `pitch_transpositional_symmetry` | 951 | -1.20e-03 | 0.971 | 0.971 | -7.32e-03 |
| play_count | `pitch_inversion_symmetry` | 951 | -0.021 | 0.512 | 0.875 | 0.035 |
| play_count | `temporal_phrase_reflection_symmetry` | 951 | 0.030 | 0.355 | 0.875 | 2.58e-03 |
| play_count | `repetition_self_similarity` | 951 | -4.92e-03 | 0.880 | 0.971 | -0.055 |
| play_count | `overall_rhythmic_symmetry` | 951 | 0.021 | 0.516 | 0.875 | -5.14e-03 |
| play_count | `overall_pitch_symmetry` | 951 | 0.018 | 0.583 | 0.875 | -9.67e-03 |
| play_count | `rhythmic_symmetry_breaking` | 951 | -0.021 | 0.516 | 0.875 | 5.14e-03 |
| play_count | `pitch_symmetry_breaking` | 951 | -0.018 | 0.583 | 0.875 | 9.67e-03 |
| play_count | `combined_rhythm_pitch_breaking` | 951 | -0.027 | 0.403 | 0.875 | 9.02e-03 |
| play_count | `average_breaking_strength` | 951 | -0.012 | 0.711 | 0.969 | 5.53e-04 |
| play_count | `maximum_breaking_strength` | 951 | -8.41e-03 | 0.796 | 0.971 | 0.017 |
| play_count | `variance_breaking_strength` | 951 | 1.30e-03 | 0.968 | 0.971 | 0.029 |
| play_count | `n_major_breaking_events` | 951 | 0.023 | 0.473 | 0.875 | -0.020 |
| n_listeners | `rhythmic_rotational_symmetry` | 951 | -0.030 | 0.360 | 0.877 | -0.024 |
| n_listeners | `rhythmic_reflection_symmetry` | 951 | -0.031 | 0.337 | 0.877 | -9.22e-03 |
| n_listeners | `pitch_transpositional_symmetry` | 951 | -8.09e-03 | 0.803 | 0.927 | -8.92e-03 |
| n_listeners | `pitch_inversion_symmetry` | 951 | -0.021 | 0.526 | 0.877 | 0.035 |
| n_listeners | `temporal_phrase_reflection_symmetry` | 951 | 0.033 | 0.303 | 0.877 | 5.36e-03 |
| n_listeners | `repetition_self_similarity` | 951 | -4.26e-03 | 0.896 | 0.952 | -0.052 |
| n_listeners | `overall_rhythmic_symmetry` | 951 | 0.023 | 0.475 | 0.877 | 6.59e-03 |
| n_listeners | `overall_pitch_symmetry` | 951 | 0.018 | 0.584 | 0.877 | -9.01e-03 |
| n_listeners | `rhythmic_symmetry_breaking` | 951 | -0.023 | 0.475 | 0.877 | -6.59e-03 |
| n_listeners | `pitch_symmetry_breaking` | 951 | -0.018 | 0.584 | 0.877 | 9.01e-03 |
| n_listeners | `combined_rhythm_pitch_breaking` | 951 | -0.029 | 0.374 | 0.877 | 6.47e-04 |
| n_listeners | `average_breaking_strength` | 951 | -0.015 | 0.650 | 0.887 | -2.50e-03 |
| n_listeners | `maximum_breaking_strength` | 951 | -8.72e-03 | 0.788 | 0.927 | 0.013 |
| n_listeners | `variance_breaking_strength` | 951 | 1.95e-03 | 0.952 | 0.952 | 0.026 |
| n_listeners | `n_major_breaking_events` | 951 | 0.022 | 0.493 | 0.877 | -0.028 |
| log_play_count | `rhythmic_rotational_symmetry` | 951 | -0.029 | 0.374 | 0.975 | -0.029 |
| log_play_count | `rhythmic_reflection_symmetry` | 951 | -0.013 | 0.678 | 0.975 | -0.014 |
| log_play_count | `pitch_transpositional_symmetry` | 951 | 2.15e-03 | 0.947 | 0.975 | -7.32e-03 |
| log_play_count | `pitch_inversion_symmetry` | 951 | 0.033 | 0.306 | 0.975 | 0.035 |
| log_play_count | `temporal_phrase_reflection_symmetry` | 951 | 0.012 | 0.709 | 0.975 | 2.58e-03 |
| log_play_count | `repetition_self_similarity` | 951 | -0.027 | 0.411 | 0.975 | -0.055 |
| log_play_count | `overall_rhythmic_symmetry` | 951 | -5.49e-03 | 0.866 | 0.975 | -5.14e-03 |
| log_play_count | `overall_pitch_symmetry` | 951 | 9.75e-03 | 0.764 | 0.975 | -9.67e-03 |
| log_play_count | `rhythmic_symmetry_breaking` | 951 | 5.49e-03 | 0.866 | 0.975 | 5.14e-03 |
| log_play_count | `pitch_symmetry_breaking` | 951 | -9.75e-03 | 0.764 | 0.975 | 9.67e-03 |
| log_play_count | `combined_rhythm_pitch_breaking` | 951 | -1.00e-03 | 0.975 | 0.975 | 9.02e-03 |
| log_play_count | `average_breaking_strength` | 951 | 4.33e-03 | 0.894 | 0.975 | 5.53e-04 |
| log_play_count | `maximum_breaking_strength` | 951 | -7.62e-03 | 0.815 | 0.975 | 0.017 |
| log_play_count | `variance_breaking_strength` | 951 | 4.46e-03 | 0.891 | 0.975 | 0.029 |
| log_play_count | `n_major_breaking_events` | 951 | 9.17e-03 | 0.778 | 0.975 | -0.020 |

## What stands out

- `song_hotttnesss` (N=1306): strongest |Pearson r| is `pitch_symmetry_breaking` at r=0.032 (FDR p=0.853). 0 / 15 metrics are FDR < 0.05 within this field.
  No metric survives FDR 0.05; treat even the strongest r as exploratory.
- `artist_hotttnesss` (N=2481): strongest |Pearson r| is `variance_breaking_strength` at r=-0.053 (FDR p=0.103). 0 / 15 metrics are FDR < 0.05 within this field.
  No metric survives FDR 0.05; treat even the strongest r as exploratory.
- `artist_familiarity` (N=2480): strongest |Pearson r| is `temporal_phrase_reflection_symmetry` at r=0.073 (FDR p=4.49e-03). 7 / 15 metrics are FDR < 0.05 within this field.
- `play_count` (N=951): strongest |Pearson r| is `temporal_phrase_reflection_symmetry` at r=0.030 (FDR p=0.875). 0 / 15 metrics are FDR < 0.05 within this field.
  No metric survives FDR 0.05; treat even the strongest r as exploratory.
- `n_listeners` (N=951): strongest |Pearson r| is `temporal_phrase_reflection_symmetry` at r=0.033 (FDR p=0.877). 0 / 15 metrics are FDR < 0.05 within this field.
  No metric survives FDR 0.05; treat even the strongest r as exploratory.
- `log_play_count` (N=951): strongest |Pearson r| is `pitch_inversion_symmetry` at r=0.033 (FDR p=0.975). 0 / 15 metrics are FDR < 0.05 within this field.
  No metric survives FDR 0.05; treat even the strongest r as exploratory.

## Caveats

- LMD-matched is already a biased slice: MIDI transcriptions exist for songs that
  someone wrote out, which skews toward Western pop/rock and well-known catalogs.
- MSD hotttnesss/familiarity are Echo Nest estimates from ~2010, not current streams.
- Multiple MIDI files can match one MSD track; rows are transcription-level unless
  aggregated.
- Matching itself uses DTW confidence; weakly matched files can pair a MIDI to the
  wrong recording.
- `overall_*` scores are averages of component symmetries, and `*_symmetry_breaking`
  is `1 - overall_*`; those pairs are dependent tests.
- Do not treat this N as evidence about the full LMD-matched tree (this frame: 116,189 MIDI / 31,034 tracks) or MSD (~1M).
- `song_hotttnesss` lives in per-track HDF5 / `msd_summary_file.h5`, not in `track_metadata.db`.
- Taste Profile coverage is the Echo Nest challenge train set (~2011), not every MSD track.
- Sampling method is recorded in `analysis/features/manifest.json`; a tar `--max-files` prefix is not a random sample.
- Optional plot: `correlation_heatmap.png` (Pearson r matrix) when matplotlib is installed.

Bonferroni and Benjamini–Hochberg FDR are computed within each popularity field (15 tests) and again across all field×metric tests.

