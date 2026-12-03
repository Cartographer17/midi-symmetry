# Feature tables (no MIDI re-parse)

`midi-symmetry extract` writes one row per scored sample assignment. The statistical unit is an MSD track row together with the single MIDI selected for that track. It is not one row per distinct MIDI file.

| File | What |
| --- | --- |
| [`songs.csv`](songs.csv) | One row per scored MSD track assignment: identity, the selected MIDI, 15 scores, component symmetries, z=(R_s,P_s,R_b,P_b), tempo/duration/density, contextual-breaking summaries, genre/popularity/listening if joined |
| [`windows.csv`](windows.csv) | One row per equal-time window of a scored assignment: necklace scores + C_t, D_t, B_t |
| [`exclusions.csv`](exclusions.csv) | Unreadable MIDI and unmatched genre/popularity/listening ids. Songs stay in `songs.csv` unless the file was unreadable. |
| [`sample.json`](sample.json) | The stratified draw (track id, MIDI MD5, match_score, stratum) |
| [`manifest.json`](manifest.json) | Counts, coverage, and sampling metadata |

## Statistical unit

This sample is a **stratified random** draw of **2,500** MSD tracks from LMD-matched. The archive records **116,189 MIDI–track matches** across **31,034 tracks**. The matched collection contains **45,129 distinct MIDI files**. Strata use the folder letter (`track_id[2]`) and year decade from `track_metadata.db`. Seed `20260914`. Sampling keeps one MIDI per track based on the highest available match confidence, with an MD5 tie-break. Letters A–Z are all present. [LMD match counts, Table 1](https://archives.ismir.net/ismir2021/paper/000022.pdf#page=4)

| Quantity | Value | Where it was counted |
| --- | --- | --- |
| MSD tracks drawn | 2500 | `sample.json` `n_tracks_selected` (2500 distinct `msd_track_id`) |
| Distinct MIDI hashes in the draw | 2326 | `sample.json` `items[].midi_md5` |
| Unreadable MIDI files | 19 | `exclusions.csv` reason `unreadable_midi` (19 distinct hashes, none of them in `songs.csv`) |
| Scored MSD track rows | 2481 | `songs.csv` data rows, also 2481 distinct `msd_track_id` |
| Distinct `midi_md5` in `songs.csv` | 2307 | 2326 draw hashes minus the 19 unreadable hashes |
| MIDI hashes on more than one track row | 147 | `songs.csv` `midi_md5` values with count > 1 (321 rows) |
| Windows | 29748 | `windows.csv` data rows |

The same hash can be the highest-confidence match for more than one MSD track. Those repeated hashes have identical MIDI-derived structural columns and can differ in `msd_track_id`, artist, title, year, match score, genre, and popularity. Rows that share a `midi_md5` are one MIDI on several track assignments, so the 2481 scored rows are not independent performances.

**Year.** Nonpositive and unknown years are not literal calendar years. `year_bin` and `years_from_popularity` in `src/midi_symmetry/sample.py` send a missing, unparseable, or nonpositive year to the `unknown` stratum. Year-controlled popularity analysis uses a year only when `year > 0` (`partial_r_given_year` in `src/midi_symmetry/popularity.py`). `songs.csv` still stores the MSD sentinel: **1133** scored rows have year `0`, **1348** have a positive year, and none have a negative year. The draw places **1141** of 2500 tracks in the unknown-year stratum.

## Joins

Coverage on the 2481 scored rows (`manifest.json` and the same columns in `songs.csv`):

- `song_hotttnesss`: **1306** tracks from `msd_summary_file.h5` (Echo Nest NA for the rest)
- Taste Profile `play_count` / `n_listeners` / `log_play_count`: **951** tracks (`listening_unmatched`: **1530**)
- `artist_hotttnesss`: **2481**; `artist_familiarity`: **2480**
- tagtraum **CD2 majority** genre: **762** labeled tracks (`genre_unmatched`: **1719**)

## Re-run

```bash
midi-symmetry extract --lmd-matched "$LMD_ROOT/lmd_matched" \
  --match-scores "$LMD_ROOT/match_scores.json" \
  --metadata "$LMD_ROOT/track_metadata.db" \
  --genre "$LMD_ROOT/msd_tagtraum_cd2.cls.zip" \
  --listening "$LMD_ROOT/train_triplets.txt.zip" \
  --summary-h5 "$LMD_ROOT/msd_summary_file.h5" \
  --sample-tracks 2500 --seed 20260914 --max-midis-per-track 1 \
  --out-dir analysis/features

midi-symmetry analyze-studies \
  --songs analysis/features/songs.csv \
  --windows analysis/features/windows.csv \
  --out-dir analysis/studies
```
