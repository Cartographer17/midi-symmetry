"""Contextual symmetry breaking: B_t = C_t * D(W_t, predicted_W_t).

A window is a *breaking event* only when prior material has already
established a pattern (high ``C_t``) and the current window violates
the prediction of that pattern (high ``D``). Music that is irregular
from the first window never builds confidence, so it does not look
like a sequence of strong breaking events.

Prediction (interpretable, no learned weights):
the predicted window is the **mean of all prior windows** — “the
established texture continues.”

Confidence ``C_t`` is the mean cosine of each prior window to that
same prior mean (how tightly the past clustered). ``C_t = 0`` until
at least two prior windows exist.

Distance ``D_t = 1 - cosine(W_t, predicted)`` on L1-normalized
non-negative histograms (chroma or beat-class). Cosine is clipped
to [0, 1].

``B_t = C_t * D_t`` is therefore in [0, 1].
"""

from __future__ import annotations

from midi_symmetry.form import mean_vector
from midi_symmetry.mathutil import clamp01, cosine_similarity, l1_normalize, safe_mean

MIN_PRIORS_FOR_CONFIDENCE = 2


def _energy(vector: list[float]) -> float:
    return sum(abs(x) for x in vector)


def _ready(vector: list[float]) -> list[float]:
    return l1_normalize([max(0.0, float(x)) for x in vector])


def pattern_confidence(priors: list[list[float]]) -> float:
    """How stably a pattern is established in ``priors``.

    Returns 0 until there are at least two prior windows. Empty /
    silent priors contribute nothing.
    """
    live = [_ready(v) for v in priors if _energy(v) > 0]
    if len(live) < MIN_PRIORS_FOR_CONFIDENCE:
        return 0.0
    mu = mean_vector(live)
    if _energy(mu) <= 0:
        return 0.0
    sims = [max(0.0, cosine_similarity(v, mu)) for v in live]
    return clamp01(safe_mean(sims))


def predicted_window(priors: list[list[float]]) -> list[float] | None:
    """Mean of prior live windows, or None if nothing was established."""
    live = [_ready(v) for v in priors if _energy(v) > 0]
    if not live:
        return None
    mu = mean_vector(live)
    return mu if _energy(mu) > 0 else None


def predicted_distance(current: list[float], predicted: list[float] | None) -> float:
    """D(W_t, predicted_W_t) in [0, 1].

    No predicted pattern → 0 (nothing to violate).
    Silent current after a live pattern → 1.
    """
    if predicted is None or _energy(predicted) <= 0:
        return 0.0
    if _energy(current) <= 0:
        return 1.0
    sim = max(0.0, cosine_similarity(_ready(current), _ready(predicted)))
    return clamp01(1.0 - sim)


def contextual_breaking(
    current: list[float],
    priors: list[list[float]],
) -> dict[str, float]:
    confidence = pattern_confidence(priors)
    predicted = predicted_window(priors)
    distance = predicted_distance(current, predicted)
    return {
        "established_pattern_confidence": confidence,
        "predicted_distance": distance,
        "contextual_breaking": clamp01(confidence * distance),
    }


def series_from_windows(vectors: list[list[float]]) -> list[dict[str, float]]:
    """Walk a sequence of window vectors, computing C_t, D_t, B_t."""
    out: list[dict[str, float]] = []
    for t, current in enumerate(vectors):
        out.append(contextual_breaking(current, vectors[:t]))
    return out
