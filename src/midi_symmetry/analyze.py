"""Combine pitch, rhythm, and form scores."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, BinaryIO

from midi_symmetry.form import form_score
from midi_symmetry.notes import MidiPerformance, Note, parse_midi
from midi_symmetry.pitch import pitch_score
from midi_symmetry.rhythm import rhythm_score


@dataclass
class Scores:
    pitch: float
    rhythm: float
    form: float
    details: dict[str, Any] = field(default_factory=dict)

    def as_dict(self) -> dict[str, Any]:
        return {
            "pitch": self.pitch,
            "rhythm": self.rhythm,
            "form": self.form,
            "details": self.details,
        }


def analyze_notes(
    notes: list[Note] | tuple[Note, ...],
    beats_per_bar: float = 4.0,
    extra: dict[str, Any] | None = None,
) -> Scores:
    pitch = pitch_score(notes)
    rhythm = rhythm_score(notes, beats_per_bar=beats_per_bar)
    form = form_score(notes, beats_per_bar=beats_per_bar)
    details: dict[str, Any] = {
        "pitch": pitch,
        "rhythm": rhythm,
        "form": form,
        "n_notes": len(notes),
        "beats_per_bar": beats_per_bar,
    }
    if extra:
        details.update(extra)
    return Scores(
        pitch=float(pitch["score"]),
        rhythm=float(rhythm["score"]),
        form=float(form["score"]),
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
