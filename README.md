# midi-symmetry

Measure **symmetry** and **symmetry-breaking** in MIDI files along rhythmic, pitch, and formal axes. Each analysis prints **15 scores**.

## Convention

Two families share one run, with opposite “high is good” directions on purpose:

| Family | Metrics | Direction | Range |
| --- | --- | --- | --- |
| **Symmetry** | 1–8 | **higher = more symmetric** | \[0, 1\] |
| **Symmetry-breaking** | 9–14 | **higher = more breaking** | \[0, 1\] except **variance**, which is the population variance of a \[0, 1\] series so it lies in \[0, 0.25\] |
| **Events** | 15 | count of local breaking regions | integer ≥ 0 |

Empty files (or axes with no data) are treated as vacuously symmetric: symmetry = 1, breaking = 0, events = 0.

The old three fields `pitch`, `rhythm`, and `form` are **deprecated aliases** of breaking scores (`pitch_symmetry_breaking`, `rhythmic_symmetry_breaking`, and `1 − max(phrase reflection, repetition)`). Prefer the named 15-metric surface.

## Install

Python 3.10+ is required.

```bash
git clone https://github.com/Cartographer17/midi-symmetry.git
cd midi-symmetry
pip install -e ".[dev]"
```

Runtime dependency: [`mido`](https://pypi.org/project/mido/). Tests use `pytest`. Optional Million Song Dataset HDF5 reading: `pip install -e ".[datasets]"` (`h5py`). Optional correlation plots: `pip install -e ".[analysis]"` (`matplotlib`).

## Run

```bash
midi-symmetry --demo
midi-symmetry path/to/file.mid
midi-symmetry path/to/file.mid --json -o scores.json
midi-symmetry path/to/midi-folder --verbose
```

`python -m midi_symmetry` is the same as the `midi-symmetry` command.

One arbitrary MIDI file can also be exported as song, local-state, and transition tables. Local states use 8 equal-time windows and the documented thresholds. The command does not rewrite `analysis/` or `shiny/data/`.

```bash
midi-symmetry state-export path/to/file.mid --out-dir /tmp/midi-symmetry-out
```

That writes `song.csv`, `states.csv`, `transitions.csv`, and `manifest.json`. `pitch_transpositional_symmetry` in `song.csv` stays the song-level distributional pitch-class measure. `S_transposition` in `states.csv` stays the local Policy-B score.

```bash
midi-symmetry --write-samples samples/
```

### Sample output

On the bundled fixtures (values can shift slightly with tick rounding):

```
samples/symmetric.mid     C-major palindrome, even quarters, repeated
   1–2, 5–7   1.000     rhythm, phrase reflection, repetition
   4, 8       0.923     inversion / overall pitch
   3          0.846     transposition (diatonic, not a tone-row)
   9–14       ≈0        breaking; variance 0.001
  15          0         major events

samples/asymmetric.mid    irregular IOIs, jagged register, through-composed
   1–8        0.30–0.75 lower symmetry (phrase reflection 0.30)
   9–13       ≈0.50–0.56
  15          1         one contiguous breaking region
```

Pitch **transpositional** symmetry is a **distributional pitch-class necklace** (schema 0.8 canonical name: `pitch_class_transposition_distribution_similarity`). A scattered chromatic texture can score *higher* than a diatonic top-voice contour. Sequential “this motive moves by *k* semitones” is a different object: CLI metrics 16–17 (`melodic_transposition_symmetry`, `melodic_inversion_symmetry`), not folded into `R_s`/`P_s`. Unit tests use a single pitch class (inversion yes, transposition no) and a whole-tone collection (distributional transposition yes).

JSON analysis reports `schema_version` **0.8**. Extract tables (`songs.csv` / `windows.csv`) stay schema **0.6** so Part 1 batch/Shiny keep working. See [`SCHEMA.md`](SCHEMA.md).

## Lakh MIDI Dataset and Million Song Dataset

[LMD](https://colinraffel.com/projects/lmd/) is ~176k MIDI files. [MSD](http://millionsongdataset.com/) is metadata and features for ~1M recordings (not a MIDI corpus, and this tool does not download MSD audio). The practical join is **LMD-matched** (~45k MIDIs in MSD track-id folders) plus `match_scores.json` and, optionally, LMD-matched MSD HDF5 metadata.

| Subset | What it is | Typical archive | Size (compressed) |
| --- | --- | --- | --- |
| **LMD-matched** | MIDIs matched to MSD; path `lmd_matched/A/A/B/<MSD_ID>/<md5>.mid` | `lmd_matched.tar.gz` | ~1.3 GiB |
| **LMD-full** | All unique MIDIs named by MD5; path `lmd_full/<hex>/<md5>.mid` | `lmd_full.tar.gz` | ~1.6 GiB |
| **match_scores.json** | MSD id → MIDI MD5 → confidence | `match_scores.json` | ~7 MiB |
| **LMD-matched HDF5** | MSD per-track metadata (artist, title, year, …) | `lmd_matched_h5.tar.gz` | ~6.2 GiB |
| **LMD-aligned** | Matched MIDIs aligned to 7digital previews | `lmd_aligned.tar.gz` | ~260 MiB |

Do **not** commit these archives. Point the tool at a local tree with flags or env vars: `LMD_ROOT`, `LMD_MATCHED`, `LMD_FULL`, `LMD_MATCH_SCORES`, `LMD_H5` (alias `MSD_H5`).

### Download (local disk only)

```bash
midi-symmetry --lmd-urls
midi-symmetry fetch-lmd --list
midi-symmetry fetch-lmd match_scores --dest "$HOME/data/lmd"
# equivalent: python scripts/download_lmd.py match_scores --dest "$HOME/data/lmd"

# large trees (explicit --yes, or curl + tar)
curl -L -o "$HOME/data/lmd/lmd_matched.tar.gz" \
  http://hog.ee.columbia.edu/craffel/lmd/lmd_matched.tar.gz
tar -xzf "$HOME/data/lmd/lmd_matched.tar.gz" -C "$HOME/data/lmd"
```

Recommended for MSD-joined scoring: **LMD-matched + match_scores.json**. Add `lmd_matched_h5` only if you want artist/title/year columns (`pip install -e ".[datasets]"`). LMD-full is optional and only gets MSD ids when a file’s MD5 appears in `match_scores.json`.

### Batch-score a sample, then the full matched set

```bash
export LMD_ROOT="$HOME/data/lmd"

# smoke: first 50 matched files, JSONL with MIDI path + MSD id + all 15 scores
midi-symmetry --lmd-root "$LMD_ROOT" --subset matched --limit 50 \
  --format jsonl -o lmd_sample.jsonl

# resume a long run; skip unreadable MIDIs (LMD-full has some corrupt files)
midi-symmetry --lmd-matched "$LMD_ROOT/lmd_matched" \
  --match-scores "$LMD_ROOT/match_scores.json" \
  --lmd-h5 "$LMD_ROOT/lmd_matched_h5" \
  --format csv --resume -o lmd_matched.csv

# LMD-full as well
midi-symmetry --lmd-root "$LMD_ROOT" --subset both --format jsonl -o lmd_all.jsonl
```

Each output row is keyed by `midi_path` and, when known, `msd_track_id` / `midi_md5` / `match_score`. Tests use a tiny fake `lmd_matched/A/A/A/TR…/<md5>.mid` tree so CI never needs the real multi-GB dataset.

### Scores vs popularity / listening

Public song-level outcomes used here:

- Echo Nest **`song_hotttnesss`** from `msd_summary_file.h5` (~300 MiB; not in `track_metadata.db`)
- Echo Nest Taste Profile **`play_count`** / **`log_play_count`** / **`n_listeners`** from `train_triplets.txt.zip` (do not commit the ~3 GiB uncompressed dump)
- **`artist_hotttnesss`** and **`artist_familiarity`** from `track_metadata.db` (secondary, artist-level)

```bash
midi-symmetry fetch-lmd track_metadata msd_summary tagtraum_cd2 --dest "$LMD_ROOT" --yes
midi-symmetry fetch-lmd taste_profile matched --dest "$LMD_ROOT" --yes

midi-symmetry extract --lmd-matched "$LMD_ROOT/lmd_matched" \
  --match-scores "$LMD_ROOT/match_scores.json" \
  --metadata "$LMD_ROOT/track_metadata.db" \
  --genre "$LMD_ROOT/msd_tagtraum_cd2.cls.zip" \
  --listening "$LMD_ROOT/train_triplets.txt.zip" \
  --summary-h5 "$LMD_ROOT/msd_summary_file.h5" \
  --sample-tracks 2500 --seed 20260914 --max-midis-per-track 1 \
  --out-dir analysis/features

midi-symmetry analyze-popularity \
  --scores analysis/features/songs.csv \
  --metadata "$LMD_ROOT/track_metadata.db" \
  --summary-h5 "$LMD_ROOT/msd_summary_file.h5" \
  --out-dir analysis/popularity
```

Results from the sample that was actually scored live:

- writeup: [`analysis/popularity/FINDINGS.md`](analysis/popularity/FINDINGS.md)
- studies: [`analysis/studies/FINDINGS.md`](analysis/studies/FINDINGS.md)
- tables: `analysis/features/{songs,windows,exclusions}.csv`, `analysis/popularity/joined.csv`

**N = 2481 unique MSD tracks** (2,500 drawn, 19 unreadable) from a **stratified random** sample of the LMD-matched tree (frame: 31,034 tracks / 116,189 MIDI files in `lmd_matched.tar.gz`). Strata = folder letter × year decade; seed `20260914`; one highest-confidence MIDI per track. `song_hotttnesss` N=1306; Taste Profile play_count N=951; tagtraum CD2 genre N=762. This is **not** a tar prefix and **not** a population claim about LMD-matched or MSD (~1M).

## Explore the analysis (R Shiny)

A local Shiny app teaches the post–PR #2 **symmetry-state** story — occupy vs
continuation in local `S_t`, soft multi-label actives, typed transitions,
transform-specific `B_g,t = C·D` (not a section detector), and the CORE /
USEFUL WITH CONDITIONS / EXPLORATORY / DROP-COMPAT classification. Legacy
Part 1 15-score × popularity tabs remain, clearly labeled as exploratory
corpus studies. The app **does not download LMD**.

```r
source("shiny/install.R")          # shiny, bslib, ggplot2, dplyr, plotly, DT, …
shiny::runApp("shiny")
```

```bash
Rscript shiny/install.R
Rscript -e 'shiny::runApp("shiny", launch.browser = TRUE)'
Rscript shiny/smoke.R
```

Dependencies: **shiny**, **bslib**, **ggplot2**, **dplyr**, **tibble**, **tidyr**, **readr**, **jsonlite**, **DT**, **plotly**, **scales**. Details and tab guide: [`shiny/README.md`](shiny/README.md). Primary demo data is `analysis/validation/` (with copies under `shiny/data/validation/` and example plots under `shiny/www/`). Legacy tables remain in `analysis/popularity/` plus `analysis/features/` and `analysis/studies/` (with copies under `shiny/data/`).

## Time windows and contextual breaking

Each analysis also builds an equal-time **window table** (same K as form). Columns include `rhythm_symmetry`, `pitch_symmetry`, `established_pattern_confidence` (\(C_t\)), predicted distance \(D_t\), and **contextual breaking** \(B_t = C_t \cdot D(W_t, \widehat{W}_t)\), with \(\widehat{W}_t\) = mean of prior windows. Music that is irregular from the start does not automatically look like a sequence of strong events. Recipe: [`analysis/CONTEXTUAL.md`](analysis/CONTEXTUAL.md). \(R_s\) / \(P_s\) are equal-weight means of named components (`midi_symmetry.weights`); z = (R_s, P_s, 1−R_s, 1−P_s) does not drop those parts.

```bash
midi-symmetry extract --lmd-matched "$LMD_ROOT/lmd_matched" \
  --match-scores "$LMD_ROOT/match_scores.json" \
  --metadata "$LMD_ROOT/track_metadata.db" \
  --genre "$LMD_ROOT/msd_tagtraum_cd2.cls.zip" \
  --listening "$LMD_ROOT/train_triplets.txt.zip" \
  --summary-h5 "$LMD_ROOT/msd_summary_file.h5" \
  --sample-tracks 2500 --seed 20260914 --max-midis-per-track 1 \
  --out-dir analysis/features

midi-symmetry analyze-studies --songs analysis/features/songs.csv \
  --windows analysis/features/windows.csv --out-dir analysis/studies
```

This VM sample: stratified draw of 2500 LMD-matched tracks (seed `20260914`, letter × year-decade) → **2481** scored MIDI rows, **19** unreadable (recorded), **29748** windows, **2481** MSD tracks for inference. tagtraum CD2 majority labeled **762** tracks; unmatched genre/listening ids are in `exclusions.csv`, not dropped. `song_hotttnesss` N=1306 (`msd_summary_file.h5`); Taste Profile `play_count` N=951. Studies A–I live in [`analysis/studies/FINDINGS.md`](analysis/studies/FINDINGS.md). Do not commit the multi-GB archives.

## Validation (does the measurement mean what it claims?)

Part 1 production scores, CLI, `songs.csv` / `windows.csv`, and Shiny are unchanged. This suite asks whether those numbers correspond to the musical symmetries they are named for — not whether we can squeeze a larger popularity correlation out of them.

```bash
# synthetic + perturbation + sensitivity + committed song-table analyses
midi-symmetry validate --out-dir analysis/validation --skip-lmd

# optional modest multi-MIDI reliability slice (does not rescore the whole LMD)
midi-symmetry validate --out-dir analysis/validation \
  --lmd-root "$LMD_ROOT" --match-scores "$LMD_ROOT/match_scores.json"
```

Seed `20260915`. Outputs: `analysis/validation/*.csv`, `plots/`, and the blunt writeup [`analysis/validation/VALIDATION_FINDINGS.md`](analysis/validation/VALIDATION_FINDINGS.md). Experimental contextual predictors (previous window, ABAB, nearest motif, lag, transform) and surprise \(U_t\) are compared **separately** from the production mean-of-priors \(B_t\). They are not auto-combined and they do not change extract columns.

## Metric definitions

Times are quarter-note beats. The MIDI time signature sets bar length (default 4/4). General MIDI channel 10 (index 9) is percussion: it counts for rhythm, not for pitch-class or the top-voice contour.

Shared residual on a histogram \(h\) of length \(n\), after L1 normalization:

\[
r_{\mathrm{rot}}(s)=\tfrac12\sum_p\bigl|h[p]-h[(p+s)\bmod n]\bigr],
\qquad
r_{\mathrm{ref}}(a)=\tfrac12\sum_p\bigl|h[p]-h[(a-p)\bmod n]\bigr]
\]

Rotation skips the identity \(s=0\). Reflection searches all axes \(a\). Each residual is in \[0, 1\]; the matching **symmetry** score is \(1 - r\).

### 1. Rhythmic rotational symmetry — \[0, 1\], higher = more symmetric

16-bin beat-class histogram of onsets inside the bar. Score is \(1 - \min_{s\neq 0} r_{\mathrm{rot}}(s)\).

A quarter-note grid (bins 0,4,8,12) is invariant under a 90° rotation. A single downbeat is not.

### 2. Rhythmic reflection symmetry — \[0, 1\], higher = more symmetric

Same beat-class necklace, \(1 - \min_a r_{\mathrm{ref}}(a)\). This is the cyclic rhythmic palindrome (timeline symmetry), not whole-piece retrograde (see metric 5).

### 3. Pitch transpositional symmetry — \[0, 1\], higher = more symmetric

Duration×velocity pitch-class histogram on \(\mathbb{Z}_{12}\). Score is \(1 - \min_{n=1}^{11} r_{\mathrm{rot}}(n)\).

Whole-tone, diminished, and chromatic aggregates score high. A single pitch class scores 0.

### 4. Pitch inversion symmetry — \[0, 1\], higher = more symmetric

Same pitch-class histogram, \(1 - \min_a r_{\mathrm{ref}}(a)\). The diatonic collection is inversion-symmetric around D; a {0,1,4} cluster is not.

### 5. Temporal / phrase reflection symmetry — \[0, 1\], higher = more symmetric

Slice the piece into \(K\in\{4,6,8,9,12\}\) equal-time windows. Each window is a chroma vector. Score is the mean cosine of \(F_i\) vs \(F_{K-1-i}\) (arch / retrograde of material).

### 6. Repetition / self-similarity — \[0, 1\], higher = more similar

Maximum of:

- AA: first-half vs second-half chroma (means, and pairwise \(F_i\) vs \(F_{i+K/2}\) when \(K\) is even)
- ABA: first third vs last third
- best positive-lag mean cosine (ostinato / sequence)

### 7. Overall rhythmic symmetry — \[0, 1\], higher = more symmetric

Mean of (1), (2), and the whole-span IOI palindrome \(1 - d(\mathrm{IOI}, \mathrm{reverse}(\mathrm{IOI}))/\mathrm{mean}(\mathrm{IOI})\).

### 8. Overall pitch symmetry — \[0, 1\], higher = more symmetric

Mean of (3), (4), and sequential contour symmetry \(1 - \min(\mathrm{retrograde},\mathrm{RI})\), where retrograde / RI use the highest pitch at each onset and a 12-semitone scale.

### 9. Rhythmic symmetry breaking — \[0, 1\], higher = more breaking

\(1 -\) metric 7.

### 10. Pitch symmetry breaking — \[0, 1\], higher = more breaking

\(1 -\) metric 8.

### 11. Combined rhythm-and-pitch symmetry breaking — \[0, 1\], higher = more breaking

Mean of (9) and (10).

### 12–15. Local breaking strength

**Hypothesis:** a window is breaking the piece’s symmetry when it is internally asymmetric *and* fails to match a global partner (its palindrome pair or a half-cycle repeat).

For each chroma window \(i\):

\[
\mathrm{local}_i = \tfrac12\,\mathrm{internal}_i + \tfrac12\bigl(1 - \max(\cos(F_i,F_{K-1-i}),\cos(F_i,F_{i+K/2}))\bigr)
\]

\(\mathrm{internal}_i\) is the mean of that window’s pitch-class inversion residual and beat-class reflection residual. Silence scores 0 (not an event).

| # | Name | Range | Definition |
| --- | --- | --- | --- |
| 12 | Average symmetry-breaking strength | \[0, 1\] | mean of \(\mathrm{local}_i\) |
| 13 | Maximum symmetry-breaking strength | \[0, 1\] | max of \(\mathrm{local}_i\) |
| 14 | Variance of symmetry-breaking strength | \[0, 0.25\] | population variance of \(\mathrm{local}_i\) |
| 15 | Number of major symmetry-breaking events | integer ≥ 0 | count of *contiguous runs* with \(\mathrm{local}_i \ge 0.5\) |

A uniformly asymmetric piece is **one** event (one run), not one event per window. The 0.5 cutoff is a labeled hypothesis; it is checked against the bundled fixtures (the palindrome ostinato stays below it; the through-composed sample produces at least one run).

## Library API

```python
from midi_symmetry import ALL_METRIC_KEYS, analyze_midi, analyze_notes, parse_midi

scores = analyze_midi("samples/symmetric.mid")
print(scores.metric_values())
print(scores.overall_pitch_symmetry, scores.n_major_breaking_events)

# deprecated aliases of breaking scores
print(scores.pitch, scores.rhythm, scores.form)
```

JSON (`--json`) has `scores` (all 15), `symmetry`, `symmetry_breaking`, `deprecated_aliases`, and `details`.

```python
from midi_symmetry.fixtures import symmetric_notes, write_sample_dir

write_sample_dir("samples/")
```

## Tests

```bash
pytest
```

Coverage includes rotation vs reflection, transposition vs inversion, the 15-key surface, MIDI round-trip, the CLI, a miniature LMD-matched tree, stratified sampling, Taste Profile / tagtraum joins, popularity join/FDR plumbing, window export and contextual breaking (\(C_t=0\) until a pattern is established; groove-then-break vs irregular-from-start), extract/exclusions, studies smoke tables, the Shiny demo-data bundle, and the validation suite (synthetic orderings, perturbations, experimental predictors).

## Limitations

- The top-voice contour is the highest pitch at each quantized onset; inner voices live only in the pitch-class histogram.
- Form windows are equal in time, not phrase-aware.
- Transpositional symmetry is distributional (pitch-class necklace), not “this motive sequences by a fifth.”
- Scores are not quality ratings. High breaking means “through-composed / unbalanced,” not “badly written.”
- MIDI only (no audio).
