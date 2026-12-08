"""Score notes into a flat validation row without changing production APIs."""

from __future__ import annotations

from typing import Any

from midi_symmetry.analyze import ALL_METRIC_KEYS, analyze_notes
from midi_symmetry.notes import Note


def score_notes(
    notes: list[Note] | tuple[Note, ...],
    *,
    beats_per_bar: float = 4.0,
    extra: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Return production scores plus components / coords / window summaries."""
    scores = analyze_notes(notes, beats_per_bar=beats_per_bar, extra=extra)
    row: dict[str, Any] = {key: getattr(scores, key) for key in ALL_METRIC_KEYS}
    details = scores.details or {}
    for block in ("components", "coords", "window_summary", "controls"):
        payload = details.get(block) or {}
        for key, value in payload.items():
            row[key] = value
    row["n_notes"] = details.get("n_notes", len(notes))
    row["beats_per_bar"] = beats_per_bar
    for block in ("sequential_pitch", "canonical_pitch"):
        for key, value in (details.get(block) or {}).items():
            row[key] = value
    return row


def in_unit_interval(value: float | int | None, *, allow_count: bool = False) -> bool:
    if value is None:
        return False
    if allow_count:
        return int(value) >= 0
    number = float(value)
    return 0.0 <= number <= 1.0
