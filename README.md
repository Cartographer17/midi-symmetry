# midi-symmetry

Measure how much a MIDI performance **breaks symmetry** along three musical axes:

1. **Pitch** — pitch-class inversion and melodic palindrome / retrograde inversion
2. **Rhythm** — inter-onset palindrome and bar-cycle reflection
3. **Form** — whether large-scale sections repeat, return (ABA), or mirror (arch)

Each score is a number in **\[0, 1\]**:

| Score | Meaning |
| --- | --- |
| **0.0** | A clear symmetry is present (the best-fitting axis/model fits well) |
| **~0.3** | Some imbalance remains after choosing the best symmetry |
| **1.0** | Strongly asymmetric; no inversion, palindrome, repetition, or return explains the data |

The tool always searches for the *best* symmetry of each kind, then reports the residual. A C-major scale can score low on pitch even if it is not a palindrome, because the diatonic collection is inversion-symmetric and an ascending line is a retrograde inversion.

## Install

Python 3.10+ is required.

```bash
git clone https://github.com/Cartographer17/midi-symmetry.git
cd midi-symmetry
pip install -e ".[dev]"
```

Runtime dependency: [`mido`](https://pypi.org/project/mido/) (MIDI parse/write). Tests use `pytest`.

## Run

```bash
# bundled examples (symmetric vs through-composed)
midi-symmetry --demo

# any MIDI file
midi-symmetry path/to/file.mid

# JSON, plus write a file
midi-symmetry path/to/file.mid --json -o scores.json

# every .mid in a folder
midi-symmetry path/to/midi-folder --verbose
```

`python -m midi_symmetry` is equivalent to the `midi-symmetry` command.

Write the two example files anywhere:

```bash
midi-symmetry --write-samples samples/
midi-symmetry samples/symmetric.mid
```

This repo already includes those files under `samples/`.

### Sample output

On the bundled fixtures (exact values may shift slightly with parser rounding):

```
samples/symmetric.mid
  Pitch    0.038   even C-major palindrome, repeated
  Rhythm   0.000   quarter-note grid
  Form     0.000   the same phrase four times (AA / arch / ABA all match)

samples/asymmetric.mid
  Pitch    0.660   jagged register, no inversion palindrome
  Rhythm   0.627   irregular IOIs
  Form     0.697   through-composed; no return
```

## What the scores measure

All residuals use non-drum notes for pitch and form chroma. General MIDI channel 10 (MIDI channel index 9) is treated as percussion: it counts for rhythm, not for pitch-class or melody.

Times are quarter-note beats. The MIDI time signature sets bar length (default 4/4).

### Pitch

Let \(h\) be the 12-bin pitch-class histogram, weighted by `duration * velocity/127`.

For each inversion axis \(a \in \{0,\dots,11\}\):

\[
I_a(p) = (a - p) \bmod 12, \qquad
r(a) = \tfrac12 \sum_p \bigl|h[p] - h[I_a(p)]\bigr|
\]

**Pitch-class inversion break** is \(\min_a r(a)\). It is 0 when some reflection (around a note or between two notes) leaves the distribution unchanged.

**Melodic retrograde break** takes the highest pitch at each onset (a melody-line heuristic) \(p_0,\dots,p_{n-1}\) and scores mean \(|p_i - p_{n-1-i}| / 12\), clipped to 1.

**Retrograde-inversion break** scores mean \(|p_i + p_{n-1-i} - \mathrm{axis}| / 12\), where the axis is the mean pairwise sum. It is 0 when the line is an inversion palindrome (including many straight scales).

\[
\text{pitch} = \tfrac12\,\text{pc-break} + \tfrac12\,\min(\text{retrograde}, \text{RI})
\]

### Rhythm

**IOI palindrome break:** inter-onset intervals \(d_i\) versus `reverse(d)`, mean absolute deviation divided by the mean IOI, clipped to 1. A grid of equal notes is 0.

**Beat-class reflection break:** onsets folded into 16 bins per bar, then the same circular-reflection residual as pitch class. A one-sided syncopation is high; a palindromic or evenly gridded bar profile is low.

\[
\text{rhythm} = \tfrac12\,\text{IOI-break} + \tfrac12\,\text{beat-class-break}
\]

These are *reflection* symmetries, not translational meter. A groove can be perfectly periodic and still break reflection symmetry.

### Form

The piece is sliced into \(K \in \{4,6,8,9,12\}\) equal-time windows (chosen to track the number of bars). Each window is a 12-dimensional chroma vector (notes contribute by overlap duration). Three cosine similarities are computed:

| Model | Comparison |
| --- | --- |
| **Repetition (AA)** | First half vs second half (means, and pairwise \(F_i\) vs \(F_{i+K/2}\) when \(K\) is even) |
| **Palindrome / arch** | Mean cosine of \(F_i\) vs \(F_{K-1-i}\) |
| **Ternary return (ABA)** | Mean of the first third vs mean of the last third |

\[
\text{form} = 1 - \max(\text{AA}, \text{arch}, \text{ABA})
\]

Looping, mirrored, or ABA layouts score low. Through-composed music with no returning material scores high.

Empty files, or files with no pitched notes, score 0 on the axes that have no data (vacuous symmetry) rather than 1.

## Library API

```python
from midi_symmetry import analyze_midi, analyze_notes, parse_midi

scores = analyze_midi("samples/symmetric.mid")
print(scores.pitch, scores.rhythm, scores.form)
print(scores.details["pitch"]["best_inversion_axis"])

performance = parse_midi("samples/asymmetric.mid")
scores = analyze_notes(performance.notes, beats_per_bar=performance.beats_per_bar)
```

Generate the bundled fixtures in memory or on disk:

```python
from midi_symmetry.fixtures import symmetric_notes, write_sample_dir

write_sample_dir("samples/")
```

## Tests

```bash
pytest
```

Tests cover the reflection math, each scoring axis, MIDI round-trip, and the CLI. The property that matters most: the symmetric fixture is lower than the asymmetric fixture on **all three** scores.

## Limitations

- Melody is approximated as the highest note at each onset; inner voices are only in the pitch-class histogram.
- Form windows are equal in time, not phrase-aware. Repeats that start off a window boundary look weaker than they are.
- Scores are not “quality” ratings. A high form score means “through-composed,” not “badly written.”
- Only MIDI is supported (no audio).
