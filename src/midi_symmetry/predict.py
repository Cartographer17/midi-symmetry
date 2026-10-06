"""Shared exploratory prediction helpers used by state analysis."""

from __future__ import annotations

from typing import Sequence

from midi_symmetry.contextual import predicted_distance
from midi_symmetry.mathutil import clamp01, cosine_similarity, l1_normalize, safe_mean


def _energy(vector: Sequence[float]) -> float:
    return sum(abs(float(x)) for x in vector)


def _ready(vector: Sequence[float]) -> list[float]:
    return l1_normalize([max(0.0, float(x)) for x in vector])


def predict_periodicity_lag(priors: list[list[float]]) -> list[float] | None:
    """Use the lag among priors that maximized mean cosine; predict W_{t-lag}."""
    live = [_ready(v) for v in priors if _energy(v) > 0]
    if not live:
        return None
    if len(live) < 3:
        return live[-1]
    best_lag = 1
    best = -1.0
    k = len(live)
    for lag in range(1, k):
        sims = [cosine_similarity(live[i], live[i + lag]) for i in range(k - lag)]
        mean_sim = safe_mean(sims) if sims else -1.0
        if mean_sim > best:
            best = mean_sim
            best_lag = lag
    return live[-best_lag] if best_lag <= len(live) else live[-1]


def periodicity_lag_detail(priors: list[list[float]], current: list[float] | None = None) -> dict:
    """Selected lag among priors, with confidence, error, and lag==1 flag.

    Lag is chosen by mean pairwise cosine among *priors only* (same rule as
    ``predict_periodicity_lag``). If ``current`` is given, error is D(current,
    W_{t-lag}); otherwise error is None.
    """
    live = [_ready(v) for v in priors if _energy(v) > 0]
    empty = {
        "lag": 0,
        "lag_confidence": 0.0,
        "lag_is_one": False,
        "n_priors": len(live),
        "prediction_error": None,
        "previous_window_error": None,
        "beats_previous_window": None,
        "second_best_lag": 0,
        "second_best_confidence": 0.0,
        "lag_margin": 0.0,
    }
    if not live:
        return empty
    if len(live) < 3:
        lag = 1
        conf = 1.0 if len(live) == 1 else clamp01(max(0.0, cosine_similarity(live[-1], live[0] if len(live) > 1 else live[-1])))
        predicted = live[-1]
        prev_err = predicted_distance(current, live[-1]) if current is not None else None
        lag_err = prev_err
        return {
            **empty,
            "lag": lag,
            "lag_confidence": float(conf),
            "lag_is_one": True,
            "prediction_error": lag_err,
            "previous_window_error": prev_err,
            "beats_previous_window": None if prev_err is None or lag_err is None else float(prev_err - lag_err),
        }
    scored = []
    k = len(live)
    for lag in range(1, k):
        sims = [cosine_similarity(live[i], live[i + lag]) for i in range(k - lag)]
        scored.append((lag, safe_mean(sims) if sims else -1.0))
    scored.sort(key=lambda kv: (-kv[1], kv[0]))
    best_lag, best = scored[0]
    second_lag, second = scored[1] if len(scored) > 1 else (0, -1.0)
    predicted = live[-best_lag] if best_lag <= len(live) else live[-1]
    prev_pred = live[-1]
    lag_err = predicted_distance(current, predicted) if current is not None else None
    prev_err = predicted_distance(current, prev_pred) if current is not None else None
    extra = None
    if lag_err is not None and prev_err is not None:
        extra = float(prev_err - lag_err)
    return {
        "lag": int(best_lag),
        "lag_confidence": float(clamp01(max(0.0, best))),
        "lag_is_one": best_lag == 1,
        "n_priors": len(live),
        "prediction_error": lag_err,
        "previous_window_error": prev_err,
        "beats_previous_window": extra,
        "second_best_lag": int(second_lag),
        "second_best_confidence": float(clamp01(max(0.0, second))),
        "lag_margin": float(best - second) if second >= 0 else float(best),
    }
