"""Small note-list helpers used only by the validation suite."""

from __future__ import annotations

from midi_symmetry.notes import Note


def clone(
    note: Note,
    *,
    pitch: int | None = None,
    onset: float | None = None,
    duration: float | None = None,
    velocity: int | None = None,
    channel: int | None = None,
) -> Note:
    return Note(
        pitch=note.pitch if pitch is None else int(pitch),
        onset=note.onset if onset is None else float(onset),
        duration=note.duration if duration is None else float(duration),
        velocity=note.velocity if velocity is None else int(velocity),
        channel=note.channel if channel is None else int(channel),
    )


def shift(notes: list[Note], delta: float) -> list[Note]:
    return [clone(n, onset=n.onset + delta) for n in notes]


def concat(*phrases: list[Note]) -> list[Note]:
    out: list[Note] = []
    t = 0.0
    for phrase in phrases:
        if not phrase:
            continue
        start = min(n.onset for n in phrase)
        local = [clone(n, onset=n.onset - start + t) for n in phrase]
        out.extend(local)
        t = max(n.offset for n in local)
    return out


def repeat_phrase(phrase: list[Note], times: int) -> list[Note]:
    return concat(*([phrase] * times))


def grid(
    pitches: list[int],
    *,
    start: float = 0.0,
    step: float = 1.0,
    duration: float | None = None,
    velocity: int = 80,
    channel: int = 0,
) -> list[Note]:
    dur = step if duration is None else duration
    notes = []
    t = start
    for pitch in pitches:
        notes.append(Note(pitch=int(pitch), onset=t, duration=dur, velocity=velocity, channel=channel))
        t += step
    return notes


def onsets_to_notes(
    onsets: list[float],
    *,
    pitch: int = 60,
    duration: float = 0.2,
    velocity: int = 80,
    channel: int = 0,
) -> list[Note]:
    return [
        Note(pitch=pitch, onset=float(t), duration=duration, velocity=velocity, channel=channel)
        for t in onsets
    ]


def melody_only(notes: list[Note]) -> list[Note]:
    """Keep the highest pitched note at each onset (experimental polyphony mode)."""
    buckets: dict[float, Note] = {}
    for note in notes:
        if note.is_drum:
            continue
        key = round(note.onset, 6)
        prev = buckets.get(key)
        if prev is None or note.pitch > prev.pitch:
            buckets[key] = note
    return [buckets[k] for k in sorted(buckets)]


def pitched_only(notes: list[Note]) -> list[Note]:
    return [n for n in notes if not n.is_drum]


def drums_only(notes: list[Note]) -> list[Note]:
    return [n for n in notes if n.is_drum]
