"""Pitch symmetry-breaking.

Two complementary views, then the minimum sequential residual is blended
with the distributional residual:

1. **Pitch-class inversion.** Duration-and-velocity-weighted 12-bin
   pitch-class histogram vs. the best circular reflection (see
   ``circular_reflection_break``). A diatonic collection is nearly 0;
   a lopsided chromatic cluster is high.

2. **Melodic palindrome / retrograde-inversion.** The highest-note
   contour compared with its reverse, and with the best retrograde
   inversion (constant ``p[i] + p[n-1-i]``). Scale is one octave of
   mean absolute error.

``pitch_score = 0.5 * pc_break + 0.5 * min(retrograde, RI)``.
"""

from __future__ import annotations

from midi_symmetry.mathutil import circular_reflection_break, clamp01, sequence_l1_break
from midi_symmetry.notes import Note, melody_contour

PITCH_SCALE_SEMITONES = 12.0


def pitch_class_histogram(notes: list[Note] | tuple[Note, ...]) -> list[float]:
    hist = [0.0] * 12
    for note in notes:
        if note.is_drum:
            continue
        hist[note.pitch_class] += note.weight if note.weight > 0 else 1.0
    return hist


def pitch_class_break(notes: list[Note] | tuple[Note, ...]) -> tuple[float, int]:
    return circular_reflection_break(pitch_class_histogram(notes))


def retrograde_break(pitches: list[int]) -> float:
    if len(pitches) <= 1:
        return 0.0
    reversed_p = list(reversed(pitches))
    return sequence_l1_break(
        [float(x) for x in pitches],
        [float(x) for x in reversed_p],
        PITCH_SCALE_SEMITONES,
    )


def retrograde_inversion_break(pitches: list[int]) -> float:
    """Mean |p[i] + p[n-1-i] - axis| / 12 using the mean pairwise sum as axis."""
    n = len(pitches)
    if n <= 1:
        return 0.0
    pair_sums = [pitches[i] + pitches[n - 1 - i] for i in range(n)]
    axis = sum(pair_sums) / n
    mean_abs = sum(abs(s - axis) for s in pair_sums) / n
    return clamp01(mean_abs / PITCH_SCALE_SEMITONES)


def sequential_pitch_break(notes: list[Note] | tuple[Note, ...]) -> dict[str, float]:
    contour = melody_contour(notes)
    retro = retrograde_break(contour)
    ri = retrograde_inversion_break(contour)
    return {
        "melodic_retrograde": retro,
        "melodic_retrograde_inversion": ri,
        "melodic_best": min(retro, ri),
        "contour_length": float(len(contour)),
    }


def pitch_score(notes: list[Note] | tuple[Note, ...]) -> dict[str, float | int]:
    pitched = [n for n in notes if not n.is_drum]
    if not pitched:
        return {
            "score": 0.0,
            "pitch_class_inversion": 0.0,
            "best_inversion_axis": 0,
            "melodic_retrograde": 0.0,
            "melodic_retrograde_inversion": 0.0,
            "melodic_best": 0.0,
            "contour_length": 0,
        }
    pc_break, axis = pitch_class_break(pitched)
    sequential = sequential_pitch_break(pitched)
    score = 0.5 * pc_break + 0.5 * sequential["melodic_best"]
    return {
        "score": score,
        "pitch_class_inversion": pc_break,
        "best_inversion_axis": axis,
        "melodic_retrograde": sequential["melodic_retrograde"],
        "melodic_retrograde_inversion": sequential["melodic_retrograde_inversion"],
        "melodic_best": sequential["melodic_best"],
        "contour_length": int(sequential["contour_length"]),
    }
