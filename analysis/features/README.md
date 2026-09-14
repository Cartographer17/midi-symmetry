# Feature tables (no MIDI re-parse)

`midi-symmetry extract` writes:

| File | What |
| --- | --- |
| `songs.csv` | One row per MIDI: identity, 15 scores, component symmetries, z=(R_s,P_s,R_b,P_b), tempo/duration/density, contextual-breaking summaries, genre/popularity/listening if joined |
| `windows.csv` | One row per equal-time window: necklace scores + C_t, D_t, B_t |
| `exclusions.csv` | Unreadable MIDI and unmatched genre/popularity/listening ids. Songs stay in `songs.csv` unless the file was unreadable. |
| `sample.json` | The stratified draw (track id, MIDI MD5, match_score, stratum) |
| `manifest.json` | Counts, coverage, and sampling metadata |

This sample: **stratified random** draw of **2500** unique MSD tracks from the LMD-matched tree (`lmd_matched.tar.gz`: **31,034** tracks / **116,189** MIDI files). Strata = folder letter (`track_id[2]`) × year decade from `track_metadata.db` (unknown year is its own bin). Seed `20260914`. One MIDI per track (highest `match_scores.json` confidence among files actually in the tree). **2481** scored, **19** unreadable, **29748** windows. Letters A–Z are all present — this is not a tar prefix.

Joins:

- `song_hotttnesss`: **1306** tracks from `msd_summary_file.h5` (Echo Nest NA for the rest)
- Taste Profile `play_count` / `n_listeners` / `log_play_count`: **951** tracks
- `artist_hotttnesss`: **2481**; `artist_familiarity`: **2480**
- tagtraum **CD2 majority** genre: **762** labeled tracks (1,719 unmatched, recorded)

Re-run:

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
