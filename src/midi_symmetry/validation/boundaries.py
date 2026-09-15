"""Structural boundary validation on labeled synthetic forms.

If a clean public verse/chorus annotation is not linked, a small
hand-labeled synthetic set is enough. Peaks of contextual breaking
are compared to labeled section changes, with random / density
baselines.
"""

from __future__ import annotations

import random
from typing import Callable

from midi_symmetry.form import notes_by_onset_window
from midi_symmetry.notes import Note
from midi_symmetry.validation.constants import VALIDATION_SEED
from midi_symmetry.validation.notesutil import concat, grid, repeat_phrase
from midi_symmetry.validation.predictors import evaluate_predictors, series_for_notes
from midi_symmetry.validation.synthetic import (
    example_arch_form,
    example_exact_motif,
    example_irregular,
    example_regular_then_break,
    example_strong_aaab,
    example_verse_chorus,
)
from midi_symmetry.windows import build_windows


def _span(notes: list[Note]) -> tuple[float, float]:
    return min(n.onset for n in notes), max(n.offset for n in notes)


def _boundaries_from_phrases(phrases: list[list[Note]]) -> list[float]:
    """Onsets of phrase starts after the first (section changes)."""
    t = 0.0
    bounds = []
    for i, phrase in enumerate(phrases):
        if i > 0:
            bounds.append(t)
        if phrase:
            t += max(n.offset for n in phrase) - min(n.onset for n in phrase)
    return bounds


def verse_chorus_labeled() -> tuple[list[Note], list[float], list[str]]:
    verse = grid([60, 62, 64, 65, 64, 62, 60, 62], step=0.5)
    chorus = grid([67, 69, 71, 72, 71, 69, 67, 64], step=0.5)
    phrases = [verse, verse, chorus, chorus, verse, verse, chorus, chorus]
    notes = concat(*phrases)
    # Boundaries at each A↔B change (not A|A or B|B internals).
    # Phrase length = 4 beats.
    bounds = [8.0, 16.0, 24.0]
    labels = ["verse→chorus", "chorus→verse", "verse→chorus"]
    return notes, bounds, labels


def aaab_labeled() -> tuple[list[Note], list[float], list[str]]:
    notes = example_strong_aaab()
    start, end = _span(notes)
    # Last quarter is B.
    return notes, [start + 0.75 * (end - start)], ["A→B"]


def groove_break_labeled() -> tuple[list[Note], list[float], list[str]]:
    notes = example_regular_then_break()
    start, end = _span(notes)
    # Groove is 8 × 4-beat motifs = 32 beats.
    return notes, [32.0], ["groove→break"]


def arch_labeled() -> tuple[list[Note], list[float], list[str]]:
    notes = example_arch_form()
    # Five 2-beat phrases: A B C B A. Changes at 2,4,6,8.
    return notes, [2.0, 4.0, 6.0, 8.0], ["A→B", "B→C", "C→B", "B→A"]


def abab_labeled() -> tuple[list[Note], list[float], list[str]]:
    a = grid([60, 64, 67, 64], step=0.5)
    b = grid([62, 65, 69, 65], step=0.5)
    phrases = [a, b, a, b, a, b, a, b]
    notes = concat(*phrases)
    # Every phrase is a change after the first.
    bounds = [2.0 * i for i in range(1, 8)]
    return notes, bounds, [f"change_{i}" for i in range(1, 8)]


def no_boundary_control() -> tuple[list[Note], list[float], list[str]]:
    notes = example_exact_motif()
    return notes, [], []


LABELED: dict[str, Callable[[], tuple[list[Note], list[float], list[str]]]] = {
    "verse_chorus": verse_chorus_labeled,
    "aaab": aaab_labeled,
    "groove_then_break": groove_break_labeled,
    "arch": arch_labeled,
    "abab": abab_labeled,
    "no_boundary_ostinato": no_boundary_control,
}


def _peaks(values: list[float], *, min_prominence: float = 0.02) -> list[int]:
    if not values:
        return []
    mx = max(values)
    thresh = max(min_prominence, 0.5 * mx if mx > 0 else 1.0)
    peaks = []
    for i, v in enumerate(values):
        left = values[i - 1] if i else v
        right = values[i + 1] if i + 1 < len(values) else v
        if v >= thresh and v >= left and v >= right:
            peaks.append(i)
    if not peaks and values:
        peaks.append(max(range(len(values)), key=lambda i: values[i]))
    return peaks


def _density_change(notes: list[Note], start: float, end: float, k: int, kind: str) -> list[float]:
    buckets = notes_by_onset_window(notes, start, end, k)
    if kind == "note":
        series = [float(len(b)) for b in buckets]
    else:
        series = [float(len({round(n.onset, 5) for n in b})) for b in buckets]
    changes = [0.0]
    for i in range(1, len(series)):
        changes.append(abs(series[i] - series[i - 1]))
    return changes


def _prf(pred: list[float], truth: list[float], tol: float) -> dict[str, float]:
    if not truth and not pred:
        return {"precision": 1.0, "recall": 1.0, "f1": 1.0, "mean_dist_to_peak": 0.0, "n_pred": 0, "n_truth": 0}
    if not truth:
        return {"precision": 0.0, "recall": 1.0, "f1": 0.0, "mean_dist_to_peak": None, "n_pred": len(pred), "n_truth": 0}
    matched_t = set()
    tp = 0
    for p in pred:
        dists = [(abs(p - t), j) for j, t in enumerate(truth)]
        d, j = min(dists)
        if d <= tol and j not in matched_t:
            matched_t.add(j)
            tp += 1
    fp = len(pred) - tp
    fn = len(truth) - len(matched_t)
    prec = tp / (tp + fp) if (tp + fp) else 0.0
    rec = tp / (tp + fn) if (tp + fn) else 0.0
    f1 = (2 * prec * rec / (prec + rec)) if (prec + rec) else 0.0
    nearest = []
    for t in truth:
        if pred:
            nearest.append(min(abs(t - p) for p in pred))
    return {
        "precision": prec,
        "recall": rec,
        "f1": f1,
        "mean_dist_to_peak": (sum(nearest) / len(nearest) if nearest else None),
        "n_pred": len(pred),
        "n_truth": len(truth),
        "tp": tp,
        "fp": fp,
        "fn": fn,
    }


def evaluate_piece(
    name: str,
    notes: list[Note],
    bounds: list[float],
    *,
    n_windows: int = 8,
    seed: int = VALIDATION_SEED,
) -> list[dict]:
    start, end = _span(notes)
    duration = end - start
    width = duration / n_windows
    windows = build_windows(notes, start=start, end=end, n_windows=n_windows)
    ctx = [w["contextual_breaking"] for w in windows]
    note_d = _density_change(notes, start, end, n_windows, "note")
    onset_d = _density_change(notes, start, end, n_windows, "onset")
    rng = random.Random(seed + sum(ord(ch) for ch in name))
    random_series = [rng.random() for _ in range(n_windows)]

    from midi_symmetry.validation.redesign import pitch_distribution_change

    pitch_d = pitch_distribution_change(notes, start, end, n_windows)
    methods = {
        "contextual_breaking": ctx,
        "note_density_change": note_d,
        "onset_density_change": onset_d,
        "pitch_distribution_change": pitch_d,
        "random": random_series,
    }
    # Predictors compared separately (baseline C_t * D and each predictor's own C*D).
    pitch_series = series_for_notes(notes, n_windows=n_windows, axis="pitch")
    pred_rows = evaluate_predictors(pitch_series)
    by_pred: dict[str, list[float]] = {}
    by_own: dict[str, list[float]] = {}
    for row in pred_rows:
        by_pred.setdefault(row["predictor"], []).append(row["contextual_breaking"])
        by_own.setdefault(row["predictor"], []).append(row.get("predictor_breaking", row["contextual_breaking"]))
    for pname, series in by_pred.items():
        methods[f"predictor:{pname}"] = series
    for pname, series in by_own.items():
        methods[f"predictor_ownC:{pname}"] = series

    tol = width  # one window of tolerance
    out = []
    for method, series in methods.items():
        peak_idx = _peaks(series)
        peak_times = [start + (i + 0.5) * width for i in peak_idx]
        stats = _prf(peak_times, bounds, tol)
        out.append(
            {
                "piece": name,
                "method": method,
                "n_windows": n_windows,
                "n_boundaries": len(bounds),
                "tolerance_beats": tol,
                **stats,
                "peak_indices": ",".join(str(i) for i in peak_idx),
                "boundary_times": ",".join(f"{b:.3f}" for b in bounds),
            }
        )
    return out


def run_boundary_validation(*, n_windows: int = 8, seed: int = VALIDATION_SEED) -> list[dict]:
    rows = []
    for name, builder in LABELED.items():
        notes, bounds, _labels = builder()
        rows.extend(evaluate_piece(name, notes, bounds, n_windows=n_windows, seed=seed))
    return rows
