"""Rhythm symmetry-breaking.

1. **Inter-onset palindrome.** The sequence of inter-onset intervals
   (IOIs) versus its reverse. Residual is mean absolute deviation
   divided by mean IOI (clipped to 1). Equal-note grids score 0.

2. **Beat-class reflection.** Onsets folded into 16 bins per bar
   (using the MIDI time signature, default 4/4) and scored with the
   same circular-reflection residual as pitch-class inversion. A
   one-sided syncopation scores high; a palindromic or grid-like bar
   profile scores low.

``rhythm_score = 0.5 * ioi_break + 0.5 * beat_class_break``.
"""

from __future__ import annotations

from midi_symmetry.mathutil import circular_reflection_break, sequence_l1_break
from midi_symmetry.notes import Note, unique_onsets

BEAT_CLASS_BINS = 16


def inter_onset_intervals(notes: list[Note] | tuple[Note, ...]) -> list[float]:
    onsets = unique_onsets(notes)
    if len(onsets) < 2:
        return []
    return [onsets[i + 1] - onsets[i] for i in range(len(onsets) - 1)]


def ioi_palindrome_break(notes: list[Note] | tuple[Note, ...]) -> float:
    iois = inter_onset_intervals(notes)
    if len(iois) < 2:
        return 0.0
    scale = sum(iois) / len(iois)
    return sequence_l1_break(iois, list(reversed(iois)), scale)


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


def beat_class_break(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
) -> tuple[float, int]:
    return circular_reflection_break(beat_class_histogram(notes, beats_per_bar=beats_per_bar))


def rhythm_score(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
) -> dict[str, float | int]:
    if not notes:
        return {
            "score": 0.0,
            "ioi_palindrome": 0.0,
            "beat_class_reflection": 0.0,
            "best_beat_axis": 0,
        }
    ioi = ioi_palindrome_break(notes)
    beat, axis = beat_class_break(notes, beats_per_bar=beats_per_bar)
    return {
        "score": 0.5 * ioi + 0.5 * beat,
        "ioi_palindrome": ioi,
        "beat_class_reflection": beat,
        "best_beat_axis": axis,
    }
