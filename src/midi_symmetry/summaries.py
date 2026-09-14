"""Song-level summaries derived from the time-window table.

These sit *beside* the 15 song-level necklace/form scores. They do not
replace component symmetries. Rhythm and pitch contextual series are
summarized separately as well as combined.
"""

from __future__ import annotations

import statistics
from typing import Any, Sequence

from midi_symmetry.events import MAJOR_EVENT_THRESHOLD
from midi_symmetry.mathutil import count_threshold_runs, population_variance, safe_mean

CONTEXTUAL_EVENT_THRESHOLD = MAJOR_EVENT_THRESHOLD


def _values(rows: Sequence[dict[str, Any]], key: str) -> list[float]:
    out: list[float] = []
    for row in rows:
        value = row.get(key)
        if value is None:
            continue
        try:
            out.append(float(value))
        except (TypeError, ValueError):
            continue
    return out


def _median(values: list[float]) -> float | None:
    if not values:
        return None
    return float(statistics.median(values))


def _run_starts(rows: Sequence[dict[str, Any]], key: str, threshold: float) -> list[float]:
    starts: list[float] = []
    in_run = False
    for row in rows:
        value = row.get(key)
        try:
            number = float(value) if value is not None else 0.0
        except (TypeError, ValueError):
            number = 0.0
        if number >= threshold:
            if not in_run:
                starts.append(float(row.get("start_time") or 0.0))
                in_run = True
        else:
            in_run = False
    return starts


def _spacings(starts: list[float]) -> dict[str, float | None]:
    if len(starts) < 2:
        return {"mean_event_spacing": None, "min_event_spacing": None, "n_gaps": 0}
    gaps = [starts[i + 1] - starts[i] for i in range(len(starts) - 1)]
    return {
        "mean_event_spacing": safe_mean(gaps),
        "min_event_spacing": min(gaps),
        "n_gaps": len(gaps),
    }


def _axis_summary(
    rows: Sequence[dict[str, Any]],
    breaking_key: str,
    prefix: str,
    threshold: float,
    duration: float,
) -> dict[str, Any]:
    series = _values(rows, breaking_key)
    ordered = sorted(rows, key=lambda r: int(r.get("window_index") or 0))
    starts = _run_starts(ordered, breaking_key, threshold)
    spacings = _spacings(starts)
    widths_break = 0.0
    strongest_loc = None
    strongest_val = None
    for row in ordered:
        try:
            b = float(row.get(breaking_key) or 0.0)
        except (TypeError, ValueError):
            b = 0.0
        width = float(row.get("end_time") or 0.0) - float(row.get("start_time") or 0.0)
        if b >= threshold:
            widths_break += max(width, 0.0)
        if strongest_val is None or b > strongest_val:
            strongest_val = b
            mid = (float(row.get("start_time") or 0.0) + float(row.get("end_time") or 0.0)) / 2.0
            strongest_loc = (mid - float(ordered[0].get("start_time") or 0.0)) / duration if duration > 0 else None
    return {
        f"{prefix}_mean": safe_mean(series) if series else None,
        f"{prefix}_median": _median(series),
        f"{prefix}_max": max(series) if series else None,
        f"{prefix}_variance": population_variance(series) if series else None,
        f"{prefix}_n_events": count_threshold_runs(series, threshold) if series else 0,
        f"{prefix}_breaking_duration_proportion": (widths_break / duration) if duration > 0 else None,
        f"{prefix}_strongest_event_location": strongest_loc,
        f"{prefix}_mean_event_spacing": spacings["mean_event_spacing"],
        f"{prefix}_min_event_spacing": spacings["min_event_spacing"],
    }


def summarize_windows(
    rows: Sequence[dict[str, Any]],
    *,
    threshold: float = CONTEXTUAL_EVENT_THRESHOLD,
) -> dict[str, Any]:
    if not rows:
        return {
            "n_windows": 0,
            "window_span_beats": 0.0,
        }
    ordered = sorted(rows, key=lambda r: int(r.get("window_index") or 0))
    start = float(ordered[0].get("start_time") or 0.0)
    end = float(ordered[-1].get("end_time") or start)
    duration = max(end - start, 0.0)
    out: dict[str, Any] = {
        "n_windows": len(ordered),
        "window_span_beats": duration,
        "contextual_event_threshold": threshold,
    }
    out.update(_axis_summary(ordered, "contextual_breaking", "contextual_breaking", threshold, duration))
    out.update(_axis_summary(ordered, "rhythm_contextual_breaking", "rhythm_contextual_breaking", threshold, duration))
    out.update(_axis_summary(ordered, "pitch_contextual_breaking", "pitch_contextual_breaking", threshold, duration))
    out["mean_established_pattern_confidence"] = safe_mean(_values(ordered, "established_pattern_confidence"))
    out["mean_rhythm_window_symmetry"] = safe_mean(_values(ordered, "rhythm_symmetry"))
    out["mean_pitch_window_symmetry"] = safe_mean(_values(ordered, "pitch_symmetry"))
    return out


def control_features(
    notes: Sequence[Any],
    *,
    beats_per_bar: float = 4.0,
    tempo_bpm: float | None = None,
) -> dict[str, Any]:
    """Duration, tempo, density — metadata, not symmetry scores."""
    if not notes:
        return {
            "duration_beats": 0.0,
            "duration_seconds": 0.0,
            "tempo_bpm": tempo_bpm,
            "n_notes": 0,
            "n_pitched": 0,
            "n_drum": 0,
            "note_density_per_beat": 0.0,
            "pitched_density_per_beat": 0.0,
            "beats_per_bar": beats_per_bar,
        }
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    duration = max(end - start, 0.0)
    n_notes = len(notes)
    n_pitched = sum(1 for n in notes if not getattr(n, "is_drum", False))
    n_drum = n_notes - n_pitched
    bpm = float(tempo_bpm) if tempo_bpm and tempo_bpm > 0 else None
    seconds = (duration * 60.0 / bpm) if bpm else None
    return {
        "duration_beats": duration,
        "duration_seconds": seconds,
        "tempo_bpm": bpm,
        "n_notes": n_notes,
        "n_pitched": n_pitched,
        "n_drum": n_drum,
        "note_density_per_beat": (n_notes / duration) if duration > 0 else 0.0,
        "pitched_density_per_beat": (n_pitched / duration) if duration > 0 else 0.0,
        "beats_per_bar": beats_per_bar,
    }
