"""Combine the 15-metric analysis surface."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, BinaryIO

from midi_symmetry.events import breaking_strength_stats, local_breaking_series
from midi_symmetry.form import form_score
from midi_symmetry.notes import MidiPerformance, Note, parse_midi
from midi_symmetry.pitch import pitch_score
from midi_symmetry.rhythm import rhythm_score

# Higher = more symmetric for 1–8; higher = more breaking for 9–14.
# Metric 15 is a count.
SYMMETRY_METRICS: tuple[tuple[str, str], ...] = (
    ("rhythmic_rotational_symmetry", "Rhythmic rotational symmetry"),
    ("rhythmic_reflection_symmetry", "Rhythmic reflection symmetry"),
    ("pitch_transpositional_symmetry", "Pitch transpositional symmetry"),
    ("pitch_inversion_symmetry", "Pitch inversion symmetry"),
    ("temporal_phrase_reflection_symmetry", "Temporal / phrase reflection symmetry"),
    ("repetition_self_similarity", "Repetition / self-similarity"),
    ("overall_rhythmic_symmetry", "Overall rhythmic symmetry"),
    ("overall_pitch_symmetry", "Overall pitch symmetry"),
)

BREAKING_METRICS: tuple[tuple[str, str], ...] = (
    ("rhythmic_symmetry_breaking", "Rhythmic symmetry breaking"),
    ("pitch_symmetry_breaking", "Pitch symmetry breaking"),
    ("combined_rhythm_pitch_breaking", "Combined rhythm-and-pitch symmetry breaking"),
    ("average_breaking_strength", "Average symmetry-breaking strength"),
    ("maximum_breaking_strength", "Maximum symmetry-breaking strength"),
    ("variance_breaking_strength", "Variance of symmetry-breaking strength"),
    ("n_major_breaking_events", "Number of major symmetry-breaking events"),
)

ALL_METRIC_KEYS: tuple[str, ...] = tuple(k for k, _ in SYMMETRY_METRICS + BREAKING_METRICS)


@dataclass
class Scores:
    rhythmic_rotational_symmetry: float
    rhythmic_reflection_symmetry: float
    pitch_transpositional_symmetry: float
    pitch_inversion_symmetry: float
    temporal_phrase_reflection_symmetry: float
    repetition_self_similarity: float
    overall_rhythmic_symmetry: float
    overall_pitch_symmetry: float
    rhythmic_symmetry_breaking: float
    pitch_symmetry_breaking: float
    combined_rhythm_pitch_breaking: float
    average_breaking_strength: float
    maximum_breaking_strength: float
    variance_breaking_strength: float
    n_major_breaking_events: int
    details: dict[str, Any] = field(default_factory=dict)

    @property
    def pitch(self) -> float:
        """Deprecated alias of ``pitch_symmetry_breaking``."""
        return self.pitch_symmetry_breaking

    @property
    def rhythm(self) -> float:
        """Deprecated alias of ``rhythmic_symmetry_breaking``."""
        return self.rhythmic_symmetry_breaking

    @property
    def form(self) -> float:
        """Deprecated alias: 1 − max(phrase reflection, repetition)."""
        return 1.0 - max(
            self.temporal_phrase_reflection_symmetry,
            self.repetition_self_similarity,
        )

    def metric_values(self) -> dict[str, float | int]:
        return {key: getattr(self, key) for key in ALL_METRIC_KEYS}

    def as_dict(self) -> dict[str, Any]:
        return {
            "convention": {
                "symmetry": "higher = more symmetric, range [0, 1]",
                "symmetry_breaking": "higher = more breaking; [0, 1] except n_major_breaking_events (count) and variance (population variance of a [0, 1] series, so [0, 0.25])",
            },
            "scores": self.metric_values(),
            "symmetry": {key: getattr(self, key) for key, _ in SYMMETRY_METRICS},
            "symmetry_breaking": {key: getattr(self, key) for key, _ in BREAKING_METRICS},
            "deprecated_aliases": {
                "pitch": self.pitch,
                "rhythm": self.rhythm,
                "form": self.form,
            },
            "details": self.details,
        }


def _json_safe_form(form: dict[str, Any]) -> dict[str, Any]:
    skip = {"features"}
    return {key: value for key, value in form.items() if key not in skip}


def analyze_notes(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
    extra: dict[str, Any] | None = None,
) -> Scores:
    pitch = pitch_score(notes)
    rhythm = rhythm_score(notes, beats_per_bar=beats_per_bar)
    form = form_score(notes, beats_per_bar=beats_per_bar)
    series = local_breaking_series(
        notes,
        form["features"],
        float(form["start"]),
        float(form["end"]),
        beats_per_bar,
    )
    events = breaking_strength_stats(series)

    overall_rhythm = float(rhythm["overall_symmetry"])
    overall_pitch = float(pitch["overall_symmetry"])
    rhythm_break = 1.0 - overall_rhythm
    pitch_break = 1.0 - overall_pitch

    details: dict[str, Any] = {
        "pitch": pitch,
        "rhythm": rhythm,
        "form": _json_safe_form(form),
        "events": {k: v for k, v in events.items() if k != "series"} | {"series": series},
        "n_notes": len(notes),
        "beats_per_bar": beats_per_bar,
    }
    if extra:
        details.update(extra)

    return Scores(
        rhythmic_rotational_symmetry=float(rhythm["rotational_symmetry"]),
        rhythmic_reflection_symmetry=float(rhythm["reflection_symmetry"]),
        pitch_transpositional_symmetry=float(pitch["transpositional_symmetry"]),
        pitch_inversion_symmetry=float(pitch["inversion_symmetry"]),
        temporal_phrase_reflection_symmetry=float(form["palindrome_similarity"]),
        repetition_self_similarity=float(form["repetition_self_similarity"]),
        overall_rhythmic_symmetry=overall_rhythm,
        overall_pitch_symmetry=overall_pitch,
        rhythmic_symmetry_breaking=rhythm_break,
        pitch_symmetry_breaking=pitch_break,
        combined_rhythm_pitch_breaking=0.5 * rhythm_break + 0.5 * pitch_break,
        average_breaking_strength=float(events["average_breaking_strength"]),
        maximum_breaking_strength=float(events["maximum_breaking_strength"]),
        variance_breaking_strength=float(events["variance_breaking_strength"]),
        n_major_breaking_events=int(events["n_major_breaking_events"]),
        details=details,
    )


def analyze_performance(performance: MidiPerformance) -> Scores:
    return analyze_notes(
        performance.notes,
        beats_per_bar=performance.beats_per_bar,
        extra={
            "time_signature": f"{performance.numerator}/{performance.denominator}",
            "ticks_per_beat": performance.ticks_per_beat,
        },
    )


def analyze_midi(source: str | Path | BinaryIO) -> Scores:
    return analyze_performance(parse_midi(source))
