# Feature tables (no MIDI re-parse)

`midi-symmetry extract` writes:

| File | What |
| --- | --- |
| `songs.csv` | One row per MIDI: identity, 15 scores, component symmetries, z=(R_s,P_s,R_b,P_b), tempo/duration/density, contextual-breaking summaries, genre/popularity if joined |
| `windows.csv` | One row per equal-time window: necklace scores + C_t, D_t, B_t |
| `exclusions.csv` | Unreadable MIDI and unmatched genre/popularity ids. Songs stay in `songs.csv` unless the file was unreadable. |
| `manifest.json` | Counts |

This sample: **796** scored MIDI files, **4** unreadable, **9544** windows, tagtraum genre matched on **75** MIDI rows (721 unmatched — recorded). Inferential analyses A–I use **195** unique MSD tracks.

Re-run:

```bash
midi-symmetry extract --lmd-matched "$LMD_ROOT/lmd_matched" \
  --match-scores "$LMD_ROOT/match_scores.json" \
  --metadata "$LMD_ROOT/track_metadata.db" \
  --genre "$LMD_ROOT/msd_tagtraum_cd2c.cls.zip" \
  --out-dir analysis/features

midi-symmetry analyze-studies \
  --songs analysis/features/songs.csv \
  --windows analysis/features/windows.csv \
  --out-dir analysis/studies
```
