"""Transparent weights for overall rhythm / pitch symmetry.

Song coordinates are ``z = (R_s, P_s, R_b, P_b)`` with
``R_b = 1 - R_s`` and ``P_b = 1 - P_s``.

Component scores are never discarded: overalls are documented
equal-weight means of the named parts. Schema 0.8 sequential
melody transposition/inversion scores are **not** in these means.
"""

from __future__ import annotations

from typing import Mapping

# Equal weights, written as fractions so the recipe is inspectable.
RHYTHM_SYMMETRY_WEIGHTS: dict[str, float] = {
    "rhythmic_rotational_symmetry": 1.0 / 3.0,
    "rhythmic_reflection_symmetry": 1.0 / 3.0,
    "ioi_palindrome_symmetry": 1.0 / 3.0,
}

PITCH_SYMMETRY_WEIGHTS: dict[str, float] = {
    "pitch_transpositional_symmetry": 1.0 / 3.0,
    "pitch_inversion_symmetry": 1.0 / 3.0,
    "sequential_contour_symmetry": 1.0 / 3.0,
}


def weighted_mean(components: Mapping[str, float], weights: Mapping[str, float]) -> float:
    total_w = 0.0
    acc = 0.0
    for key, weight in weights.items():
        if key not in components:
            raise KeyError(f"missing component {key!r} for weighted mean")
        acc += float(components[key]) * float(weight)
        total_w += float(weight)
    if total_w <= 0:
        raise ValueError("weights must sum to a positive number")
    return acc / total_w


def song_coords(
    rhythm_symmetry: float,
    pitch_symmetry: float,
) -> dict[str, float]:
    """Four-vector z = (R_s, P_s, R_b, P_b) plus named aliases."""
    r_s = float(rhythm_symmetry)
    p_s = float(pitch_symmetry)
    r_b = 1.0 - r_s
    p_b = 1.0 - p_s
    return {
        "R_s": r_s,
        "P_s": p_s,
        "R_b": r_b,
        "P_b": p_b,
        "z_rhythm_symmetry": r_s,
        "z_pitch_symmetry": p_s,
        "z_rhythm_breaking": r_b,
        "z_pitch_breaking": p_b,
    }
