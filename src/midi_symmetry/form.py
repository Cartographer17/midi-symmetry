"""Form (large-scale structure).

The piece is sliced into K equal-time windows. Each window is a
duration-weighted pitch-class vector (chroma). Similarities:

* **Repetition (AA):** first half vs. second half, plus best positive lag.
* **Palindrome / arch (ABCBA):** mean cosine of ``F[i]`` vs ``F[K-1-i]``.
* **Ternary return (ABA):** mean of the first third vs. last third.

These feed metrics 5–6 of the 15-score surface. The legacy
``form_score()['score']`` is still ``1 - max(AA, arch, ABA)``.
"""

from __future__ import annotations

from typing import Any

from midi_symmetry.mathutil import cosine_similarity, safe_mean
from midi_symmetry.notes import Note

K_CANDIDATES = (4, 6, 8, 9, 12)


def choose_window_count(duration_beats: float, beats_per_bar: float, n_notes: int) -> int:
    if n_notes < 2 or duration_beats <= 0:
        return 2
    n_bars = duration_beats / beats_per_bar if beats_per_bar > 0 else duration_beats / 4.0
    target = max(n_bars, 4.0)
    return min(K_CANDIDATES, key=lambda k: abs(k - target))


def mean_vector(vectors: list[list[float]]) -> list[float]:
    if not vectors:
        return []
    dim = len(vectors[0])
    out = [0.0] * dim
    for vec in vectors:
        for i, value in enumerate(vec):
            out[i] += value
    n = len(vectors)
    return [x / n for x in out]


def chroma_windows(
    notes: list[Note] | tuple[Note, ...],
    start: float,
    end: float,
    k: int,
) -> list[list[float]]:
    width = (end - start) / k
    windows = [[0.0] * 12 for _ in range(k)]
    onset_energy = [0.0] * k
    for note in notes:
        if note.is_drum:
            t = note.onset
            if start <= t < end or (t == end and t == start):
                idx = min(k - 1, max(0, int((t - start) / width))) if width > 0 else 0
                onset_energy[idx] += note.velocity / 127.0
            continue
        n0, n1 = note.onset, note.offset
        for i in range(k):
            w0 = start + i * width
            w1 = w0 + width
            overlap = min(n1, w1) - max(n0, w0)
            if overlap > 0:
                windows[i][note.pitch_class] += overlap * (note.velocity / 127.0)

    if any(sum(w) > 0 for w in windows):
        return windows
    return [[energy] for energy in onset_energy]


def _span(notes: list[Note] | tuple[Note, ...]) -> tuple[float, float]:
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    if end <= start:
        end = start + 1.0
    return start, end


def repetition_similarity(features: list[list[float]]) -> float:
    k = len(features)
    half = k // 2
    if half == 0:
        return 1.0
    mean_sim = cosine_similarity(mean_vector(features[:half]), mean_vector(features[-half:]))
    if k % 2 == 0:
        pair = safe_mean(
            [cosine_similarity(features[i], features[i + half]) for i in range(half)]
        )
        return max(mean_sim, pair)
    return mean_sim


def palindrome_similarity(features: list[list[float]]) -> float:
    k = len(features)
    if k <= 1:
        return 1.0
    pairs = [cosine_similarity(features[i], features[k - 1 - i]) for i in range((k + 1) // 2)]
    return safe_mean(pairs)


def ternary_similarity(features: list[list[float]]) -> float:
    k = len(features)
    third = max(1, k // 3)
    first = mean_vector(features[:third])
    last = mean_vector(features[-third:])
    return cosine_similarity(first, last)


def best_lag_similarity(features: list[list[float]]) -> tuple[float, int]:
    """Best positive-lag mean cosine (ostinato / sequence repetition)."""
    k = len(features)
    if k <= 1:
        return 1.0, 0
    best = 0.0
    best_lag = 1
    for lag in range(1, k):
        sims = [cosine_similarity(features[i], features[i + lag]) for i in range(k - lag)]
        if not sims:
            continue
        mean_sim = safe_mean(sims)
        if mean_sim > best:
            best = mean_sim
            best_lag = lag
    return best, best_lag


def notes_by_onset_window(
    notes: list[Note] | tuple[Note, ...],
    start: float,
    end: float,
    k: int,
) -> list[list[Note]]:
    """Bucket notes by onset into ``k`` equal-time windows on ``[start, end)``."""
    buckets: list[list[Note]] = [[] for _ in range(k)]
    if k <= 0 or end <= start:
        return buckets
    width = (end - start) / k
    for note in notes:
        t = note.onset
        if t < start:
            continue
        if t >= end:
            if t == end:
                buckets[-1].append(note)
            continue
        idx = min(k - 1, int((t - start) / width))
        buckets[idx].append(note)
    return buckets


def form_score(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
) -> dict[str, Any]:
    if len(notes) < 2:
        return {
            "score": 0.0,
            "repetition_similarity": 1.0,
            "palindrome_similarity": 1.0,
            "ternary_similarity": 1.0,
            "lag_similarity": 1.0,
            "best_lag": 0,
            "repetition_self_similarity": 1.0,
            "windows": 0,
            "start": 0.0,
            "end": 0.0,
            "features": [],
        }
    start, end = _span(notes)
    k = choose_window_count(end - start, beats_per_bar, len(notes))
    features = chroma_windows(notes, start, end, k)
    rep = repetition_similarity(features)
    pal = palindrome_similarity(features)
    aba = ternary_similarity(features)
    best = max(rep, pal, aba)
    lag_sim, lag = best_lag_similarity(features)
    repetition = max(rep, aba, lag_sim)
    return {
        "score": 1.0 - max(0.0, min(1.0, best)),
        "repetition_similarity": rep,
        "palindrome_similarity": pal,
        "ternary_similarity": aba,
        "lag_similarity": lag_sim,
        "best_lag": lag,
        "repetition_self_similarity": repetition,
        "windows": k,
        "start": start,
        "end": end,
        "features": features,
    }
