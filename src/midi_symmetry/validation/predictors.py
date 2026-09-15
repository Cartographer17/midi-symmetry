"""Contextual breaking v2 predictors and surprise scores (experimental).

Production baseline remains ``mean_of_priors`` from
``midi_symmetry.contextual``. These predictors are compared separately
and are never auto-combined into the production ``B_t``.

Breaking magnitude vs surprise are kept as two columns.
"""

from __future__ import annotations

import math
from typing import Sequence

from midi_symmetry.contextual import (
    pattern_confidence,
    predicted_distance,
    predicted_window,
)
from midi_symmetry.form import chroma_windows, mean_vector
from midi_symmetry.mathutil import clamp01, cosine_similarity, l1_normalize, safe_mean
from midi_symmetry.notes import Note
from midi_symmetry.rhythm import beat_class_histogram
from midi_symmetry.validation.constants import PREDICTOR_NAMES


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


def predict_previous(priors: list[list[float]]) -> list[float] | None:
    live = [_ready(v) for v in priors if _energy(v) > 0]
    return live[-1] if live else None


def predict_repeating_pattern(priors: list[list[float]], period: int = 2) -> list[float] | None:
    """ABAB-style: W_t ≈ W_{t-period}."""
    live = list(priors)
    if len(live) < period:
        return predict_previous(priors)
    candidate = live[-period]
    return _ready(candidate) if _energy(candidate) > 0 else predict_previous(priors)


def predict_nearest_motif(priors: list[list[float]]) -> list[float] | None:
    """Successor of the prior nearest to the last window."""
    live = [_ready(v) for v in priors if _energy(v) > 0]
    if not live:
        return None
    if len(live) == 1:
        return live[0]
    last = live[-1]
    best_i = 0
    best_sim = -1.0
    for i, vec in enumerate(live[:-1]):
        sim = cosine_similarity(vec, last)
        if sim > best_sim:
            best_sim = sim
            best_i = i
    # The motif's successor, if it exists; else the motif itself.
    succ_i = best_i + 1
    if succ_i < len(live):
        return live[succ_i]
    return live[best_i]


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


def predict_transformation(priors: list[list[float]]) -> list[float] | None:
    """If W_{t-1} ≈ T(W_{t-2}) for a necklace transform T, predict T(W_{t-1})."""
    live = [_ready(v) for v in priors if _energy(v) > 0]
    if not live:
        return None
    if len(live) < 2:
        return live[-1]
    prev, last = live[-2], live[-1]
    n = len(last)
    best_vec = last
    best_sim = cosine_similarity(last, prev)
    # Identity already considered; try rotations and reflections of prev vs last
    # to infer T, then apply T to last.
    for shift in range(n):
        rotated = _rotate(prev, shift)
        sim = cosine_similarity(rotated, last)
        if sim > best_sim:
            best_sim = sim
            best_vec = _rotate(last, shift)
    for axis in range(n):
        reflected = _reflect(prev, axis)
        sim = cosine_similarity(reflected, last)
        if sim > best_sim:
            best_sim = sim
            best_vec = _reflect(last, axis)
    return best_vec


PREDICTORS = {
    "mean_of_priors": predicted_window,
    "previous_window": predict_previous,
    "repeating_pattern": predict_repeating_pattern,
    "nearest_motif": predict_nearest_motif,
    "periodicity_lag": predict_periodicity_lag,
    "transformation_aware": predict_transformation,
}

PREDICTOR_PATTERN = {
    "mean_of_priors": "baseline_mean_texture",
    "previous_window": "immediate_repetition",
    "repeating_pattern": "ab_cycle_period2",
    "nearest_motif": "nearest_motif_continuation",
    "periodicity_lag": "lag_periodicity",
    "transformation_aware": "necklace_transform",
}


def predictor_own_confidence(name: str, priors: list[list[float]]) -> float:
    """Confidence that *this* predictor's pattern is established. Not mixed."""
    live = [_ready(v) for v in priors if _energy(v) > 0]
    if name == "mean_of_priors":
        return pattern_confidence(priors)
    if name == "previous_window":
        if len(live) < 2:
            return 0.0
        return clamp01(max(0.0, cosine_similarity(live[-2], live[-1])))
    if name == "repeating_pattern":
        if len(live) < 4:
            return 0.0
        sims = [cosine_similarity(live[i], live[i + 2]) for i in range(len(live) - 2)]
        return clamp01(safe_mean(sims))
    if name == "periodicity_lag":
        if len(live) < 3:
            return 0.0
        best = 0.0
        for lag in range(1, len(live)):
            sims = [cosine_similarity(live[i], live[i + lag]) for i in range(len(live) - lag)]
            best = max(best, safe_mean(sims) if sims else 0.0)
        return clamp01(best)
    if name == "nearest_motif":
        if len(live) < 2:
            return 0.0
        last = live[-1]
        sims = [cosine_similarity(v, last) for v in live[:-1]]
        return clamp01(max(sims) if sims else 0.0)
    if name == "transformation_aware":
        if len(live) < 2:
            return 0.0
        prev, last = live[-2], live[-1]
        best = cosine_similarity(prev, last)
        n = len(last)
        for shift in range(n):
            best = max(best, cosine_similarity(_rotate(prev, shift), last))
        for axis in range(n):
            best = max(best, cosine_similarity(_reflect(prev, axis), last))
        return clamp01(max(0.0, best))
    return 0.0


def _discrete_key(vector: Sequence[float], bins: int = 6) -> tuple[int, ...]:
    """Cheap histogram signature for empirical P(obs|context)."""
    ready = _ready(vector)
    if _energy(ready) <= 0:
        return (-1,)
    # Rank-bin each dimension after L1 normalize.
    return tuple(min(bins - 1, int(x * bins)) for x in ready)


def surprise_neglogp(current: Sequence[float], priors: list[list[float]], alpha: float = 1.0) -> float:
    """U_t ≈ -log P(obs|priors) with Laplace-smoothed empirical types."""
    key = _discrete_key(current)
    keys = [_discrete_key(v) for v in priors if _energy(v) > 0]
    vocab = set(keys) | {key}
    n = len(keys)
    k = len(vocab)
    count = sum(1 for item in keys if item == key)
    prob = (count + alpha) / (n + alpha * max(k, 1))
    return -math.log(max(prob, 1e-12))


def evaluate_predictors(vectors: list[list[float]]) -> list[dict]:
    """Walk a sequence; compare each predictor independently."""
    rows: list[dict] = []
    for t, current in enumerate(vectors):
        priors = vectors[:t]
        confidence = pattern_confidence(priors)
        u = surprise_neglogp(current, priors) if priors else 0.0
        for name in PREDICTOR_NAMES:
            predicted = PREDICTORS[name](priors)
            distance = predicted_distance(current, predicted)
            own_c = predictor_own_confidence(name, priors)
            magnitude = distance
            rows.append(
                {
                    "window_index": t,
                    "predictor": name,
                    "role": "baseline" if name == "mean_of_priors" else "experimental",
                    "pattern_type": PREDICTOR_PATTERN[name],
                    "established_pattern_confidence": confidence,
                    "predictor_confidence": own_c,
                    "prediction_error": distance,
                    "contextual_breaking": clamp01(confidence * distance),
                    "predictor_breaking": clamp01(own_c * distance),
                    "breaking_magnitude": magnitude,
                    "surprise": u,
                    "current_energy": _energy(current),
                    "has_prediction": predicted is not None,
                }
            )
    return rows


def predictor_summaries(rows: list[dict]) -> list[dict]:
    by_name: dict[str, list[dict]] = {}
    for row in rows:
        by_name.setdefault(row["predictor"], []).append(row)
    out = []
    for name, items in by_name.items():
        errors = [float(r["prediction_error"]) for r in items]
        breaks = [float(r["contextual_breaking"]) for r in items]
        own_breaks = [float(r.get("predictor_breaking") or 0.0) for r in items]
        confs = [float(r.get("predictor_confidence") or 0.0) for r in items]
        surprises = [float(r["surprise"]) for r in items]
        mags = [float(r["breaking_magnitude"]) for r in items]
        # Peak location (fraction of series).
        peak_i = max(range(len(items)), key=lambda i: items[i]["contextual_breaking"])
        sample = items[0]
        out.append(
            {
                "predictor": name,
                "role": sample.get("role"),
                "pattern_type": sample.get("pattern_type"),
                "n_windows": len(items),
                "mean_prediction_error": safe_mean(errors),
                "max_prediction_error": max(errors) if errors else 0.0,
                "mean_contextual_breaking": safe_mean(breaks),
                "max_contextual_breaking": max(breaks) if breaks else 0.0,
                "mean_predictor_confidence": safe_mean(confs),
                "mean_predictor_breaking": safe_mean(own_breaks),
                "mean_surprise": safe_mean(surprises),
                "max_surprise": max(surprises) if surprises else 0.0,
                "mean_breaking_magnitude": safe_mean(mags),
                "peak_window": items[peak_i]["window_index"],
                "peak_frac": items[peak_i]["window_index"] / max(len(items) - 1, 1),
            }
        )
    return out


def series_for_notes(
    notes: list[Note],
    *,
    beats_per_bar: float = 4.0,
    n_windows: int = 8,
    axis: str = "pitch",
) -> list[list[float]]:
    if len(notes) < 2:
        return []
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    if end <= start:
        end = start + 1.0
    if axis == "rhythm":
        width = (end - start) / n_windows
        from midi_symmetry.form import notes_by_onset_window

        buckets = notes_by_onset_window(notes, start, end, n_windows)
        return [beat_class_histogram(bucket, beats_per_bar=beats_per_bar) for bucket in buckets]
    return chroma_windows(notes, start, end, n_windows)
