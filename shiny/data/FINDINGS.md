# midi-symmetry scores vs MSD popularity

This is a **sample** analysis, not a population claim about all music.

- Analysis unit (this table): **msd_track** (N=195)
- Unique MSD track ids: **195**
- MIDI transcriptions scored (sensitivity table): **796**

Several LMD files can match one MSD track. **Track-level mean scores** are the
inferential sample; transcription-level correlations are extra and anti-conservative.

## Popularity variables

MSD does not include play counts. The Echo Nest fields below are the standard
popularity *proxies* in the public MSD metadata:

- `song_hotttnesss`: N=0 / 195 — Track-level Echo Nest 'hotttnesss' (how much buzz the recording has). Closest MSD field to song popularity; often missing.
- `artist_hotttnesss`: N=195 / 195 — Artist-level Echo Nest hotttnesss. More complete than song_hotttnesss; measures the artist rather than the recording.
- `artist_familiarity`: N=195 / 195 — Artist-level Echo Nest familiarity (how well-known the artist is). Related to popularity but closer to recognition than current buzz.

Primary target: **song_hotttnesss** when N is large enough; otherwise
**artist_hotttnesss** (better coverage). `artist_familiarity` is a recognition proxy.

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
| artist_hotttnesss | `rhythmic_rotational_symmetry` | 195 | 0.027 | 0.709 | 0.760 | -0.027 |
| artist_hotttnesss | `rhythmic_reflection_symmetry` | 195 | 0.197 | 5.63e-03 | 0.027 | 0.115 |
| artist_hotttnesss | `pitch_transpositional_symmetry` | 195 | -0.136 | 0.058 | 0.108 | -0.203 |
| artist_hotttnesss | `pitch_inversion_symmetry` | 195 | -0.193 | 6.79e-03 | 0.027 | -0.203 |
| artist_hotttnesss | `temporal_phrase_reflection_symmetry` | 195 | 0.139 | 0.053 | 0.108 | 0.115 |
| artist_hotttnesss | `repetition_self_similarity` | 195 | 0.099 | 0.169 | 0.282 | 0.122 |
| artist_hotttnesss | `overall_rhythmic_symmetry` | 195 | 0.192 | 7.08e-03 | 0.027 | 0.168 |
| artist_hotttnesss | `overall_pitch_symmetry` | 195 | -0.148 | 0.038 | 0.096 | -0.215 |
| artist_hotttnesss | `rhythmic_symmetry_breaking` | 195 | -0.192 | 7.08e-03 | 0.027 | -0.168 |
| artist_hotttnesss | `pitch_symmetry_breaking` | 195 | 0.148 | 0.038 | 0.096 | 0.215 |
| artist_hotttnesss | `combined_rhythm_pitch_breaking` | 195 | -0.081 | 0.263 | 0.394 | -0.032 |
| artist_hotttnesss | `average_breaking_strength` | 195 | -0.062 | 0.390 | 0.532 | -0.065 |
| artist_hotttnesss | `maximum_breaking_strength` | 195 | -0.053 | 0.466 | 0.583 | -0.094 |
| artist_hotttnesss | `variance_breaking_strength` | 195 | -0.036 | 0.617 | 0.712 | -0.124 |
| artist_hotttnesss | `n_major_breaking_events` | 195 | -0.016 | 0.829 | 0.829 | -0.044 |
| artist_familiarity | `rhythmic_rotational_symmetry` | 195 | -0.041 | 0.574 | 0.715 | -0.043 |
| artist_familiarity | `rhythmic_reflection_symmetry` | 195 | 0.069 | 0.337 | 0.562 | 0.063 |
| artist_familiarity | `pitch_transpositional_symmetry` | 195 | -0.141 | 0.050 | 0.165 | -0.154 |
| artist_familiarity | `pitch_inversion_symmetry` | 195 | -0.181 | 0.011 | 0.143 | -0.170 |
| artist_familiarity | `temporal_phrase_reflection_symmetry` | 195 | 0.093 | 0.196 | 0.368 | 0.084 |
| artist_familiarity | `repetition_self_similarity` | 195 | 0.138 | 0.055 | 0.165 | 0.114 |
| artist_familiarity | `overall_rhythmic_symmetry` | 195 | 0.106 | 0.140 | 0.300 | 0.140 |
| artist_familiarity | `overall_pitch_symmetry` | 195 | -0.157 | 0.029 | 0.143 | -0.157 |
| artist_familiarity | `rhythmic_symmetry_breaking` | 195 | -0.106 | 0.140 | 0.300 | -0.140 |
| artist_familiarity | `pitch_symmetry_breaking` | 195 | 0.157 | 0.029 | 0.143 | 0.157 |
| artist_familiarity | `combined_rhythm_pitch_breaking` | 195 | -1.90e-04 | 0.998 | 0.998 | -0.027 |
| artist_familiarity | `average_breaking_strength` | 195 | -0.039 | 0.592 | 0.715 | -0.060 |
| artist_familiarity | `maximum_breaking_strength` | 195 | -0.040 | 0.583 | 0.715 | -0.065 |
| artist_familiarity | `variance_breaking_strength` | 195 | 1.45e-04 | 0.998 | 0.998 | -0.080 |
| artist_familiarity | `n_major_breaking_events` | 195 | 0.036 | 0.619 | 0.715 | -8.07e-03 |

## What stands out

- `song_hotttnesss`: not enough paired observations to estimate correlations.
- `artist_hotttnesss` (N=195): strongest |Pearson r| is `rhythmic_reflection_symmetry` at r=0.197 (FDR p=0.027). 4 / 15 metrics are FDR < 0.05 within this field.
- `artist_familiarity` (N=195): strongest |Pearson r| is `pitch_inversion_symmetry` at r=-0.181 (FDR p=0.143). 0 / 15 metrics are FDR < 0.05 within this field.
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
- Do not treat a small N as evidence about the full LMD-matched set (~45k) or MSD (~1M).
- `song_hotttnesss` lives in per-track HDF5, not in `track_metadata.db`; N=0 here means
  that field was unavailable for this run.
- A `--max-files` download is the **prefix of `lmd_matched.tar.gz`**, not a random sample.
- Optional plot: `correlation_heatmap.png` (Pearson r matrix) when matplotlib is installed.

Bonferroni and Benjamini–Hochberg FDR are computed within each popularity field (15 tests) and again across all field×metric tests.

