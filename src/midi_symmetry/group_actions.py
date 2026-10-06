"""Shared vector actions used by symmetry-state and breaking analyses."""

from __future__ import annotations

from typing import Sequence

from midi_symmetry.mathutil import cosine_similarity, l1_normalize


def _energy(vector: Sequence[float]) -> float:
    return sum(abs(float(x)) for x in vector)


def _ready(vector: Sequence[float]) -> list[float]:
    return l1_normalize([max(0.0, float(x)) for x in vector])


def _rotate(vector: Sequence[float], shift: int) -> list[float]:
    n = len(vector)
    if n == 0:
        return []
    s = shift % n
    return [vector[(i - s) % n] for i in range(n)]


def _reflect(vector: Sequence[float], axis: int) -> list[float]:
    n = len(vector)
    return [vector[(axis - i) % n] for i in range(n)]


def _best_rotation(src: list[float], dst: list[float]) -> tuple[int, float]:
    n = len(src)
    best_s, best = 1, -1.0
    for s in range(1, max(n, 2)):
        sim = cosine_similarity(_rotate(src, s), dst)
        if sim > best:
            best, best_s = sim, s
    return best_s, best


def _best_reflection(src: list[float], dst: list[float]) -> tuple[int, float]:
    n = len(src)
    best_a, best = 0, -1.0
    for a in range(max(n, 1)):
        sim = cosine_similarity(_reflect(src, a), dst)
        if sim > best:
            best, best_a = sim, a
    return best_a, best
