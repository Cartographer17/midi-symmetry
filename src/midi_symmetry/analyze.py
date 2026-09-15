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
from midi_symmetry.summaries import control_features, summarize_windows
from midi_symmetry.weights import (
    PITCH_SYMMETRY_WEIGHTS,
    RHYTHM_SYMMETRY_WEIGHTS,
    song_coords,
    weighted_mean,
)
from midi_symmetry.schema import (
    PITCH_CANONICAL,
    SCHEMA_VERSION,
    SEQUENTIAL_PITCH_KEYS,
    alias_payload,
)
from midi_symmetry.windows import build_windows

# Higher = more symmetric for 1–8; higher = more breaking for 9–14.
# Metric 15 is a count.
SYMMETRY_METRICS: tuple[tuple[str, str], ...] = (
    ("rhythmic_rotational_symmetry", "Rhythmic rotational symmetry"),
    ("rhythmic_reflection_symmetry", "Rhythmic reflection symmetry"),
    ("pitch_transpositional_symmetry", "Pitch-class transposition (distributional) [alias]"),
    ("pitch_inversion_symmetry", "Pitch-class inversion (distributional) [alias]"),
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
    def pitch_class_transposition_distribution_similarity(self) -> float:
        """Canonical name of the distributional PC-necklace transposition score."""
        return self.pitch_transpositional_symmetry

    @property
    def pitch_class_inversion_distribution_similarity(self) -> float:
        """Canonical name of the distributional PC-necklace inversion score."""
        return self.pitch_inversion_symmetry

    @property
    def melodic_transposition_symmetry(self) -> float:
        return float((self.details.get("sequential_pitch") or {}).get("melodic_transposition_symmetry") or 0.0)

    @property
    def melodic_inversion_symmetry(self) -> float:
        return float((self.details.get("sequential_pitch") or {}).get("melodic_inversion_symmetry") or 0.0)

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
        values = self.metric_values()
        return {
            "schema_version": SCHEMA_VERSION,
            "convention": {
                "symmetry": "higher = more symmetric, range [0, 1]",
                "symmetry_breaking": "higher = more breaking; [0, 1] except n_major_breaking_events (count) and variance (population variance of a [0, 1] series, so [0, 0.25])",
                "pitch_names": (
                    "Part 1 keys pitch_transpositional_symmetry / "
                    "pitch_inversion_symmetry are aliases of distributional "
                    "PC-necklace scores. Sequence-aware scores live under "
                    "sequential_pitch and are not folded into R_s/P_s."
                ),
            },
            "scores": values,
            "canonical_pitch": {
                PITCH_CANONICAL["pitch_transpositional_symmetry"]: self.pitch_class_transposition_distribution_similarity,
                PITCH_CANONICAL["pitch_inversion_symmetry"]: self.pitch_class_inversion_distribution_similarity,
            },
            "sequential_pitch": {
                key: getattr(self, key) for key in SEQUENTIAL_PITCH_KEYS
            },
            "symmetry": {key: getattr(self, key) for key, _ in SYMMETRY_METRICS},
            "symmetry_breaking": {key: getattr(self, key) for key, _ in BREAKING_METRICS},
            "deprecated_aliases": {
                "pitch": self.pitch,
                "rhythm": self.rhythm,
                "form": self.form,
                **{old: values[old] for old in PITCH_CANONICAL},
            },
            "schema": alias_payload(values),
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

    rhythm_components = {
        "rhythmic_rotational_symmetry": float(rhythm["rotational_symmetry"]),
        "rhythmic_reflection_symmetry": float(rhythm["reflection_symmetry"]),
        "ioi_palindrome_symmetry": float(rhythm["ioi_palindrome_symmetry"]),
    }
    pitch_components = {
        "pitch_transpositional_symmetry": float(pitch["transpositional_symmetry"]),
        "pitch_inversion_symmetry": float(pitch["inversion_symmetry"]),
        "sequential_contour_symmetry": float(pitch["sequential_symmetry"]),
    }
    overall_rhythm = weighted_mean(rhythm_components, RHYTHM_SYMMETRY_WEIGHTS)
    overall_pitch = weighted_mean(pitch_components, PITCH_SYMMETRY_WEIGHTS)
    rhythm_break = 1.0 - overall_rhythm
    pitch_break = 1.0 - overall_pitch
    coords = song_coords(overall_rhythm, overall_pitch)

    identity = {}
    if extra:
        identity = {
            "song_id": extra.get("song_id"),
            "midi_path": extra.get("midi_path"),
            "msd_track_id": extra.get("msd_track_id"),
            "midi_md5": extra.get("midi_md5"),
        }
    windows = build_windows(
        notes,
        beats_per_bar=beats_per_bar,
        start=float(form["start"]) if form["windows"] else None,
        end=float(form["end"]) if form["windows"] else None,
        n_windows=int(form["windows"]) if form["windows"] else None,
        chroma=form["features"] if form["features"] else None,
        song_id=identity.get("song_id"),
        midi_path=identity.get("midi_path"),
        msd_track_id=identity.get("msd_track_id"),
        midi_md5=identity.get("midi_md5"),
    )
    window_summary = summarize_windows(windows)
    tempo_bpm = extra.get("tempo_bpm") if extra else None
    controls = control_features(notes, beats_per_bar=beats_per_bar, tempo_bpm=tempo_bpm)

    details: dict[str, Any] = {
        "pitch": pitch,
        "rhythm": rhythm,
        "form": _json_safe_form(form),
        "events": {k: v for k, v in events.items() if k != "series"} | {"series": series},
        "n_notes": len(notes),
        "beats_per_bar": beats_per_bar,
        "weights": {
            "rhythm": dict(RHYTHM_SYMMETRY_WEIGHTS),
            "pitch": dict(PITCH_SYMMETRY_WEIGHTS),
            "note": "R_s and P_s are equal-weight means of the named components; R_b=1-R_s, P_b=1-P_s.",
        },
        "components": {**rhythm_components, **pitch_components},
        "canonical_pitch": {
            "pitch_class_transposition_distribution_similarity": pitch_components["pitch_transpositional_symmetry"],
            "pitch_class_inversion_distribution_similarity": pitch_components["pitch_inversion_symmetry"],
        },
        "sequential_pitch": {
            "melodic_transposition_symmetry": float(pitch.get("melodic_transposition_symmetry", 0.0)),
            "melodic_transposition_k": pitch.get("melodic_transposition_k"),
            "melodic_transposition_n": pitch.get("melodic_transposition_n"),
            "melodic_transposition_confidence": pitch.get("melodic_transposition_confidence"),
            "melodic_transposition_lag": pitch.get("melodic_transposition_lag"),
            "melodic_transposition_alignment": pitch.get("melodic_transposition_alignment"),
            "melodic_inversion_symmetry": float(pitch.get("melodic_inversion_symmetry", 0.0)),
            "melodic_inversion_axis": pitch.get("melodic_inversion_axis"),
            "melodic_inversion_n": pitch.get("melodic_inversion_n"),
            "melodic_inversion_confidence": pitch.get("melodic_inversion_confidence"),
            "melodic_inversion_lag": pitch.get("melodic_inversion_lag"),
            "melodic_inversion_alignment": pitch.get("melodic_inversion_alignment"),
            "melodic_sequence_length": pitch.get("melodic_sequence_length"),
        },
        "coords": coords,
        "windows": windows,
        "window_summary": window_summary,
        "controls": controls,
    }
    if extra:
        details.update(extra)

    return Scores(
        rhythmic_rotational_symmetry=rhythm_components["rhythmic_rotational_symmetry"],
        rhythmic_reflection_symmetry=rhythm_components["rhythmic_reflection_symmetry"],
        pitch_transpositional_symmetry=pitch_components["pitch_transpositional_symmetry"],
        pitch_inversion_symmetry=pitch_components["pitch_inversion_symmetry"],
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
            "tempo_bpm": performance.tempo_bpm,
            "tempo_us_per_beat": performance.tempo_us_per_beat,
        },
    )


def analyze_midi(source: str | Path | BinaryIO) -> Scores:
    return analyze_performance(parse_midi(source))
