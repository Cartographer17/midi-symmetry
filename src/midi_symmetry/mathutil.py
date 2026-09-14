"""Shared numeric helpers for symmetry residuals."""

from __future__ import annotations

import math


def clamp01(value: float) -> float:
    return 0.0 if value < 0.0 else 1.0 if value > 1.0 else value


def safe_mean(values: list[float]) -> float:
    if not values:
        return 0.0
    return sum(values) / len(values)


def l1_normalize(hist: list[float]) -> list[float]:
    total = sum(hist)
    if total <= 0.0:
        return [0.0] * len(hist)
    return [x / total for x in hist]


def cosine_similarity(a: list[float], b: list[float]) -> float:
    if len(a) != len(b):
        raise ValueError("cosine_similarity requires equal-length vectors")
    dot = sum(x * y for x, y in zip(a, b))
    na = math.sqrt(sum(x * x for x in a))
    nb = math.sqrt(sum(y * y for y in b))
    if na == 0.0 and nb == 0.0:
        return 1.0
    if na == 0.0 or nb == 0.0:
        return 0.0
    return max(-1.0, min(1.0, dot / (na * nb)))


def circular_reflection_break(hist: list[float]) -> tuple[float, int]:
    """Return (residual, best_axis) for circular reflection symmetry.

    For a non-negative histogram ``h`` of length ``n``, each axis ``a``
    defines the reflection ``I_a(p) = (a - p) mod n``. The residual is
    half the L1 distance between ``h`` and ``h ∘ I_a`` after L1
    normalization::

        r(a) = (1/2) * sum_p |h[p] - h[(a - p) mod n]|

    This is 0 when ``h`` is perfectly symmetric under some reflection
    and at most 1. The reported score is ``min_a r(a)``.
    """
    n = len(hist)
    if n == 0:
        return 0.0, 0
    h = l1_normalize(hist)
    if sum(h) == 0.0:
        return 0.0, 0
    best = 1.0
    best_axis = 0
    for axis in range(n):
        residual = 0.0
        for p in range(n):
            residual += abs(h[p] - h[(axis - p) % n])
        residual *= 0.5
        if residual < best:
            best = residual
            best_axis = axis
    return best, best_axis


def sequence_l1_break(left: list[float], right: list[float], scale: float) -> float:
    """Normalized mean absolute deviation, clipped to [0, 1]."""
    if not left or not right or len(left) != len(right):
        return 0.0
    if scale <= 0.0:
        return 0.0
    mean_abs = safe_mean([abs(a - b) for a, b in zip(left, right)])
    return clamp01(mean_abs / scale)
