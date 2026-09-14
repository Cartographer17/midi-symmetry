"""Pitch symmetry and symmetry-breaking.

Distributional scores use a duration-and-velocity-weighted 12-bin
pitch-class histogram ``h``:

* **Transposition** — best non-zero rotation of ``h`` on Z_12
  (``circular_rotation_break``). Whole-tone and chromatic aggregates
  score high; a single pitch class scores 0.
* **Inversion** — best circular reflection of ``h``. The diatonic
  collection is inversion-symmetric; a {0,1,4} cluster is not.

Sequential scores use the highest-note contour: retrograde palindrome
and retrograde inversion (constant ``p[i] + p[n-1-i]``).

The legacy ``pitch_score()['score']`` value is still a breaking residual
(``0.5 * inversion_break + 0.5 * min(retrograde, RI)``). Overall pitch
symmetry for the 15-metric set also folds in transposition.
"""

from __future__ import annotations

from midi_symmetry.mathutil import (
    circular_reflection_break,
    circular_rotation_break,
    clamp01,
    sequence_l1_break,
)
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


def pitch_transposition_break(notes: list[Note] | tuple[Note, ...]) -> tuple[float, int]:
    return circular_rotation_break(pitch_class_histogram(notes))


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
    empty = {
        "score": 0.0,
        "pitch_class_inversion": 0.0,
        "best_inversion_axis": 0,
        "transpositional_break": 0.0,
        "best_transposition": 0,
        "melodic_retrograde": 0.0,
        "melodic_retrograde_inversion": 0.0,
        "melodic_best": 0.0,
        "contour_length": 0,
        "inversion_symmetry": 1.0,
        "transpositional_symmetry": 1.0,
        "sequential_symmetry": 1.0,
        "overall_symmetry": 1.0,
        "overall_breaking": 0.0,
    }
    if not pitched:
        return empty
    pc_break, axis = pitch_class_break(pitched)
    t_break, t_shift = pitch_transposition_break(pitched)
    sequential = sequential_pitch_break(pitched)
    score = 0.5 * pc_break + 0.5 * sequential["melodic_best"]
    inversion_symmetry = 1.0 - pc_break
    transpositional_symmetry = 1.0 - t_break
    sequential_symmetry = 1.0 - sequential["melodic_best"]
    overall_symmetry = (
        inversion_symmetry + transpositional_symmetry + sequential_symmetry
    ) / 3.0
    return {
        "score": score,
        "pitch_class_inversion": pc_break,
        "best_inversion_axis": axis,
        "transpositional_break": t_break,
        "best_transposition": t_shift,
        "melodic_retrograde": sequential["melodic_retrograde"],
        "melodic_retrograde_inversion": sequential["melodic_retrograde_inversion"],
        "melodic_best": sequential["melodic_best"],
        "contour_length": int(sequential["contour_length"]),
        "inversion_symmetry": inversion_symmetry,
        "transpositional_symmetry": transpositional_symmetry,
        "sequential_symmetry": sequential_symmetry,
        "overall_symmetry": overall_symmetry,
        "overall_breaking": 1.0 - overall_symmetry,
    }
