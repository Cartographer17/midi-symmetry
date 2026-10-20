# Midterm report draft: local symmetry, change over time, and across-song structure

This draft is an exploratory data analysis of tables the repository already stores. It does not rescore MIDI, change thresholds, or alter the R Shiny app. The model on current `main` stays as it is.

Run the figures and tables from the repository root:

```bash
Rscript analysis/midterm/midterm_eda.R
```

The script reads committed CSVs and writes `analysis/midterm/figures/` and `analysis/midterm/tables/`. Two clean runs in this environment produced byte-identical CSVs and PNGs.

## A. Research question / project goal

The project measures **symmetry** and **symmetry-breaking** in symbolic music files. A passage can be symmetric in more than one way at once. The current local-state model splits that into two questions:

1. **Occupy.** What rhythmic symmetries does this window itself have?
2. **Continuation.** How does this window continue the previous window?

Song-level averages such as \(R_s\) and \(P_s\) collapse a whole file into a few numbers. Those averages are useful as summaries. They do not say which symmetry was present, or when it changed.

The midterm keeps the proposal’s three modules and asks three exploratory questions:

- **H1.** Local symmetry structure varies across windows, and within-window occupation does not necessarily identify how the previous passage continues.
- **H2.** Changes in occupation and continuation need not occur at the same time, so a single combined transition label can hide different temporal behaviors.
- **H3.** Across songs, rhythmic and pitch structural summaries have distinct distributions and relationships, while observed associations with available popularity variables are weak and exploratory.

H1 and H2 use 13 worked example timelines (8 windows each). They are not estimates for the 2,481 MSD track rows. H3 uses those track rows: 2,481 MSD track rows with 2,307 distinct MIDI hashes. The three real MIDI timelines in the example set were rescored with the current code, and they remain three examples.

## B. Dataset

### What a MIDI file is

A MIDI file is **symbolic note and event data**, not audio. It does not store a waveform. It stores timed messages: note-on, note-off, time signature, and tempo. A note message carries a channel, a pitch number (0–127), and a velocity (how strongly the note was struck). Time in the file is a tick count. The parser converts ticks to quarter-note beats. Drum-kit notes sit on General MIDI channel 9. Later pitch math skips those notes. Rhythm math can still use their attack times.

### Where the files come from

The scored sample is a draw from the **Lakh MIDI Dataset (LMD)**, matched to the **Million Song Dataset (MSD)**.

- **LMD** is a large collection of MIDI files. This project uses the **LMD-matched** subset: MIDI files that someone linked to an MSD track.
- **MSD** is a metadata collection for about a million commercial recordings. It is not a MIDI corpus, and this repository does not analyze audio.
- The link is the LMD-matched layout: a MIDI file lives under a folder named by an MSD track id. `match_scores.json` stores a confidence that the MIDI and the track go together. The sample keeps one MIDI per track, the file with the highest match score (MD5 as the tie-break).
- Optional joins, already stored on the song table when they matched:
  - Echo Nest `song_hotttnesss` and artist fields from the MSD summary (buzz-style metadata from around 2010, not current streams).
  - The Echo Nest **Taste Profile** subset (`play_count`, `n_listeners`, `log_play_count`), listening counts from about 2011.
  - **tagtraum** CD2 majority genre labels.

The sampling record in `analysis/features/manifest.json` and `analysis/features/sample.json` describes the frame: **31,034** MSD tracks and **116,189** MIDI files in the LMD-matched tree, a stratified random draw of **2,500** tracks (folder letter × year decade, unknown year as its own bin), seed `20260914`. The counts below are not taken from that prose. `analysis/midterm/midterm_eda.R` counted them from the committed tables (`analysis/midterm/tables/dataset_coverage.csv`).

| Item | Count | Where it was counted |
| --- | ---: | --- |
| MSD track rows | 2,481 | `analysis/features/songs.csv`. These are not 2,481 distinct MIDI files. |
| Distinct MSD track ids | 2,481 | same file |
| Distinct `midi_md5` values | 2,307 | same file; 147 hashes appear on more than one row |
| Window rows | 29,748 | `analysis/features/windows.csv`, and the sum of `n_windows` |
| Exclusion rows | 3,268 | `analysis/features/exclusions.csv` |
| Unreadable MIDI | 19 | exclusion reason `unreadable_midi` (those tracks are absent from `songs.csv`) |
| Genre join missed | 1,719 | `genre_unmatched`; the track row is kept |
| Taste Profile join missed | 1,530 | `listening_unmatched`; the track row is kept |
| `song_hotttnesss` present | 1,306 | non-empty on `songs.csv` |
| `play_count`, `log_play_count`, `n_listeners` | 951 each | non-empty on `songs.csv` |
| `artist_hotttnesss` | 2,481 | non-empty on `songs.csv` |
| `artist_familiarity` | 2,480 | non-empty on `songs.csv` |
| tagtraum genre label | 762 | non-empty `genre` |
| Positive `year` | 1,348 | `year > 0` |
| Nonpositive `year` | 1,133 | `year <= 0` is missing/unknown. `year_bin` in `src/midi_symmetry/sample.py` treats a value ≤ 0 as unknown. It is not a historical year and is not analyzed as a numeric year. |

2,481 scored MSD track rows and 19 unreadable files account for the 2,500 requested tracks. Those 2,481 rows contain 2,307 distinct MIDI hashes. A shared `midi_md5` means some track rows point at the same MIDI file. The sample rule is still one selected MIDI path per MSD track.

Local symmetry state is a different table. `analysis/validation/symmetry_states.csv` and `symmetry_transitions.csv` each have **104** rows: **13** timelines × **8** windows. Three song ids start with `TR` (`TRLLZRQ128F93309D3`, `TRLLLJH12903CC3D7C`, `TRLLTCK128F9307CEF`). The other ten are synthetic cases. `songs.csv` does not contain the local scores \(S_t\).

## C. Observation levels

The same song is observed at three levels. A number at one level is not a number at another.

| Level | What one row is | Where it lives |
| --- | --- | --- |
| Note / event | One sounding note: pitch, onset, duration, velocity, channel | In memory, as a `Note` inside `parse_midi`. No note-level CSV is committed under `analysis/` |
| Time window | One equal-time slice of one MIDI | `analysis/features/windows.csv` (29,748 production windows: necklace scores and generic breaking). Separately, the 104 local-state windows |
| MSD track summary | One scored MSD track row. This sample selects one MIDI path per track, but the 2,481 rows share 2,307 distinct MIDI hashes | `analysis/features/songs.csv` (2,481 MSD track rows) and the popularity tables built from that join |

A production window row is not a local \(S_t\) row. The Windows tab of the app reads the production table. The Symmetry state tab reads the 13 example timelines.

## D. Preprocessing and derived-data generation

Two layers produce every later table.

1. **Preprocessing.** MIDI messages become a list of `Note` objects with time in quarter-note beats.
2. **Derived features.** Those notes become histograms, ordered pitch lines, windows, scores, support flags, active-state labels, and factorized transitions.

The excerpts below are copied from the current Python sources. Each one is the real function, shortened only by stopping at a natural boundary. The EDA script does not run this code. It reads the CSVs the code already wrote.

### D1. MIDI messages to notes

**Source.** `src/midi_symmetry/notes.py`, `parse_midi`. The two blocks are consecutive in the message loop.

**Input.** One MIDI track message (`note_on`, `note_off`, and, elsewhere in the same loop, time signature and tempo), plus the running tick clock and a stack of unmatched note-ons.

**What the code does.** A note-on with positive velocity is stored until the matching note-off (or a note-on with velocity 0) arrives on the same channel and pitch. Onset and duration are converted from ticks to quarter-note beats.

**Output.** A `Note` appended to the performance.

**Why it is needed.** Rhythm, pitch, windows, and local state never see raw MIDI ticks. They see notes.

```python
        if msg.type == "note_on" and msg.velocity > 0:
            pending.setdefault((msg.channel, msg.note), []).append((abs_ticks, msg.velocity))
        elif msg.type in {"note_off", "note_on"}:
            key = (msg.channel, msg.note)
            stack = pending.get(key)
            if not stack:
                continue
            start_ticks, velocity = stack.pop(0)
            duration_ticks = max(abs_ticks - start_ticks, 0)
```

```python
            notes.append(
                Note(
                    pitch=msg.note,
                    onset=start_ticks / ticks_per_beat,
                    duration=duration_ticks / ticks_per_beat,
                    velocity=velocity,
                    channel=msg.channel,
                )
            )
```

The same class stores pitch class and the mass used in pitch histograms.

**Input.** One paired note.

**What the code does.** Pitch class folds the MIDI pitch into 12 bins. Weight is duration times velocity/127.

**Output.** `pitch_class` in \(0,\ldots,11\), and a nonnegative weight.

**Why it is needed.** Octave is discarded only when a later function asks for pitch class. Loud, long notes contribute more mass than short, quiet ones.

```python
    @property
    def pitch_class(self) -> int:
        return self.pitch % 12

    @property
    def weight(self) -> float:
        """Duration scaled by velocity; used as musical mass."""
        return max(self.duration, 0.0) * (self.velocity / 127.0)
```

### D2. Sixteen-bin beat-class rhythm

**Source.** `src/midi_symmetry/rhythm.py`, `beat_class_histogram`. `BEAT_CLASS_BINS = 16`.

**Input.** Notes, the bar length in quarter notes, and the bin count.

**What the code does.** Each onset is folded into the bar (`onset % bar`) and truncated into one of 16 bins. The bin gains velocity/127.

**Output.** A length-16 histogram.

**Why it is needed.** “Is this bar rotationally even?” is a question about a circular histogram. Sixteen is a fixed choice, not a fitted resolution. In 4/4 one bin is a sixteenth of the bar. The identity rotation is a perfect match of any histogram with itself, so the rotation score excludes that shift. The stored occupy scores are one minus the residual.

```python
def beat_class_histogram(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
    bins: int = BEAT_CLASS_BINS,
) -> list[float]:
    hist = [0.0] * bins
    bar = beats_per_bar if beats_per_bar > 0 else 4.0
    for note in notes:
        pos = note.onset % bar
        idx = int((pos / bar) * bins) % bins
        hist[idx] += note.velocity / 127.0 if note.velocity else 1.0
    return hist
```

### D3. Pitch class and the ordered top voice

**Source.** `src/midi_symmetry/pitch.py`, `pitch_class_histogram` and `_align_transform`. The top-voice line those ordered scores use is `melody_contour` in `src/midi_symmetry/notes.py`.

**Input.** Notes. Drums are skipped.

**What the code does.** The histogram puts weight into 12 pitch-class bins. The ordered comparison takes two pitch-class sequences and searches a shift \(k\) or an axis \(a\). The score is one minus the mean circular distance, divided by 6. Confidence is the fraction of exact matches.

**Output.** A 12-bin histogram, or a score, a parameter, an alignment length, and a confidence.

**Why it is needed.** “The set of pitch classes is symmetric” and “this line of notes was transposed” are different claims. Song-level `pitch_transpositional_symmetry` is the histogram version. Local continuation is allowed to use either the histogram route or the ordered route.

```python
def pitch_class_histogram(notes: list[Note] | tuple[Note, ...]) -> list[float]:
    hist = [0.0] * 12
    for note in notes:
        if note.is_drum:
            continue
        hist[note.pitch_class] += note.weight if note.weight > 0 else 1.0
    return hist
```

```python
def melody_contour(notes: list[Note] | tuple[Note, ...], quantize: float = 32.0) -> list[int]:
    """Top-voice contour (highest pitch at each quantized onset)."""
    pitched = [n for n in notes if not n.is_drum]
    if not pitched:
        return []
    buckets: dict[int, int] = {}
    for note in pitched:
        key = int(round(note.onset * quantize))
        buckets[key] = note.pitch if key not in buckets else max(buckets[key], note.pitch)
    return [buckets[k] for k in sorted(buckets)]
```

```python
        dists = []
        for i in range(n):
            pred = (xs[i] + p) % 12 if kind == "transpose" else (p - xs[i]) % 12
            dists.append(circular_pc_distance(pred, ys[i]))
        mean_d = sum(dists) / n
        score = 1.0 - (mean_d / 6.0)
        exact = sum(1 for d in dists if d == 0) / n
```

### D4. Windows and chroma

**Source.** `src/midi_symmetry/form.py`, `chroma_windows`. The loop below is the pitched overlap. If any window has pitched mass, every window is returned as 12 bins. Only an all-drum sequence falls back to one-dimensional onset energy.

**Input.** Notes, a start time, an end time, and a window count \(K\).

**What the code does.** Each pitched note adds overlap × velocity/127 into the pitch-class bin of each window it touches.

**Output.** \(K\) chroma vectors.

**Why it is needed.** Continuation compares a window with the previous window. A single song-level histogram cannot do that. The extracted sample has 29,748 such windows. The local-state examples use a fixed 8 windows, not the song-level choice of \(K\).

```python
        n0, n1 = note.onset, note.offset
        for i in range(k):
            w0 = start + i * width
            w1 = w0 + width
            overlap = min(n1, w1) - max(n0, w0)
            if overlap > 0:
                windows[i][note.pitch_class] += overlap * (note.velocity / 127.0)
```

### D5. Support and the active state

**Source.** `src/midi_symmetry/symmetry_state.py`, `_transform_support` and `_soft_actives`. The constant `ACTIVE_MIN = 0.70` is in `src/midi_symmetry/thresholds.py`. The file header says these thresholds are documented defaults, not fitted to labels.

**Input.** For support, the route name (`melody` or `chroma`), the alignment, and the previous and current windows. For activation, the scores that passed support.

**What the code does.** Melodic support requires an alignment of at least 3 notes, confidence at least 0.50, and at least two exact matches (`n * confidence`). Chroma support requires pitched chroma energy in both windows and at least three occupied pitch classes in each. Activation keeps every supported group whose score is at least 0.70. Several groups may pass. None may pass.

**Output.** A boolean and a reason string; then the active names.

**Why it is needed.** A high raw score on a tiny or silent passage is still stored. It does not become an active state unless support passes and the score clears 0.70. Policy B then picks the strongest *supported* route. That route can differ from the route with the largest raw score. `transposition_k` and `inversion_axis` stay the parameters of the raw-best route.

```python
    if source == "melody":
        n = int(alignment["n"])
        confidence = float(alignment["confidence"])
        checks = (
            ("alignment_n", n >= 3),
            ("alignment_confidence", confidence >= 0.50),
            ("exact_matches", n * confidence >= 2),
        )
```

```python
    elif source == "chroma":
        checks = (
            ("prior_pitched_chroma_energy", float(prev.get("pitched_chroma_energy", 0)) > 0),
            ("current_pitched_chroma_energy", float(curr.get("pitched_chroma_energy", 0)) > 0),
            ("prior_occupied_pitch_classes", int(prev.get("n_occupied_pitch_classes", 0)) >= 3),
            ("current_occupied_pitch_classes", int(curr.get("n_occupied_pitch_classes", 0)) >= 3),
        )
```

```python
    ranked = sorted(
        ((group, score) for group, score in scores.items() if support.get(group, False)),
        key=lambda kv: -kv[1],
    )
    actives = [g for g, s in ranked if s >= ACTIVE_MIN]
    if not ranked or ranked[0][1] < ACTIVE_MIN:
        return [], "none", False, ""
```

Occupy (rotation, reflection) and continuation (repetition, transposition, inversion) are activated separately. The first window has no previous window, so continuation is blank there.

### How the R script reads those tables

`analysis/midterm/midterm_eda.R` does not call the Python scorers. It locates the repository root and reads the CSVs as text so empty cells stay empty.

```r
read_chars <- function(path) {
  readr::read_csv(path, col_types = readr::cols(.default = readr::col_character()), na = character(), progress = FALSE)
}
```

The hypothesis sections quote the lines that build each figure and table.

## E. H1 — local structure across windows

**Question.** Local symmetry structure varies across windows, and within-window occupation does not necessarily identify how the previous passage continues.

**Data.** `analysis/validation/symmetry_states.csv`. Primary timelines: `preservation_aaaa` and `transform_sequence`. `rotation_to_reflection` is included because one window separates the raw-best route from the supported route. These are 24 windows on example timelines, not the 2,481 MSD track rows. The slide figure uses the two primary timelines only. `rotation_to_reflection` stays the worked Module 1 example.

**Method.** Keep the five stored scores and the stored active sets. The dashed line in the figure is the documented `ACTIVE_MIN = 0.70`. The script does not re-threshold.

```r
h1_ids <- c("preservation_aaaa", "transform_sequence", "rotation_to_reflection")
h1 <- states %>%
  dplyr::filter(.data$song_id %in% h1_ids) %>%
  dplyr::mutate(
    song_id = factor(.data$song_id, levels = h1_ids),
    window_index_num = blank_to_na_num(.data$window_index),
    transposition_parameter_matches_activation_source = .data$source_transposition == .data$transposition_activation_source &
      .data$source_transposition != "none" & .data$source_transposition != "",
    inversion_parameter_matches_activation_source = .data$source_inversion == .data$inversion_activation_source &
      .data$source_inversion != "none" & .data$source_inversion != ""
  )
```

```r
h1_lines <- ggplot2::ggplot(h1_long, ggplot2::aes(x = .data$window_index_num, y = .data$value, color = .data$score_label)) +
  ggplot2::geom_hline(yintercept = 0.70, linetype = "dashed", linewidth = 0.3, color = "grey40") +
  ggplot2::geom_line(linewidth = 0.7) +
  ggplot2::geom_point(size = 1.6) +
  ggplot2::facet_wrap(~song_id, ncol = 1)
```

**Result.** Full figure: [h1_local_st_scores.png](../analysis/midterm/figures/h1_local_st_scores.png) (three timelines, including `rotation_to_reflection`). Slide figure, 16:9: [h1_slide_occupy_vs_continuation.png](../analysis/midterm/figures/h1_slide_occupy_vs_continuation.png) (`preservation_aaaa` beside `transform_sequence`). Table: [h1_example_windows.csv](../analysis/midterm/tables/h1_example_windows.csv).

![Five local scores and active membership on three example timelines](../analysis/midterm/figures/h1_local_st_scores.png)

![Same occupation, different continuation](../analysis/midterm/figures/h1_slide_occupy_vs_continuation.png)

On `preservation_aaaa` and `transform_sequence`, windows 1 through 7 have the same occupation: `S_rotation = 1.0`, `S_reflection = 1.0`, and `occupy_actives = rotation,reflection`. Continuation does not match across the two timelines.

| Timeline, windows 1–7 | `S_repetition` | `S_transposition` | `S_inversion` | Active continuation |
| --- | --- | --- | --- | --- |
| `preservation_aaaa` | 1.0 | 0.6666666666666669 | 0.9444444444444446 | `repetition,inversion` |
| `transform_sequence` | 0.6666666666666669 | 1.0 | 0.9444444444444446 | `transposition,inversion` |

On `preservation_aaaa`, `transposition_k = 2`, `source_transposition = chroma`, and `transposition_activation_source = chroma`. The raw source matches the activation source, and the activation fit is the same 0.6666666666666669, which is below 0.70, so transposition is not an active group. On `transform_sequence`, `transposition_k = 2`, both sources are `melody`, the activation fit is 1.0, and transposition is active. The same occupy pair sits above two different continuations.

`rotation_to_reflection` window 3 (time 17.700000000000003 to 23.600000000000005 quarter-note beats; 7 notes, all pitched, 7 distinct onsets) is the sharper case. Occupation is not saturated:

| Field | Stored value |
| --- | --- |
| `S_rotation` | 0.4285714285714287 |
| `S_reflection` | 0.5714285714285715 |
| `S_repetition` | 0.3713906763541037 |
| `S_transposition` | 0.9284766908852594 |
| `S_inversion` | 0.9284766908852594 |
| `occupy_actives` | empty |
| `transform_actives` | `transposition,inversion` |
| `transposition_k` / raw source | 3 / `chroma` |
| activation source / fit | `melody` / 0.8571428571428572 |
| `inversion_axis` / raw source | 11 / `chroma` |
| inversion activation source / fit | `melody` / 0.8571428571428572 |
| transposition support reason | `eligible:melody` |

All five support flags are eligible. The raw-best parameters (`k = 3`, axis 11) belong to the chroma route. Policy B activated the melody route. Those raw parameters are not the parameters of the active supported transformation. The active groups are still transposition and inversion, because the melody activation fit 0.8571428571428572 clears 0.70 and support passed. Window 0 of each timeline has continuation scores 0 and support reason `ineligible:no_previous_window`. There is no previous passage to continue.

**Interpretation.** On these committed windows, a high within-window rotation score does not name the continuation. The same occupy pair (`rotation,reflection` at 1) accompanies repetition on one timeline and transposition on the other. A later window can also have an empty occupy set while continuation remains active. This is a fact about these 24 windows.

## F. H2 — dynamics of occupy and continuation

**Question.** Changes in occupation and continuation need not occur at the same time, so a single combined transition label can hide different temporal behaviors.

**Data.** `analysis/validation/symmetry_transitions.csv`, for `rotation_to_reflection` and `break_aaab`. The legacy column `transition_type` is kept under the name `legacy_transition_type_compatibility`. The 23/23 synthetic check in the validation write-up inspects that legacy word. It does not validate the factorized Step 11 labels as something a listener would hear.

**Method.** Compare establishment and membership on the two blocks. Window 0 is the first observation: occupy is `initial`, continuation is `unobserved`, and kept/lost/gained are empty. Window 1 is continuation’s first real observation (`initial`), so continuation score deltas are empty at windows 0 and 1. Those empty cells are not zeros. A **later divergence** is a window at index 2 or later whose occupy establishment or membership label differs from the continuation label.

```r
h2_ids <- c("rotation_to_reflection", "break_aaab")
h2 <- transitions %>%
  dplyr::filter(.data$song_id %in% h2_ids) %>%
  dplyr::mutate(
    labels_differ = .data$occupy_establishment_change != .data$continuation_establishment_change |
      .data$occupy_membership_change != .data$continuation_membership_change,
    window_role = dplyr::case_when(
      .data$window_index_num == 0 ~ "first_observation",
      .data$window_index_num == 1 ~ "continuation_first_observation",
      .data$labels_differ ~ "later_divergence",
      TRUE ~ "later_agreement"
    )
  )
```

**Result.** Figure: [h2_occupy_vs_continuation.png](../analysis/midterm/figures/h2_occupy_vs_continuation.png). Full rows: [h2_example_transitions.csv](../analysis/midterm/tables/h2_example_transitions.csv). Divergences: [h2_divergence_windows.csv](../analysis/midterm/tables/h2_divergence_windows.csv). Counts: [h2_window_role_counts.csv](../analysis/midterm/tables/h2_window_role_counts.csv).

![Step 11 occupy and continuation labels](../analysis/midterm/figures/h2_occupy_vs_continuation.png)

Occupy is the top row of each panel. Of the 16 windows on these two timelines, 6 are later divergences, 6 are later agreements, and 4 are the first-observation rows (one occupy-initial row and one continuation-initial row on each timeline).

| Timeline | Window | Occupy | Continuation | Legacy `transition_type` (compatibility) |
| --- | ---: | --- | --- | --- |
| `rotation_to_reflection` | 3 | `lost` / `contracted` (lost `rotation,reflection`) | `remains_established` / `partial_reconfiguration` (kept `inversion`, lost `repetition`, gained `transposition`) | `transform` (`repetition` → `transposition`) |
| `rotation_to_reflection` | 4 | `unestablished` / `none` | `remains_established` / `partial_reconfiguration` | `transform` (`transposition` → `repetition`) |
| `rotation_to_reflection` | 5 | `newly_established` / `expanded` (gained `reflection`) | `remains_established` / `none` | `new_established` (`none` → `reflection`) |
| `rotation_to_reflection` | 7 | `lost` / `contracted` (lost `reflection`) | `remains_established` / `none` | `breaking` (`reflection` → `none`) |
| `break_aaab` | 6 | `remains_established` / `none` (still `rotation,reflection`; score deltas 0) | `remains_established` / `contracted` (lost `repetition`, kept `inversion`) | `breaking` (`repetition` → `none`) |
| `break_aaab` | 7 | `remains_established` / `none` | `remains_established` / `expanded` (gained `repetition`) | `new_established` (`inversion` → `repetition`) |

Window 3 is the clearest split. Occupy loses both rotation and reflection (`S_rotation` delta −0.2987012987012986, `S_reflection` delta −0.33766233766233755). Continuation stays established and reconfigures: repetition’s score delta is −0.6286093236458963 and transposition’s is 0.9284766908852594. The compatibility word is the single label `transform`. Window 6 of `break_aaab` tells the opposite timing story: occupy membership stays `none` while continuation contracts, and the compatibility word is `breaking`. Window 0 is a different kind of mismatch by construction: occupy is `initial`, continuation is `unobserved`, and the compatibility word is already `new_established`.

**Interpretation.** On these two timelines, occupy change and continuation change are not the same series. One compatibility word covers windows whose blocks moved differently. That is a description of these 16 stored rows. It is not a rate of breaking in the 2,481 MSD track rows, and it is not a listening result.

## G. H3 — across-song structure

**Question.** Across songs, rhythmic and pitch structural summaries have distinct distributions and relationships, while observed associations with available popularity variables are weak and exploratory.

**Data.** Distributions and the scatter use `analysis/features/songs.csv`: 2,481 MSD track rows with 2,307 distinct MIDI hashes. The primary unit stays the track row. The reported correlation is the committed row in `analysis/validation/feature_correlations.csv`. The popularity comparison uses only `analysis/popularity/correlations.csv` (15 production scores × 6 popularity fields, 90 rows).

**Method.** Summarize six song-level columns. The standard deviation is R’s sample sd (denominator \(n-1\)). Quartiles use R’s type-7 quantile. The means and quartiles match `analysis/studies/A_descriptive.csv`. That file’s `std` is the population standard deviation (denominator \(n\)); multiplying this table’s sd by \(\sqrt{(n-1)/n}\) reproduces it.

The main comparison is **beat-class rotational symmetry** (`rhythmic_rotational_symmetry`) against **pitch-class transposition distribution similarity** (`pitch_transpositional_symmetry`). The pitch column is the song-level distributional measure: in the scorer its canonical name is `pitch_class_transposition_distribution_similarity`, stored as one minus the circular rotation break of the 12-bin pitch-class histogram. It is not the local sequential `S_transposition` / Policy B construct. Both summaries are within-track structural summaries, one of rhythm and one of pitch, and `algebraic_identity` is false for the pair. The pair was not chosen to maximize \(|r|\). The largest \(|\mathrm{Pearson}|\) in `feature_correlations.csv` among pairs that are not algebraic identities is `overall_rhythmic_symmetry` with `ioi_palindrome_symmetry`, \(r = 0.9066465149776136\) (\(N = 2481\), class `nearly_redundant`). That pair is two views of rhythm, including a compatibility average, so it does not answer a rhythm-versus-pitch question.

Pairs such as \(R_b\) with \(R_s\) are excluded from the finding. \(R_b = 1 - R_s\) on every MSD track row. A small identity figure is included only as a teaching example.

```r
pair_x <- "rhythmic_rotational_symmetry"
pair_y <- "pitch_transpositional_symmetry"
committed_pair <- feature_corr %>%
  dplyr::filter(
    (.data$a == pair_x & .data$b == pair_y) | (.data$a == pair_y & .data$b == pair_x)
  )
sx <- blank_to_na_num(songs[[pair_x]])
sy <- blank_to_na_num(songs[[pair_y]])
ok <- !is.na(sx) & !is.na(sy)
pearson_recomputed <- stats::cor(sx[ok], sy[ok], method = "pearson")
spearman_recomputed <- stats::cor(sx[ok], sy[ok], method = "spearman")
```

The script stops if the recomputed correlation disagrees with the committed row by more than \(10^{-10}\). The absolute differences on this run are \(8.67 \times 10^{-19}\) (Pearson) and \(3.47 \times 10^{-18}\) (Spearman).

**Result, distributions.** Figure: [h3_structural_distributions.png](../analysis/midterm/figures/h3_structural_distributions.png). Table: [h3_descriptive.csv](../analysis/midterm/tables/h3_descriptive.csv). \(N = 2481\) MSD track rows in every row. The two **Main** rows are the scatter pair. The other rows are descriptive context. Sequential contour is an additional contrast, not the pitch variable in the scatter.

![Song-level rhythm and pitch distributions](../analysis/midterm/figures/h3_structural_distributions.png)

| Feature | CSV key | Role | Mean | Sample sd | Median |
| --- | --- | --- | ---: | ---: | ---: |
| Beat-class rotational symmetry | `rhythmic_rotational_symmetry` | Main | 0.8516692901699653 | 0.09696187971854356 | 0.8695950583390526 |
| Beat-class reflection | `rhythmic_reflection_symmetry` | Context | 0.8887379839515612 | 0.06507474273596618 | 0.899449499583337 |
| IOI palindrome | `ioi_palindrome_symmetry` | Context | 0.39208925842188724 | 0.28783296968391653 | 0.368421052631579 |
| Pitch-class transposition distribution similarity | `pitch_transpositional_symmetry` | Main | 0.6670020885851606 | 0.10138238926197456 | 0.6799717954279385 |
| Pitch-class inversion distribution similarity | `pitch_inversion_symmetry` | Context | 0.7857076666608382 | 0.0810956671081421 | 0.7920118314693301 |
| Sequential contour | `sequential_contour_symmetry` | Additional contrast | 0.14914850814958786 | 0.18906446914727484 | 0.055933163409798925 |

The main comparison is beat-class rotational symmetry (mean 0.8516692901699653, median 0.8695950583390526) against pitch-class transposition distribution similarity (mean 0.6670020885851606, median 0.6799717954279385). Beat-class reflection is high and tight as context (mean 0.8887379839515612, median 0.899449499583337). The IOI palindrome spreads from 0 to 1 (mean 0.39208925842188724, median 0.368421052631579). Pitch-class inversion distribution similarity is also context (mean 0.7857076666608382, median 0.7920118314693301). Sequential contour is an additional contrast, not the scatter’s pitch variable (mean 0.14914850814958786, median 0.055933163409798925; 25th percentile 0). Rhythm summaries do not share one shape with each other, and they do not share one shape with the pitch summaries.

**Result, relationship.** Figure: [h3_structural_scatter.png](../analysis/midterm/figures/h3_structural_scatter.png). Row: [h3_structural_pair.csv](../analysis/midterm/tables/h3_structural_pair.csv). The axes are beat-class rotational symmetry and pitch-class transposition distribution similarity. The CSV keys stay `rhythmic_rotational_symmetry` and `pitch_transpositional_symmetry`.

![Beat-class rotational symmetry versus pitch-class transposition distribution similarity](../analysis/midterm/figures/h3_structural_scatter.png)

Committed values on the 2,481 MSD track rows:

- Pearson \(r = 0.00627780353525151\)
- Spearman \(\rho = 0.0186042918200326\)
- `class = distinct` (the file’s label for \(|r| < 0.40\))
- `algebraic_identity = false`

Beat-class rotational symmetry and pitch-class transposition distribution similarity are almost linearly unrelated on these track rows. That is the relationship the pair was chosen to show: the two summaries are not copies of each other.

**Unique-MIDI sensitivity (table only).** The primary result above is not replaced. Table: [h3_unique_midi_sensitivity.csv](../analysis/midterm/tables/h3_unique_midi_sensitivity.csv). Before deduplicating, the script compared every hash that appears on more than one row. All 147 repeated `midi_md5` groups have identical character values on both selected columns (`n_repeated_groups_with_disagreeing_values = 0`). The sensitivity row is one deterministic representative per hash: the lexicographically smallest `song_id`, then the smallest `msd_track_id`.

| Unit | \(N\) | Pearson \(r\) | Spearman \(\rho\) |
| --- | ---: | ---: | ---: |
| Primary MSD track rows | 2481 | 0.00627780353525151 | 0.0186042918200326 |
| One row per `midi_md5` | 2307 | −0.000264208929689667 | 0.01910274966408832 |
| Absolute difference | 174 | 6.54201e-03 | 4.98458e-04 |

The deduplicated association is still near zero.

**Teaching example, not a finding.** Figure: [h3_algebraic_identity_Rb_Rs.png](../analysis/midterm/figures/h3_algebraic_identity_Rb_Rs.png). Table: [h3_algebraic_identity.csv](../analysis/midterm/tables/h3_algebraic_identity.csv).

![Algebraic identity, not a discovery](../analysis/midterm/figures/h3_algebraic_identity_Rb_Rs.png)

On all 2,481 MSD track rows, the maximum of \(|R_b - (1 - R_s)|\) is 0. Spearman’s rho is −1. The computed Pearson prints as −0.9999999999999999 because of floating-point centering of two exact complements. The line on the figure is the definition \(R_b = 1 - R_s\), not a fitted trend. **Algebraic identity, not a discovery.**

**Result, popularity.** Figure: [h3_popularity_comparison.png](../analysis/midterm/figures/h3_popularity_comparison.png). Table: [h3_popularity_comparison.csv](../analysis/midterm/tables/h3_popularity_comparison.csv). For each popularity field, this shows the largest observed \(|r|\) among the 15 precomputed metrics. It is a descriptive ceiling, not a selected predictive model or a confirmatory effect. Song hotttnesss ties two columns that are the same association written twice (`pitch_symmetry_breaking = 1 - overall_pitch_symmetry`). The committed source table is unchanged.

![Committed absolute correlations](../analysis/midterm/figures/h3_popularity_comparison.png)

| Popularity field | Metric at the largest \(\|r\|\) | \(N\) | Pearson \(r\) | Spearman \(\rho\) | FDR \(p\) | OLS \(R^2\) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `song_hotttnesss` | `pitch_symmetry_breaking` (twin: `overall_pitch_symmetry`, \(r = -0.0322781\)) | 1306 | 0.0322781 | 0.020644 | 0.852666 | 0.00104188 |
| `play_count` | `temporal_phrase_reflection_symmetry` | 951 | 0.0300491 | 0.00257536 | 0.874852 | 0.000902946 |
| `log_play_count` | `pitch_inversion_symmetry` | 951 | 0.0332215 | 0.0345909 | 0.975316 | 0.00110367 |
| `n_listeners` | `temporal_phrase_reflection_symmetry` | 951 | 0.0334103 | 0.0053613 | 0.876739 | 0.00111625 |
| `artist_hotttnesss` | `variance_breaking_strength` | 2481 | −0.052656 | −0.0121818 | 0.103334 | 0.00277266 |
| `artist_familiarity` | `temporal_phrase_reflection_symmetry` | 2480 | 0.0725272 | 0.0365598 | 0.00448807 | 0.00526019 |

The two structural features against `song_hotttnesss` are smaller still: beat-class rotational symmetry \(r = -0.023359\) and pitch-class transposition distribution similarity (`pitch_transpositional_symmetry`) \(r = -0.0254576\), both \(N = 1306\), both FDR \(p = 0.852666\).

The largest \(|r|\) in this 15-metric file is 0.0725272, with \(R^2 = 0.00526019\). That artist-familiarity FDR is small. The association is still a fraction of a percent of variance, on an artist-level field, in an observational join. Song-level hotttnesss and play-count FDRs in this file are not small. `analysis/studies/FINDINGS.md`, which also includes contextual-breaking summaries absent from the 15-metric file, reports `contextual_breaking_max` versus `song_hotttnesss` at \(r = -0.051317335017099314\) (\(N = 1306\), FDR \(p = 0.5762049363660449\)) and `contextual_breaking_mean` versus `artist_familiarity` at \(r = -0.08627888385722247\) (\(N = 2480\), FDR \(p = 0.00021075599471189634\)). Those committed magnitudes are still small. None of these correlations is a design that can show symmetry causing popularity.

**Interpretation.** On these 2,481 MSD track rows, beat-class rotational symmetry and pitch-class transposition distribution similarity have different distributions and are nearly uncorrelated. Popularity associations that were already computed are weak, and the largest \(|r|\) per field is a descriptive ceiling over 15 metrics. Missingness is part of that statement: song hotttnesss is present for 1,306 of 2,481 track rows, and Taste Profile counts for 951.

## H. Shiny modules 1–3

The app is the R Shiny reader in `shiny/`. Built-in examples still read committed tables and are not rescored. A researcher can upload one MIDI file in the current session. The app calls the existing Python package (`midi-symmetry state-export`) and does not reimplement the scores in R. Summary-table upload is not implemented. Batch MIDI upload is not implemented. What follows matches the app, as described in `docs/MIDTERM_SHINY_READINESS.md`.

### Module 1 — Local Symmetry Explorer

| | |
| --- | --- |
| Question | What mathematical structure is present here? |
| Input | One of the 13 committed timeline ids and one stored `window_index`, or one uploaded MIDI file and one of its eight windows. The window control is shared with Transitions. |
| Process | For a built-in example, filter `symmetry_states.csv`. For an upload, read the session `states.csv` from the existing Python analysis (`n_windows = 8`). Draw the five scores. Mark the selected window. Show the active sets, raw-best parameters, activation sources, and support flags. Thresholds stay the documented defaults (`ACTIVE_MIN = 0.70`). |
| Output | The score lines, the active membership, and a selected-window table. `transposition_k` and `inversion_axis` are labeled as raw-best parameters. The reading calls them the active supported parameters only when the raw source equals the activation source and the source is not `none`. |
| Tab | **Symmetry state** |

### Module 2 — Symmetry Dynamics Explorer

| | |
| --- | --- |
| Question | How does structure evolve through the song? |
| Input | The same timeline, or the same uploaded file, and the same window as Module 1. |
| Process | Read the built-in `symmetry_transitions.csv` or the session `transitions.csv`. Draw a Step 11 strip: occupy on top, continuation below, with establishment and membership change. Show the factorized table (kept, lost, gained, score deltas) joined to the active sets. Keep the legacy `transition_type` strip and the recovery columns under a **Legacy / compatibility** heading. |
| Output | Two change series, plus the compatibility word for comparison. Current membership (who is active now) and membership change (how the set differs from the previous window) are different questions, and the tab says so. |
| Tab | **Transitions** |

### Module 3 — Across-Song Relationship Explorer

| | |
| --- | --- |
| Question | What patterns and relationships appear across many songs? |
| Input | `analysis/features/songs.csv` (2,481 MSD track rows with 2,307 distinct MIDI hashes). The user picks two numeric structural columns. Identifiers, popularity fields, and columns with fewer than two distinct values are excluded. |
| Process | Scatter the finite corpus pairs. Report Pearson \(r\), Spearman rho, and \(N\) for that corpus only. If an upload has both selected fields, draw it as a distinguished overlay and show its one-row structural summary. Do not add that row to N, \(r\), or rho. If the pair is an algebraic identity, show the warning **Algebraic identity, not a discovery.** The explicit list includes `rhythmic_symmetry_breaking = 1 - overall_rhythmic_symmetry`, `pitch_symmetry_breaking = 1 - overall_pitch_symmetry`, \(R_b = 1 - R_s\), and \(P_b = 1 - P_s\). |
| Output | A structural scatter, an optional uploaded-file overlay, and, for identity pairs, the warning. The plot does not fit a new regression. Popularity stays on the legacy **Popularity analysis** tab. The corpus is not a normative population. |
| Tab | **Across songs** |

A short demo that uses all three tabs is in `docs/MIDTERM_PRESENTATION_OUTLINE.md`. The worked window is `rotation_to_reflection` window 3, the same window as in section E.

## I. Limitations

- H1 and H2 describe 13 example timelines (104 windows). Three of those timelines are real MIDI files rescored with the current code. They are not a sample of the 2,481 MSD track rows, and `songs.csv` has no \(S_t\) columns and no Step 11 columns.
- The primary across-song analysis uses MSD track rows. Because some track rows share the same MIDI hash, identical MIDI-derived structural values can receive more than one track-level observation. A unique-MIDI sensitivity analysis is reported separately.
- The 23/23 synthetic oracle checks legacy compatibility behavior. It does not show that Step 11 labels match what a listener hears.
- `ACTIVE_MIN = 0.70`, the support counts, and the other named cuts are documented defaults. They were not fitted to labels. `BROKEN_MAX = 0.45` is named and unused by the classifier.
- Nothing here shows that the scores measure what listeners perceive as symmetry.
- The popularity results are observational correlations on incomplete joins. They cannot show that symmetry causes popularity, streams, or genre.
- \(R_s\) and \(P_s\) are compatibility averages. \(R_s\) weights beat-class rotation, beat-class reflection, and the IOI palindrome equally. Ordered melodic transposition and inversion are not inside \(P_s\).
- LMD-matched is a transcription corpus, concentrated in the music people wrote down as MIDI. The draw is 2,481 MSD track rows with 2,307 distinct MIDI hashes, from a frame of 31,034 tracks, not a census of MSD.
- 1,133 MSD track rows have `year <= 0`. That value is missing/unknown. It is not a historical year and is not analyzed as a numeric year. Genre is labeled for 762 tracks.
- The app can accept one user MIDI file for the current session. It cannot accept a user summary table or a batch of MIDI files. The upload is not added to `songs.csv`.

## J. Next steps

- If a later study needs rates of occupy and continuation change, run the current state code on the extracted songs and keep the thresholds fixed. That table does not exist yet. Do not read the 13 timelines as those rates.
- A listening study would be required before any claim about perception. The synthetic oracle is the wrong instrument for that claim.
- Leave `ACTIVE_MIN` and the support rule fixed unless a separate design review changes them. Do not choose a threshold because it increases the 23/23 count or a popularity correlation.
- Report popularity with its \(N\), its FDR, and its \(R^2\). Keep algebraic complements (\(R_b\) and \(R_s\), pitch breaking and overall pitch symmetry) labeled as identities.
- The committed-example demo path remains the way to explain Policy B and Step 11. A researcher-use demo, one uploaded MIDI through Modules 1–3 and the downloads, is now in the app. Summary-table upload and batch MIDI upload are not.
