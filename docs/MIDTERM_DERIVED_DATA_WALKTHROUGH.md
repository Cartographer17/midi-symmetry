# Derived-data walkthrough

This is the pipeline that the current repository actually runs. It is the code to put on slides between “the dataset” and the three EDA questions. R Shiny is the last reader of the exported tables. It does not re-parse MIDI, and this note does not port it to Python.

Two layers, in order:

| Layer | From | To |
| --- | --- | --- |
| **Preprocessing** | A raw MIDI file (timestamped messages) | A standardized `Note` list inside a `MidiPerformance` |
| **Derived feature generation** | Those notes | Histograms and sequences, window scores, song-level scores, support flags, active local state, factorized transitions, and the CSV tables |

## Observation levels

| Level | Unit | Where it lives | What it is not |
| --- | --- | --- | --- |
| Note / event | One sounding note: pitch, onset, duration, velocity, channel | In memory, as `Note`. No note-level table is written under `analysis/` | Not a window score and not a song mean |
| Time window | One equal-time slice of one MIDI | `analysis/features/windows.csv` (production necklace and generic `B_t`, 29748 rows). Separately, `analysis/validation/symmetry_states.csv` and `symmetry_transitions.csv` (local `S_t` on 13 timelines × 8 windows) | A production window row is not an `S_t` row |
| MIDI / song summary | One file, and in this sample one MSD track | `analysis/features/songs.csv` (2481 rows) and the popularity and studies tables built from it | Not a claim about one bar |

`analysis/studies/H_events.json` is the timing of the strongest *contextual-breaking peak* in a song. It is not a table of MIDI note-on events.

## Stage 1 — MIDI messages to notes (preprocessing)

**Input.** A Standard MIDI file: tracks of messages (`note_on`, `note_off`, `time_signature`, `set_tempo`) whose `time` field is a delta in ticks.

**What the code does.** `parse_midi` merges the tracks, walks messages in tick order, and pairs each note-on with the matching note-off on the same channel and pitch. Time is converted from ticks to quarter-note beats. A `note_on` with velocity 0 counts as a note-off. Every `time_signature` message overwrites `numerator` and `denominator`; there is no “first signature only” flag. After the loop, one `beats_per_bar = numerator * (4.0 / denominator)` is stored from those last values (the initial pair is 4/4 if no signature appears). Tempo is the exception: `set_tempo` is kept only while `saw_tempo` is false, so only the first tempo is stored. Unmatched note-ons are closed at the last tick (that flush is below the excerpt).

**Output.** A `MidiPerformance`: a tuple of `Note`, plus `ticks_per_beat`, `beats_per_bar`, numerator, denominator, and tempo.

**Why.** Later math never sees MIDI ticks or running status. Rhythm, pitch, windows, and state all consume `Note`.

**Source.** `src/midi_symmetry/notes.py`, `parse_midi`. The loop below is the pairing core. The same loop also updates time signature and tempo; those branches are omitted here.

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

## Stage 2 — the standardized note (preprocessing)

**Input.** The paired message fields.

**What the code does.** `Note` stores pitch, onset, duration, velocity, and channel. Pitch class is `pitch % 12`. Weight, used as mass in pitch histograms, is duration times velocity/127. Channel 9 is General MIDI percussion (`is_drum`). `MidiPerformance.pitched_notes` drops drums.

**Output.** One note object per sounding event. Drums remain in the list for rhythm and are skipped for pitch.

**Why.** Octave is discarded only when a later function asks for pitch class. Onset in beats is what windowing and beat-class binning divide. Velocity stays on the note so histograms can weight loud notes more than quiet ones.

**Source.** `src/midi_symmetry/notes.py`, class `Note`. `offset` and `is_drum` are omitted below; both are properties of the same class.

```python
@dataclass(frozen=True)
class Note:
    """A single MIDI note, with time in quarter-note beats."""

    pitch: int
    onset: float
    duration: float
    velocity: int = 80
    channel: int = 0

    @property
    def pitch_class(self) -> int:
        return self.pitch % 12

    @property
    def weight(self) -> float:
        """Duration scaled by velocity; used as musical mass."""
        return max(self.duration, 0.0) * (self.velocity / 127.0)
```

`analyze_midi` is the one-line handoff from preprocessing to derived scores: `analyze_performance(parse_midi(source))` in `src/midi_symmetry/analyze.py`.

## Stage 3 — rhythm representation (derived)

**Input.** Notes, plus the single `beats_per_bar` on `MidiPerformance`. That length comes from the last `time_signature` in the file, or from the default 4/4 when the file has none.

**What the code does.** Two representations are built.

- Inter-onset intervals from unique quantized onsets, then an L1 comparison of that IOI list with its reverse (`ioi_palindrome_break`). This is a whole-span contour, not a bar necklace.
- A 16-bin beat-class histogram. Each onset is folded into the bar by `onset % bar`, then truncated into one of 16 bins. The bin is incremented by velocity/127.

**Output.** A length-16 histogram, and later a residual and a best shift or axis from `circular_rotation_break` / `circular_reflection_break`.

**Why.** “Is this bar rotationally even?” is a question about a circular histogram, not about the MIDI messages. Sixteen bins are a fixed choice (`BEAT_CLASS_BINS`), not a fitted resolution. In 4/4 a bin is a sixteenth note. The identity rotation is a perfect match of any histogram with itself, so it is excluded and cannot count as symmetry.

**Source.** `src/midi_symmetry/rhythm.py`, `beat_class_histogram`. The rotation residual it is passed to is `src/midi_symmetry/mathutil.py`, `circular_rotation_break`. The reflection function is the same file, with axis `a` and index `(a - p) mod n`.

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

```python
n = len(hist)
h = l1_normalize(hist)
best = 1.0
best_shift = 1
for shift in range(1, n):
    residual = 0.0
    for p in range(n):
        residual += abs(h[p] - h[(p + shift) % n])
    residual *= 0.5
    if residual < best:
        best = residual
        best_shift = shift
return best, best_shift
```

The second excerpt omits the two early returns in `circular_rotation_break` (`n <= 1`, and an all-zero histogram). The symmetry score used downstream is `1 - residual`.

`rhythm_score` then packages rotational symmetry, reflection symmetry, and IOI-palindrome symmetry. Their equal-weight mean is the song-level `overall_rhythmic_symmetry` (`R_s`). That mean is a compatibility aggregate. It is not the local occupy vector.

## Stage 4 — pitch representation (derived)

**Input.** The same notes. Drums are skipped.

**What the code does.** Two different objects are built from pitch. They must not be given the same name in the report.

1. **Distributional.** `pitch_class_histogram` is 12 bins. Mass is `note.weight` (duration × velocity/127). Transposition is the best non-zero rotation of that histogram. Inversion is the best circular reflection. Those are the Part 1 keys `pitch_transpositional_symmetry` and `pitch_inversion_symmetry`. Schema 0.8’s canonical names are `pitch_class_transposition_distribution_similarity` and `pitch_class_inversion_distribution_similarity`. A shuffled line with the same histogram can still score high.
2. **Sequential.** `melody_contour` keeps the highest pitch at each onset quantized to 1/32 beat. `pitch_class_sequence` reduces that contour to pitch classes. `align_melodic_transform` searches `k` for `y_i ≈ x_i + k (mod 12)` or an axis `a` for `y_i ≈ a - x_i (mod 12)`. The score is `1 - (mean circular distance)/6`. Confidence is the fraction of exact matches. For a transposition, `k = 0` is the identity and is not called a sequence.

**Output.** Histogram scores in `[0, 1]` with a best shift or axis, and sequential scores with `k` or axis, alignment length `n`, and confidence.

**Why.** “The pitch-class collection is symmetric” and “this motive was transposed” are different claims. `P_s` averages the two distributional scores and a sequential *contour retrograde*. It does not include `melodic_transposition_symmetry` or `melodic_inversion_symmetry`.

**Source.** `src/midi_symmetry/pitch.py`, `pitch_class_histogram` and `_align_transform` (called by `align_melodic_transform`). The search over prefix/suffix alignments in `_best_self_alignment` is omitted; it is what picks *which* span of a whole piece is compared at song level.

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
for p in params:
    if kind == "transpose" and (not allow_identity) and p == 0:
        continue
    dists = []
    for i in range(n):
        pred = (xs[i] + p) % 12 if kind == "transpose" else (p - xs[i]) % 12
        dists.append(circular_pc_distance(pred, ys[i]))
    mean_d = sum(dists) / n
    score = 1.0 - (mean_d / 6.0)
    exact = sum(1 for d in dists if d == 0) / n
```

The candidate-ranking that follows this loop (keep the higher score, then the higher confidence) is omitted.

## Stage 5 — windows and chroma (derived)

**Input.** Notes, the onset of the first note, and the offset of the last.

**What the code does.** `choose_window_count` picks `K` from `{4, 6, 8, 9, 12}` nearest the number of bars. `notes_by_onset_window` drops each note into a bucket by onset. `chroma_windows` builds a 12-bin pitch-class vector per window, with mass equal to the overlap of the note with the window times velocity/127. Drums do not enter those 12 bins; they accumulate a separate onset-energy list. The return is all-or-nothing for the sequence: if any window has pitched chroma mass, every window is returned as a 12-dimensional vector, including windows whose chroma is all zeros. Only when every window’s chroma sums to zero does the function return the one-dimensional onset-energy fallback, and then it returns that fallback for the full sequence. One empty window does not switch that window to onset energy while its neighbors stay 12-dimensional.

**Output.** `K` vectors and `K` note buckets. The vectors are 12-dimensional whenever any window has pitched chroma mass. They are one-dimensional onset energy only when the whole sequence has none. On the extracted sample this is 29748 window rows across 2481 songs (`n_windows` varies per song inside that candidate set).

**Why.** Form scores (phrase reflection, repetition) compare windows with windows. The local state series compares a window with the previous window. Neither comparison can start from a single song-level histogram.

**Source.** `src/midi_symmetry/form.py`, `chroma_windows`. The drum branch that fills `onset_energy` is omitted. The return choice is the next statements after this loop: `if any(sum(w) > 0 for w in windows): return windows`, otherwise `return [[energy] for energy in onset_energy]`. The loop below is the pitched overlap.

```python
n0, n1 = note.onset, note.offset
for i in range(k):
    w0 = start + i * width
    w1 = w0 + width
    overlap = min(n1, w1) - max(n0, w0)
    if overlap > 0:
        windows[i][note.pitch_class] += overlap * (note.velocity / 127.0)
```

`form_score` then takes cosine similarities: first half vs second half, window `i` vs window `K-1-i`, first third vs last third, and the best positive lag. The maximum of the first three becomes the legacy form residual. The maximum of AA, ABA, and the lag becomes `repetition_self_similarity` (metric 6 of the 15). That song-level repetition is not `S_repetition`.

## Stage 6 — song-level scores and the production window table (derived)

**Input.** The note list and `beats_per_bar`.

**What the code does.** `analyze_notes` calls `pitch_score`, `rhythm_score`, and `form_score`, builds the local breaking series, then calls `build_windows` on the same cuts. `window_rhythm_symmetry` is the mean of `1 - rotation residual` and `1 - reflection residual` inside the bucket. `window_pitch_symmetry` is the mean of the two distributional pitch-class scores. Contextual breaking uses the mean of prior windows as the prediction (`contextual.predicted_window`): `C_t` is how tightly those priors agree, `D_t` is `1 - cosine` to that mean, and `B_t = C_t * D_t`.

**Output.** A `Scores` object with the 15 production keys, plus one dict per window. `extract_tree` writes the song row to `analysis/features/songs.csv` and the window rows to `analysis/features/windows.csv`.

**Why.** This is the across-song table (Module 3) and the legacy Windows tab. It is also the source of `R_s`, `P_s`, and generic `B_t`, which the validation verdicts demote. It is not the local `S_t` state.

**Source.** `src/midi_symmetry/analyze.py`, `analyze_notes`, and `src/midi_symmetry/windows.py`, `build_windows`.

```python
pitch = pitch_score(notes)
rhythm = rhythm_score(notes, beats_per_bar=beats_per_bar)
form = form_score(notes, beats_per_bar=beats_per_bar)
series = local_breaking_series(
    notes,
    form["features"],
    float(form["start"]),
    float(form["end"]),
    beats_per_bar,
)
```

```python
r_sym = window_rhythm_symmetry(bucket, beats_per_bar=beats_per_bar)
p_sym = window_pitch_symmetry(bucket)
n_pitched = sum(1 for n in bucket if not n.is_drum)
internal = internal_break(bucket, beats_per_bar)
unmatched = 1.0 - partner_similarity(chroma, i)
pc = pitch_ctx[i]
rc = rhythm_ctx[i]
c_combined = 0.5 * rc["established_pattern_confidence"] + 0.5 * pc["established_pattern_confidence"]
b_combined = 0.5 * rc["contextual_breaking"] + 0.5 * pc["contextual_breaking"]
```

The row dict that stores `rhythm_symmetry`, `pitch_symmetry`, and `contextual_breaking` is the next statement in `build_windows` and is omitted here. Column names are `WINDOW_COLUMNS` in the same file. `songs.csv` then stores means and maxima of those window series (`contextual_breaking_mean`, and the matching rhythm and pitch summaries).

## Stage 7 — local occupy scores and support (derived)

**Input.** The notes whose onset falls in one state window. The state prototype uses a fixed `n_windows` (8 on the committed timelines), not the `{4,6,8,9,12}` rule from extract. Same bucketing function (`notes_by_onset_window`), different `K`.

**What the code does.** `_window_occupy` rebuilds the 16-bin beat-class histogram and records `1 - residual` as `S_rotation` and `S_reflection`, with `rotation_offset` and `reflection_axis`. It also stores the IOI palindrome and the two distributional pitch-class scores for that window. Support for rotation and reflection is one shared rhythmic check: positive rhythm energy, at least three distinct onsets, and at least three occupied beat classes. Failure is recorded as `ineligible:` plus the failed check names.

**Output.** Occupy scores, parameters, and `rotation_support_eligible` / `reflection_support_eligible` on the state row.

**Why.** A high necklace score on a silent or one-note window is not evidence of a groove. The support flag is what later blocks that score from becoming an active group. The score itself is still stored.

**Source.** `src/midi_symmetry/symmetry_state.py`, `_window_occupy`. The call into `circular_rotation_break` is the same residual as Stage 3.

```python
support_checks = (
    ("rhythm_energy", rhythm_energy > 0),
    ("distinct_onsets", n_onsets >= 3),
    ("occupied_beat_classes", n_beat_classes >= 3),
)
occupy_supported = all(passed for _name, passed in support_checks)
```

```python
rot_res, rot_s = circular_rotation_break(hist)
ref_res, ref_a = circular_reflection_break(hist)
pitch = pitch_score(notes)
return {
    "S_rotation": float(1.0 - rot_res),
    "S_reflection": float(1.0 - ref_res),
    "rotation_offset": int(rot_s),
    "reflection_axis": int(ref_a),
    "S_ioi_palindrome": float(1.0 - ioi_palindrome_break(notes)),
    "S_pc_transposition_distribution": float(pitch["transpositional_symmetry"]),
    "S_pc_inversion_distribution": float(pitch["inversion_symmetry"]),
```

The same `return` continues with note counts and then `rotation_support_eligible` / `reflection_support_eligible` set from `occupy_supported`. Those later keys are omitted here.

## Stage 8 — continuation scores, parameters, and support (derived)

**Input.** The previous window’s chroma, rhythm histogram, and notes, and the current window’s. There is no previous window at `t = 0`, so continuation scores stay at the blank (zeros, null parameters, support ineligible).

**What the code does.** `_continuation` compares the two windows in several ways.

- `S_repetition` is the cosine of the two chroma vectors. `S_rhythm_repeat` is the cosine of the two beat-class histograms and is stored beside repetition so a transposed phrase is not called a rhythm copy.
- Sequential transposition and inversion use `align_melodic_transform` on the two windows’ top-voice pitch-class sequences. A chroma-histogram rotation (`group_actions._best_rotation`) or reflection can outscore the melody alignment. Identity `k = 0` is zeroed, because that case is repetition.
- `source_transposition` and `transposition_k` come from that raw comparison (`seq_t` versus `chroma_t`). The same split sets `source_inversion` and `inversion_axis`. These are the raw-best route and its parameter. `transposition_confidence` and `inversion_confidence` travel with that same raw route.
- Support for repetition requires pitched chroma energy and at least two pitched attacks in both windows (`_repetition_support`). Transform support is evaluated separately for melody and for chroma.
- Policy B activation is a second choice. `_support_first_candidate` keeps the higher fit among sources that pass support. That writes `transposition_activation_fit` / `transposition_activation_source` and the inversion pair. `activation_source` can be `"melody"`, `"chroma"`, or `"none"`, and it can differ from `source_transposition` or `source_inversion`. When they differ, `transposition_k` and `inversion_axis` still belong to the raw-best route. They describe the active supported transformation only when the raw source equals the activation source.

**Output.** `S_repetition`, `S_transposition`, `S_inversion` (raw-best scores), `transposition_k`, `transposition_confidence`, `inversion_axis`, `inversion_confidence`, `source_transposition`, `source_inversion`, the activation fit and activation source, and the support flags and reasons.

**Why.** The raw-best `k` or axis is the parameter of whichever measurement scored higher before support. It is not automatically the parameter of the group that Policy B activates. Active continuation sets later use `transposition_activation_fit` and `inversion_activation_fit` (`_activation_cont_map`), not the raw `S_transposition` / `S_inversion` alone. Module 2 still needs a score on every window, including windows that fail support, so a later delta is a difference of stored fits rather than a missing row.

**Source.** `src/midi_symmetry/symmetry_state.py`, `_continuation`. The long support bookkeeping after the score choice is omitted.

```python
mx = pitch_class_sequence(prev["notes"])
my = pitch_class_sequence(curr["notes"])
mel_t = align_melodic_transform(mx, my, kind="transpose", allow_identity=True)
mel_i = align_melodic_transform(mx, my, kind="invert", allow_identity=True)

seq_t = float(mel_t["score"]) if int(mel_t["parameter"]) != 0 else 0.0
chroma_t = float(clamp01(max(0.0, tr_fit))) if tr_k not in (None, 0) else 0.0
if seq_t >= chroma_t:
    t_score, t_src, t_k = seq_t, "melody", int(mel_t["parameter"]) if seq_t > 0 else None
else:
    t_score, t_src, t_k = chroma_t, "chroma", int(tr_k) if chroma_t > 0 else None
```

`tr_k` and `tr_fit` come from `_best_rotation` on the previous and current chroma, a few lines above this excerpt. This block stores the raw-best route (`t_src`, `t_k`). `transposition_activation_source` is assigned later, by `_support_first_candidate`, and is not part of this excerpt. The inversion pair follows the same pattern.

## Stage 9 — active local state (derived)

**Input.** Occupy scores, Policy B continuation fits, and the boolean support map.

**What the code does.** `_soft_actives` ranks groups that pass support and keeps those with score `>= ACTIVE_MIN` (0.70 in `src/midi_symmetry/thresholds.py`). Several groups may pass. None may pass. There is no forced single winner. If the top two supported scores are within `AMBIGUITY_GAP` (0.10) and the runner-up is at least `AMBIGUITY_FLOOR` (0.65), the row is marked ambiguous. `analyze_state_series` runs this twice: once on occupy (`rotation`, `reflection`) and once on continuation (`repetition`, `transposition`, `inversion`). The displayed active list is continuation groups first, then occupy groups. Dominant `g` is the continuation dominant when one exists, otherwise the occupy dominant.

**Output.** `occupy_actives`, `transform_actives`, `active_groups`, `n_active`, `dominant_g`, `ambiguous`, `competitor_g` on each state row.

**Why.** The EDA question is “which structure is present,” and the answer is allowed to be several, or none. Thresholds are documented constants. They were not fit to labels. The committed CSV already applied them; the report should not slide them.

**Source.** `src/midi_symmetry/symmetry_state.py`, `_soft_actives`.

```python
ranked = sorted(
    ((group, score) for group, score in scores.items() if support.get(group, False)),
    key=lambda kv: -kv[1],
)
actives = [g for g, s in ranked if s >= ACTIVE_MIN]
if not ranked or ranked[0][1] < ACTIVE_MIN:
    return [], "none", False, ""
```

The ambiguity test on `ranked[1]` is the next branch of the same function and is omitted here.

Per-group `B_g,t = C_g,t * D_g,t` is filled after the active sets. `C` is the previous window’s legacy (confidence-gated) score for that group. `D` is one minus the current score. This is the experimental breaking vector on the Transitions tab. It is not the production mean-of-priors `B_t` in `windows.csv`.

## Stage 10 — factorized transitions, then the legacy word (derived)

**Input.** The active sets and the raw scores of window `t` and window `t-1`.

**What the code does.** `_build_transitions` calls `_factorized_transition` twice.

- Occupy is observed at every window, including the first. The first observation is `initial` / `initial`, with empty kept/lost/gained lists and null score deltas. Later windows get an establishment change (`unestablished`, `newly_established`, `lost`, `remains_established`) and a membership change (`none`, `expanded`, `contracted`, `partial_reconfiguration`, `total_reconfiguration`), plus `current_score - prior_score` for rotation and reflection.
- Continuation is `unobserved` at `t = 0`. Its first real observation is `t = 1`, also `initial`, so continuation deltas are null at both `t = 0` and `t = 1`.

Only after those fields are stored does the function compute legacy `transition_type` from the continuation sets, with a narrow override from the occupy sets. The words are `preservation`, `weakening`, `breaking`, `transform`, `new_established`, and `unestablished`. Weakening is a drop of at least `WEAK_DROP` (0.12) inside the same group. Recovery, material recovery, persistence, regime change, and break duration are computed from that legacy word. Step 11 does not redefine them.

**Output.** One transition row per state window: the `occupy_*` fields, the `continuation_*` fields, and `transition_type`, `from_g`, `to_g`.

**Why.** One word cannot say “the necklace lost rotation” and “the continuation stayed a transposition” at the same time. Hypothesis 2 is the comparison of these two blocks with the legacy column. Both are already in `symmetry_transitions.csv`.

**Source.** `src/midi_symmetry/symmetry_state.py`, `_factorized_transition` and the call site in `_build_transitions`.

```python
if not prior_set and not current_set:
    establishment = "unestablished"
elif not prior_set:
    establishment = "newly_established"
elif not current_set:
    establishment = "lost"
else:
    establishment = "remains_established"

if not lost and not gained:
    membership = "none"
elif not lost:
    membership = "expanded"
elif not gained:
    membership = "contracted"
elif kept:
    membership = "partial_reconfiguration"
else:
    membership = "total_reconfiguration"
```

That branch is the observed, non-initial case. The function’s earlier branches set `unobserved` when continuation has not started, and `initial` when `prior_scores is None`.

```python
factorized = {
    **_factorized_transition(
        "occupy",
        OCCUPY_GROUPS,
        prior_occ,
        cur_occ,
        _occupy_map(prev) if prev else None,
        _occupy_map(row),
    ),
    **_factorized_transition(
        "continuation",
        CONTINUATION_GROUPS,
        prior_cont if t > 1 else [],
        cur_cont if t > 0 else [],
        _raw_cont_map(prev) if t > 1 else None,
        _raw_cont_map(row),
        observed=t > 0,
    ),
}
```

The legacy `_transition_type(...)` call and the occupy-override `if` statements follow this dict in the same function. They are omitted here so the slide does not mix the scientific fields with the compatibility projection.

## Stage 11 — exported tables (derived)

**Input.** The in-memory song, window, state, and transition rows.

**What the code does.** Two writers, two directories.

- `extract_tree` (`src/midi_symmetry/extract.py`) writes `analysis/features/songs.csv`, `windows.csv`, and `exclusions.csv`. Genre, Echo Nest fields, and Taste Profile plays are joins onto the song row when the external files were provided at extract time. They are not computed from the MIDI.
- The validation state prototype writes `analysis/validation/symmetry_states.csv` and `symmetry_transitions.csv` (`src/midi_symmetry/validation/state_prototype.py`, calling `analyze_state_series`). `analyze-studies` and `analyze-popularity` write `analysis/studies/` and `analysis/popularity/` from the feature tables. They do not re-parse MIDI.

**Output.** The CSVs named in the EDA plan. Current sizes: 2481 songs, 29748 production windows, 104 state rows, 104 transition rows (69 columns, including both Step 11 prefixes and `transition_type`).

**Why.** The midterm EDA and the Shiny app are supposed to read these files. Re-deriving a score in the report with a different cut would no longer be the system the app displays.

## Stage 12 — R Shiny reads the tables

**Input.** The CSVs above. Preference order is `analysis/...` when the app is started from `shiny/`, then the bundled copies under `shiny/data/`.

**What the code does.** `load_analysis` reads correlations, the joined 15-score table, the production window CSV, the studies CSVs listed in `load_studies`, and the validation CSVs in `load_validation`. Flags such as `ambiguous` and `material_recovered` are coerced to booleans. The server then filters a timeline with `dplyr::filter(st, song_id == selected)` and plots a fixed set of columns. It does not call Python.

**Output.** The tabs in `shiny/app.R`: Overview, Symmetry state, Transitions, Validation, Algorithms, Scores, and the Legacy Part 1 menu (Data / popularity, Popularity analysis, Windows, Studies A–I).

**Why.** This is the connection from derived data to the three modules. The connection is a column subset. `load_validation` reads every column of `symmetry_transitions.csv`, including `occupy_establishment_change` and `continuation_membership_change`. `output$trans_table` then passes only the legacy columns to the widget. The audit lists that gap. Nothing in this stage changes a score.

**Source.** `shiny/R/load_data.R`, `load_validation`.

```r
list(
  dir = root,
  states = read_if("symmetry_states.csv"),
  transitions = read_if("symmetry_transitions.csv"),
  synthetics = read_if("state_transition_synthetics.csv"),
  periodicity = read_if("periodicity_analysis.csv"),
  multimidi = read_if("conditional_multimidi_reliability.csv"),
  vs_generic = read_if("state_vs_generic_change.csv"),
  breaking = read_if("transformation_breaking.csv"),
  pitch_seq = read_if("pitch_sequence_validation.csv"),
  timelines = read_if(file.path("example_timelines", "timelines.csv")),
  verdicts = verdicts
)
```

The excerpt omits the markdown-findings fields that the same list also returns.

## What to say on one slide

Preprocessing stops at `Note`. Everything after that is a derived representation: a histogram or a sequence, a window score, a support bit, an active set, or a transition label. The 15-score song table and the `S_t` timeline table are both derived, and they are not the same table. Shiny displays a subset of the columns those writers already stored.
