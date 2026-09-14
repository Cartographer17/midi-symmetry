"""MIDI note extraction."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import BinaryIO

import mido

DRUM_CHANNEL = 9  # General MIDI percussion (0-based)


@dataclass(frozen=True)
class Note:
    """A single MIDI note, with time in quarter-note beats."""

    pitch: int
    onset: float
    duration: float
    velocity: int = 80
    channel: int = 0

    @property
    def offset(self) -> float:
        return self.onset + self.duration

    @property
    def is_drum(self) -> bool:
        return self.channel == DRUM_CHANNEL

    @property
    def pitch_class(self) -> int:
        return self.pitch % 12

    @property
    def weight(self) -> float:
        """Duration scaled by velocity; used as musical mass."""
        return max(self.duration, 0.0) * (self.velocity / 127.0)


@dataclass(frozen=True)
class MidiPerformance:
    notes: tuple[Note, ...]
    ticks_per_beat: int
    beats_per_bar: float
    numerator: int
    denominator: int
    tempo_us_per_beat: int = 500000

    @property
    def pitched_notes(self) -> tuple[Note, ...]:
        return tuple(n for n in self.notes if not n.is_drum)

    @property
    def tempo_bpm(self) -> float:
        if self.tempo_us_per_beat <= 0:
            return 120.0
        return 60_000_000.0 / float(self.tempo_us_per_beat)


def parse_midi(source: str | Path | BinaryIO) -> MidiPerformance:
    """Parse a MIDI file into notes with times in quarter-note beats.

    Overlapping notes and multiple tracks are preserved. A ``note_on`` with
    velocity 0 is treated as ``note_off``. Unmatched note-ons at end-of-track
    are closed at the last event time.
    """
    if hasattr(source, "read"):
        midi = mido.MidiFile(file=source)
    else:
        midi = mido.MidiFile(str(source))
    ticks_per_beat = midi.ticks_per_beat or 480
    numerator, denominator = 4, 4
    tempo_us_per_beat = 500000
    saw_tempo = False
    abs_ticks = 0
    pending: dict[tuple[int, int], list[tuple[int, int]]] = {}
    notes: list[Note] = []

    for msg in mido.merge_tracks(midi.tracks):
        abs_ticks += msg.time
        if msg.type == "time_signature":
            numerator = int(msg.numerator)
            denominator = int(msg.denominator) or 4
        if msg.type == "set_tempo" and not saw_tempo:
            tempo_us_per_beat = int(msg.tempo)
            saw_tempo = True
        if msg.type == "note_on" and msg.velocity > 0:
            pending.setdefault((msg.channel, msg.note), []).append((abs_ticks, msg.velocity))
        elif msg.type in {"note_off", "note_on"}:
            key = (msg.channel, msg.note)
            stack = pending.get(key)
            if not stack:
                continue
            start_ticks, velocity = stack.pop(0)
            duration_ticks = max(abs_ticks - start_ticks, 0)
            notes.append(
                Note(
                    pitch=msg.note,
                    onset=start_ticks / ticks_per_beat,
                    duration=duration_ticks / ticks_per_beat,
                    velocity=velocity,
                    channel=msg.channel,
                )
            )

    for (channel, pitch), stack in pending.items():
        for start_ticks, velocity in stack:
            notes.append(
                Note(
                    pitch=pitch,
                    onset=start_ticks / ticks_per_beat,
                    duration=max(abs_ticks - start_ticks, 0) / ticks_per_beat,
                    velocity=velocity,
                    channel=channel,
                )
            )

    notes.sort(key=lambda n: (n.onset, n.pitch, n.channel))
    beats_per_bar = numerator * (4.0 / denominator)
    return MidiPerformance(
        notes=tuple(notes),
        ticks_per_beat=ticks_per_beat,
        beats_per_bar=beats_per_bar,
        numerator=numerator,
        denominator=denominator,
        tempo_us_per_beat=tempo_us_per_beat,
    )


def melody_contour(notes: list[Note] | tuple[Note, ...], quantize: float = 32.0) -> list[int]:
    """Highest pitch at each quantized onset; a simple melody-line heuristic."""
    pitched = [n for n in notes if not n.is_drum]
    if not pitched:
        return []
    buckets: dict[int, int] = {}
    for note in pitched:
        key = int(round(note.onset * quantize))
        buckets[key] = note.pitch if key not in buckets else max(buckets[key], note.pitch)
    return [buckets[k] for k in sorted(buckets)]


def unique_onsets(notes: list[Note] | tuple[Note, ...], quantize: float = 32.0) -> list[float]:
    """Sorted unique onset times in beats, quantized to ``1/quantize`` beats."""
    if not notes:
        return []
    keys = sorted({int(round(n.onset * quantize)) for n in notes})
    return [k / quantize for k in keys]
