"""Rhythm symmetry and symmetry-breaking.

Onsets are folded into a 16-bin beat-class histogram (MIDI time
signature, default 4/4):

* **Rotation** — best non-zero circular shift of the necklace
  (half-bar repetition, ostinato inside the bar).
* **Reflection** — best circular reflection of the same necklace
  (rhythmic palindrome / Toussaint-style timeline symmetry).

A third, whole-span view is the inter-onset palindrome: IOIs versus
their reverse. The legacy ``rhythm_score()['score']`` is still
``0.5 * ioi_break + 0.5 * reflection_break``. Overall rhythmic
symmetry for the 15-metric set averages rotation, reflection, and
the IOI palindrome.
"""

from __future__ import annotations

from midi_symmetry.mathutil import (
    circular_reflection_break,
    circular_rotation_break,
    sequence_l1_break,
)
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


def beat_class_rotation_break(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
) -> tuple[float, int]:
    return circular_rotation_break(beat_class_histogram(notes, beats_per_bar=beats_per_bar))


def rhythm_score(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
) -> dict[str, float | int]:
    empty = {
        "score": 0.0,
        "ioi_palindrome": 0.0,
        "beat_class_reflection": 0.0,
        "best_beat_axis": 0,
        "beat_class_rotation": 0.0,
        "best_rotation_shift": 0,
        "rotational_symmetry": 1.0,
        "reflection_symmetry": 1.0,
        "ioi_palindrome_symmetry": 1.0,
        "overall_symmetry": 1.0,
        "overall_breaking": 0.0,
    }
    if not notes:
        return empty
    ioi = ioi_palindrome_break(notes)
    beat, axis = beat_class_break(notes, beats_per_bar=beats_per_bar)
    rot, shift = beat_class_rotation_break(notes, beats_per_bar=beats_per_bar)
    rotational_symmetry = 1.0 - rot
    reflection_symmetry = 1.0 - beat
    ioi_symmetry = 1.0 - ioi
    overall_symmetry = (rotational_symmetry + reflection_symmetry + ioi_symmetry) / 3.0
    return {
        "score": 0.5 * ioi + 0.5 * beat,
        "ioi_palindrome": ioi,
        "beat_class_reflection": beat,
        "best_beat_axis": axis,
        "beat_class_rotation": rot,
        "best_rotation_shift": shift,
        "rotational_symmetry": rotational_symmetry,
        "reflection_symmetry": reflection_symmetry,
        "ioi_palindrome_symmetry": ioi_symmetry,
        "overall_symmetry": overall_symmetry,
        "overall_breaking": 1.0 - overall_symmetry,
    }
