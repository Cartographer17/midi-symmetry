"""Transformation-specific breaking: a vector, not one scalar.

For each group g ∈ {rotation, reflection, repetition, transposition, inversion}:

    C_g,t  — confidence that g was established in the priors
    D_g,t  — deviation of W_t from g's prediction
    B_g,t  = C_g,t · D_g,t

Confidence and magnitude stay separate. Nothing here is averaged into
the production mean-of-priors B_t.
"""

from __future__ import annotations

from typing import Any, Sequence

from midi_symmetry.contextual import pattern_confidence, predicted_distance
from midi_symmetry.form import chroma_windows, notes_by_onset_window
from midi_symmetry.mathutil import circular_reflection_break, circular_rotation_break, clamp01, cosine_similarity, l1_normalize
from midi_symmetry.notes import Note
from midi_symmetry.rhythm import beat_class_histogram
from midi_symmetry.schema import TRANSFORM_GROUPS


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


def _group_step(prev: list[float] | None, last: list[float] | None, current: list[float], group: str) -> dict[str, Any]:
    """One window, one group: predict from the last established step."""
    if last is None or _energy(last) <= 0:
        return {
            "group": group,
            "confidence": 0.0,
            "deviation": 0.0,
            "breaking": 0.0,
            "parameter": None,
            "predicted": False,
        }
    last_r, cur = _ready(last), _ready(current)
    if group == "repetition":
        param = 0
        predicted = last_r
        confidence = 1.0
        if prev is not None and _energy(prev) > 0:
            confidence = clamp01(max(0.0, cosine_similarity(_ready(prev), last_r)))
    elif group == "rotation":
        if prev is not None and _energy(prev) > 0:
            param, fit = _best_rotation(_ready(prev), last_r)
            confidence = clamp01(max(0.0, fit))
        else:
            # Fall back to necklace self-rotation of the last window.
            residual, param = circular_rotation_break(last)
            confidence = clamp01(1.0 - residual)
        predicted = _rotate(last_r, int(param))
    elif group == "reflection":
        if prev is not None and _energy(prev) > 0:
            param, fit = _best_reflection(_ready(prev), last_r)
            confidence = clamp01(max(0.0, fit))
        else:
            residual, param = circular_reflection_break(last)
            confidence = clamp01(1.0 - residual)
        predicted = _reflect(last_r, int(param))
    elif group == "transposition":
        # Chroma necklace rotation (distributional) as the g-prediction.
        if prev is not None and _energy(prev) > 0:
            param, fit = _best_rotation(_ready(prev), last_r)
            confidence = clamp01(max(0.0, fit))
        else:
            residual, param = circular_rotation_break(last)
            confidence = clamp01(1.0 - residual)
        predicted = _rotate(last_r, int(param))
    elif group == "inversion":
        if prev is not None and _energy(prev) > 0:
            param, fit = _best_reflection(_ready(prev), last_r)
            confidence = clamp01(max(0.0, fit))
        else:
            residual, param = circular_reflection_break(last)
            confidence = clamp01(1.0 - residual)
        predicted = _reflect(last_r, int(param))
    else:
        raise KeyError(group)
    deviation = predicted_distance(cur, predicted)
    return {
        "group": group,
        "confidence": float(confidence),
        "deviation": float(deviation),
        "breaking": float(clamp01(confidence * deviation)),
        "parameter": int(param) if param is not None else None,
        "predicted": True,
    }


def transform_breaking_series(
    vectors: list[list[float]],
    *,
    axis: str,
) -> list[dict[str, Any]]:
    """Walk windows. Rhythm vectors feed rotation/reflection; pitch feeds the rest."""
    groups = ("rotation", "reflection") if axis == "rhythm" else ("repetition", "transposition", "inversion")
    rows: list[dict[str, Any]] = []
    for t, current in enumerate(vectors):
        last = vectors[t - 1] if t else None
        prev = vectors[t - 2] if t >= 2 else None
        for group in groups:
            step = _group_step(prev, last, current, group)
            step.update({"window_index": t, "axis": axis})
            rows.append(step)
    return rows


def series_pair(
    notes: Sequence[Note],
    *,
    beats_per_bar: float = 4.0,
    n_windows: int = 8,
) -> tuple[list[list[float]], list[list[float]]]:
    if len(notes) < 2:
        return [], []
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    if end <= start:
        end = start + 1.0
    chroma = chroma_windows(list(notes), start, end, n_windows)
    buckets = notes_by_onset_window(list(notes), start, end, n_windows)
    rhythm = [beat_class_histogram(bucket, beats_per_bar=beats_per_bar) for bucket in buckets]
    return chroma, rhythm


def evaluate_transform_breaking(
    notes: Sequence[Note],
    *,
    beats_per_bar: float = 4.0,
    n_windows: int = 8,
) -> list[dict[str, Any]]:
    chroma, rhythm = series_pair(notes, beats_per_bar=beats_per_bar, n_windows=n_windows)
    rows = transform_breaking_series(rhythm, axis="rhythm")
    rows.extend(transform_breaking_series(chroma, axis="pitch"))
    # Baseline mean-of-priors C_t, for comparison only.
    base_c = [pattern_confidence(chroma[:t]) for t in range(len(chroma))]
    for row in rows:
        row["baseline_mean_of_priors_C"] = base_c[row["window_index"]] if row["window_index"] < len(base_c) else 0.0
    return rows


def summarize_transform_breaking(rows: list[dict[str, Any]], source: str) -> list[dict[str, Any]]:
    out = []
    for group in TRANSFORM_GROUPS:
        items = [r for r in rows if r["group"] == group]
        if not items:
            continue
        out.append(
            {
                "source": source,
                "group": group,
                "n_windows": len(items),
                "mean_C": sum(r["confidence"] for r in items) / len(items),
                "mean_D": sum(r["deviation"] for r in items) / len(items),
                "mean_B": sum(r["breaking"] for r in items) / len(items),
                "max_B": max(r["breaking"] for r in items),
                "peak_window": max(items, key=lambda r: r["breaking"])["window_index"],
            }
        )
    return out
