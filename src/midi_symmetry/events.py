"""Local symmetry-breaking strength over time.

Hypothesis: a window is breaking symmetry when it is internally
asymmetric *and* fails to match a global partner (the palindrome
pair or a half-period repeat). Contiguous runs of windows at or
above ``MAJOR_EVENT_THRESHOLD`` count as major events.
"""

from __future__ import annotations

from midi_symmetry.form import notes_by_onset_window
from midi_symmetry.mathutil import (
    clamp01,
    cosine_similarity,
    count_threshold_runs,
    population_variance,
    safe_mean,
)
from midi_symmetry.notes import Note
from midi_symmetry.pitch import pitch_class_break
from midi_symmetry.rhythm import beat_class_break

MAJOR_EVENT_THRESHOLD = 0.5


def _internal_break(
    window_notes: list[Note],
    beats_per_bar: float,
) -> float:
    if not window_notes:
        return 0.0
    pitched = [n for n in window_notes if not n.is_drum]
    parts: list[float] = []
    if pitched:
        parts.append(pitch_class_break(pitched)[0])
    parts.append(beat_class_break(window_notes, beats_per_bar=beats_per_bar)[0])
    return safe_mean(parts)


def _partner_similarity(features: list[list[float]], index: int) -> float:
    k = len(features)
    if k <= 1:
        return 1.0
    pal = cosine_similarity(features[index], features[k - 1 - index])
    half = k // 2
    rep = cosine_similarity(features[index], features[(index + half) % k]) if half else 0.0
    return max(pal, rep)


def local_breaking_series(
    notes: list[Note] | tuple[Note, ...],
    features: list[list[float]],
    start: float,
    end: float,
    beats_per_bar: float,
) -> list[float]:
    k = len(features)
    if k == 0:
        return []
    buckets = notes_by_onset_window(notes, start, end, k)
    series: list[float] = []
    for i, window_notes in enumerate(buckets):
        internal = _internal_break(window_notes, beats_per_bar)
        unmatched = 1.0 - _partner_similarity(features, i)
        series.append(clamp01(0.5 * internal + 0.5 * unmatched))
    return series


def breaking_strength_stats(series: list[float]) -> dict[str, float | int | list[float]]:
    if not series:
        return {
            "average_breaking_strength": 0.0,
            "maximum_breaking_strength": 0.0,
            "variance_breaking_strength": 0.0,
            "n_major_breaking_events": 0,
            "threshold": MAJOR_EVENT_THRESHOLD,
            "series": [],
        }
    return {
        "average_breaking_strength": safe_mean(series),
        "maximum_breaking_strength": max(series),
        "variance_breaking_strength": population_variance(series),
        "n_major_breaking_events": count_threshold_runs(series, MAJOR_EVENT_THRESHOLD),
        "threshold": MAJOR_EVENT_THRESHOLD,
        "series": series,
    }
