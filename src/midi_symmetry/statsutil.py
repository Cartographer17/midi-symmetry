"""Correlation and multiple-testing helpers (stdlib only)."""

from __future__ import annotations

import math
import statistics
from typing import Sequence


def _finite_pairs(x: Sequence[float], y: Sequence[float]) -> tuple[list[float], list[float]]:
    xs: list[float] = []
    ys: list[float] = []
    for a, b in zip(x, y):
        if a is None or b is None:
            continue
        if isinstance(a, float) and math.isnan(a):
            continue
        if isinstance(b, float) and math.isnan(b):
            continue
        xs.append(float(a))
        ys.append(float(b))
    return xs, ys


def _ranks(values: Sequence[float]) -> list[float]:
    order = sorted(range(len(values)), key=lambda i: values[i])
    ranks = [0.0] * len(values)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and values[order[j + 1]] == values[order[i]]:
            j += 1
        avg = (i + j) / 2.0 + 1.0
        for k in range(i, j + 1):
            ranks[order[k]] = avg
        i = j + 1
    return ranks


def pearson_r(x: Sequence[float], y: Sequence[float]) -> float | None:
    xs, ys = _finite_pairs(x, y)
    if len(xs) < 3 or len(set(xs)) < 2 or len(set(ys)) < 2:
        return None
    try:
        return float(statistics.correlation(xs, ys))
    except statistics.StatisticsError:
        return None


def spearman_rho(x: Sequence[float], y: Sequence[float]) -> float | None:
    xs, ys = _finite_pairs(x, y)
    if len(xs) < 3:
        return None
    return pearson_r(_ranks(xs), _ranks(ys))


def fisher_z_pvalue(r: float | None, n: int) -> float | None:
    """Two-sided p-value for a correlation via Fisher z (needs n >= 4)."""
    if r is None or n < 4:
        return None
    r_clip = min(0.999999, max(-0.999999, float(r)))
    z = 0.5 * math.log((1.0 + r_clip) / (1.0 - r_clip)) * math.sqrt(n - 3)
    p = 2.0 * _norm_sf(abs(z))
    return min(1.0, max(0.0, p))


def _norm_sf(z: float) -> float:
    return 0.5 * math.erfc(z / math.sqrt(2.0))


def ols_slope(x: Sequence[float], y: Sequence[float]) -> dict[str, float | None]:
    xs, ys = _finite_pairs(x, y)
    n = len(xs)
    if n < 3 or len(set(xs)) < 2 or len(set(ys)) < 2:
        return {"n": float(n), "intercept": None, "slope": None, "r2": None}
    r = pearson_r(xs, ys)
    if r is None:
        return {"n": float(n), "intercept": None, "slope": None, "r2": None}
    sx = statistics.stdev(xs)
    sy = statistics.stdev(ys)
    slope = r * sy / sx if sx else None
    intercept = statistics.mean(ys) - slope * statistics.mean(xs) if slope is not None else None
    return {
        "n": float(n),
        "intercept": intercept,
        "slope": slope,
        "r2": r * r,
    }


def partial_correlation(
    x: Sequence[float],
    y: Sequence[float],
    z: Sequence[float],
) -> float | None:
    """Pearson partial correlation r(x,y|z)."""
    xs, ys = _finite_pairs(x, y)
    zs = []
    xs2, ys2, zs2 = [], [], []
    for a, b, c in zip(x, y, z):
        if any(v is None for v in (a, b, c)):
            continue
        if any(isinstance(v, float) and math.isnan(v) for v in (a, b, c)):
            continue
        xs2.append(float(a))
        ys2.append(float(b))
        zs2.append(float(c))
    if len(xs2) < 5 or len(set(zs2)) < 2:
        return None
    rxy = pearson_r(xs2, ys2)
    rxz = pearson_r(xs2, zs2)
    ryz = pearson_r(ys2, zs2)
    if rxy is None or rxz is None or ryz is None:
        return None
    denom = math.sqrt((1.0 - rxz * rxz) * (1.0 - ryz * ryz))
    if denom <= 1e-12:
        return None
    return (rxy - rxz * ryz) / denom


def bonferroni(pvalues: Sequence[float | None]) -> list[float | None]:
    m = sum(1 for p in pvalues if p is not None)
    if m == 0:
        return list(pvalues)
    return [None if p is None else min(1.0, p * m) for p in pvalues]


def benjamini_hochberg(pvalues: Sequence[float | None]) -> list[float | None]:
    indexed = [(i, p) for i, p in enumerate(pvalues) if p is not None]
    m = len(indexed)
    out: list[float | None] = [None] * len(pvalues)
    if m == 0:
        return out
    indexed.sort(key=lambda item: item[1])
    q_sorted = [0.0] * m
    prev = 1.0
    for rank in range(m, 0, -1):
        idx_in_sorted = rank - 1
        p = indexed[idx_in_sorted][1]
        val = min(prev, p * m / rank)
        q_sorted[idx_in_sorted] = min(1.0, val)
        prev = q_sorted[idx_in_sorted]
    for (i, _p), q in zip(indexed, q_sorted):
        out[i] = q
    return out
