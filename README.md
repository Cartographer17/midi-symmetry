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

Runtime dependency: [`mido`](https://pypi.org/project/mido/). Tests use `pytest`.

## Run

```bash
midi-symmetry --demo
midi-symmetry path/to/file.mid
midi-symmetry path/to/file.mid --json -o scores.json
midi-symmetry path/to/midi-folder --verbose
```

`python -m midi_symmetry` is the same as the `midi-symmetry` command.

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

Pitch **transpositional** symmetry is not expected to rank those two files the same way: a scattered chromatic texture can be *more* transpositional than a diatonic melody. That is a property of the metric, not a bug. Unit tests use a single pitch class (inversion yes, transposition no) and a whole-tone collection (transposition yes).

## Metric definitions

Times are quarter-note beats. The MIDI time signature sets bar length (default 4/4). General MIDI channel 10 (index 9) is percussion: it counts for rhythm, not for pitch-class or melody.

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

Coverage includes rotation vs reflection, transposition vs inversion, the 15-key surface, MIDI round-trip, and the CLI. The main fixture property: the symmetric sample is more symmetric (and less breaking) on the core rhythm, inversion, phrase, and repetition axes.

## Limitations

- Melody is the highest note at each onset; inner voices live only in the pitch-class histogram.
- Form windows are equal in time, not phrase-aware.
- Transpositional symmetry is distributional (pitch-class necklace), not “this motive sequences by a fifth.”
- Scores are not quality ratings. High breaking means “through-composed / unbalanced,” not “badly written.”
- MIDI only (no audio).
