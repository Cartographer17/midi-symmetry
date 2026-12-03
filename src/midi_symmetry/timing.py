"""Timing labels and beat-grid conversion.

The symmetry analyzer reads note times as quarter-note beats:

    onset_beats = midi_ticks / ticks_per_beat

A ``set_tempo`` message changes how those beats map to seconds. It does
not move the ticks. Rewriting a file onto a new beat grid has to keep
each note's time in seconds and assign new tick positions from the new
tempo.

Transcribed MIDI often carries a library default of 120 BPM and 4/4.
That default is not a recovered tempo or meter.
"""

from __future__ import annotations

from pathlib import Path
from typing import Any, Mapping, Sequence

import mido

from midi_symmetry.fixtures import write_midi
from midi_symmetry.notes import Note, parse_midi

TIMING_SOURCES = ("supplied", "verified", "assumed-default")
# Boundaries this close in seconds are treated as the same cut.
WINDOW_ALIGNMENT_TOLERANCE_S = 0.05

ASSUMED_DEFAULT_NOTE = (
    "Tempo and meter on this file are an assumed default grid, often 120 BPM "
    "and 4/4. They are not a recovered tempo or meter. Comparisons that need "
    "verified beats or bars are restricted."
)
SUPPLIED_NOTE = (
    "Timing was taken from tempo and meter events in the MIDI file. "
    "It was not re-estimated from audio."
)
VERIFIED_NOTE = (
    "The caller marked this beat grid as verified. The analyzer still reads "
    "positions from MIDI ticks."
)


def file_sha256(path: str | Path) -> str:
    import hashlib

    digest = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def inspect_timing_events(path: str | Path) -> dict[str, Any]:
    """Report tempo and meter events actually stored in the file.

    Missing events are not filled in. The parser's 120 BPM and 4/4
    fallbacks are a different step.
    """
    midi = mido.MidiFile(str(path))
    tempos: list[int] = []
    signatures: list[tuple[int, int]] = []
    for track in midi.tracks:
        for msg in track:
            if msg.type == "set_tempo":
                tempos.append(int(msg.tempo))
            elif msg.type == "time_signature":
                signatures.append((int(msg.numerator), int(msg.denominator)))
    return {
        "ticks_per_beat": int(midi.ticks_per_beat or 0),
        "tempos_us_per_beat": tempos,
        "time_signatures": signatures,
        "has_set_tempo": bool(tempos),
        "has_time_signature": bool(signatures),
    }


def distinct_tempos(path: str | Path) -> list[int]:
    """Tempo events in file order, with repeats of the same value removed.

    An unreadable file returns no tempos. That is not evidence of a
    single tempo; callers that need a claim should treat a read failure
    as not eligible.
    """
    try:
        found = inspect_timing_events(path)
    except Exception:
        return []
    seen: list[int] = []
    for tempo in found["tempos_us_per_beat"]:
        if tempo not in seen:
            seen.append(tempo)
    return seen


def has_single_tempo(path: str | Path) -> bool:
    """True only when the file was read and does not change tempo.

    No tempo event means the parser's one default. Two events with the
    same value are still one tempo. Different values are a tempo change,
    and those files are not eligible for a one-tempo alignment claim.
    """
    try:
        inspect_timing_events(path)
    except Exception:
        return False
    return len(distinct_tempos(path)) <= 1


def classify_timing_source(path: str | Path) -> str:
    """Label an original MIDI file's timing.

    ``supplied`` requires both a tempo event and a time-signature event.
    Anything else is ``assumed-default``, because the parser would fill
    120 BPM and 4/4. ``verified`` is never inferred. An unreadable file is
    ``assumed-default`` here so the exporter can report the parse failure.
    """
    try:
        found = inspect_timing_events(path)
    except Exception:
        return "assumed-default"
    if found["has_set_tempo"] and found["has_time_signature"]:
        return "supplied"
    return "assumed-default"


def timing_note(source: str) -> str:
    if source == "supplied":
        return SUPPLIED_NOTE
    if source == "verified":
        return VERIFIED_NOTE
    if source == "assumed-default":
        return ASSUMED_DEFAULT_NOTE
    raise ValueError(f"Unknown timing source: {source}")


def seconds_per_beat(tempo_us_per_beat: int) -> float:
    if tempo_us_per_beat <= 0:
        raise ValueError("tempo_us_per_beat must be positive")
    return float(tempo_us_per_beat) / 1_000_000.0


def bpm_to_us(tempo_bpm: float) -> int:
    if tempo_bpm <= 0:
        raise ValueError("tempo_bpm must be positive")
    return int(round(60_000_000.0 / float(tempo_bpm)))


def note_times_seconds(performance) -> list[dict[str, Any]]:
    """Note times in seconds, using the performance tempo.

    Onsets stored on the performance are in quarter-note beats.
    """
    scale = seconds_per_beat(performance.tempo_us_per_beat)
    rows = []
    for note in performance.notes:
        rows.append(
            {
                "pitch": int(note.pitch),
                "start_seconds": float(note.onset) * scale,
                "end_seconds": float(note.offset) * scale,
                "velocity": int(note.velocity),
                "channel": int(note.channel),
            }
        )
    return rows


def rewrite_midi_preserving_seconds(
    source: str | Path,
    dest: str | Path,
    *,
    tempo_bpm: float,
    numerator: int = 4,
    denominator: int = 4,
    ticks_per_beat: int = 480,
) -> Path:
    """Write ``dest`` at ``tempo_bpm`` without moving notes in seconds.

    Tick positions are regenerated from those seconds. Changing only the
    ``set_tempo`` meta event is not this operation and does not do this.
    """
    performance = parse_midi(source)
    scale = seconds_per_beat(bpm_to_us(tempo_bpm))
    notes: list[Note] = []
    for row in note_times_seconds(performance):
        start = row["start_seconds"] / scale
        end = row["end_seconds"] / scale
        notes.append(
            Note(
                pitch=row["pitch"],
                onset=start,
                duration=max(end - start, 0.0),
                velocity=row["velocity"],
                channel=row["channel"],
            )
        )
    return write_midi(
        dest,
        notes,
        ticks_per_beat=ticks_per_beat,
        numerator=numerator,
        denominator=denominator,
        tempo=bpm_to_us(tempo_bpm),
    )


def _window_seconds(row: Mapping[str, Any], seconds_per_beat_value: float) -> tuple[float, float]:
    start = float(row["start_time"]) * seconds_per_beat_value
    end = float(row["end_time"]) * seconds_per_beat_value
    return start, end


def match_window_boundaries(
    rows_a: Sequence[Mapping[str, Any]],
    rows_b: Sequence[Mapping[str, Any]],
    *,
    seconds_per_beat_a: float,
    seconds_per_beat_b: float,
    tolerance_s: float = WINDOW_ALIGNMENT_TOLERANCE_S,
) -> dict[str, Any]:
    """Pair windows whose second-boundaries agree.

    ``start_time`` and ``end_time`` are quarter-note beats, the unit the
    state analyzer stores. Equal ``window_index`` values are not a match.
    Each series is divided on its own first-to-last note span, so the
    same index on two transcriptions is not the same audio interval
    unless the boundaries happen to land together.
    """
    if seconds_per_beat_a <= 0 or seconds_per_beat_b <= 0:
        raise ValueError("seconds_per_beat must be positive")
    if tolerance_s < 0:
        raise ValueError("tolerance_s must be non-negative")

    spans_b = []
    for row in rows_b:
        start, end = _window_seconds(row, seconds_per_beat_b)
        spans_b.append((int(row["window_index"]), start, end))

    matches = []
    unmatched_a: list[int] = []
    used_b: set[int] = set()
    for row in rows_a:
        index_a = int(row["window_index"])
        start_a, end_a = _window_seconds(row, seconds_per_beat_a)
        found = None
        for pos, (index_b, start_b, end_b) in enumerate(spans_b):
            if pos in used_b:
                continue
            if abs(start_a - start_b) <= tolerance_s and abs(end_a - end_b) <= tolerance_s:
                found = (pos, index_b, start_b, end_b)
                break
        if found is None:
            unmatched_a.append(index_a)
            continue
        pos, index_b, start_b, end_b = found
        used_b.add(pos)
        matches.append(
            {
                "window_a": index_a,
                "window_b": index_b,
                "start_seconds": start_a,
                "end_seconds": end_a,
                "same_index": index_a == index_b,
            }
        )
    unmatched_b = [spans_b[pos][0] for pos in range(len(spans_b)) if pos not in used_b]
    return {
        "matches": matches,
        "unmatched_a": unmatched_a,
        "unmatched_b": unmatched_b,
        "tolerance_seconds": tolerance_s,
        "matched_on": "second_boundaries",
        "note": (
            "Window indexes are not matched to each other. A pair is included "
            "only when both boundaries agree in seconds. Method disagreement "
            "on a matched window is disagreement, not a ground-truth error. "
            "Eight windows is the analyzer setting for each item's own span, "
            "not a claim that eight is optimal."
        ),
    }
