"""Build MIDI files and in-memory fixtures."""

from __future__ import annotations

from pathlib import Path

from mido import Message, MetaMessage, MidiFile, MidiTrack

from midi_symmetry.notes import Note

TPB = 480


def notes_to_midi(
    notes: list[Note],
    *,
    ticks_per_beat: int = TPB,
    numerator: int = 4,
    denominator: int = 4,
    tempo: int = 500000,
    name: str = "midi-symmetry",
) -> MidiFile:
    mid = MidiFile(ticks_per_beat=ticks_per_beat)
    track = MidiTrack()
    mid.tracks.append(track)
    track.append(MetaMessage("track_name", name=name, time=0))
    track.append(
        MetaMessage(
            "time_signature",
            numerator=numerator,
            denominator=denominator,
            clocks_per_click=24,
            notated_32nd_notes_per_beat=8,
            time=0,
        )
    )
    track.append(MetaMessage("set_tempo", tempo=tempo, time=0))

    events: list[tuple[int, int, Message]] = []
    for note in notes:
        start = int(round(note.onset * ticks_per_beat))
        end = int(round(note.offset * ticks_per_beat))
        if end <= start:
            end = start + max(1, ticks_per_beat // 16)
        events.append(
            (
                start,
                1,
                Message(
                    "note_on",
                    note=note.pitch,
                    velocity=note.velocity,
                    channel=note.channel,
                    time=0,
                ),
            )
        )
        events.append(
            (
                end,
                0,
                Message("note_off", note=note.pitch, velocity=0, channel=note.channel, time=0),
            )
        )

    events.sort(key=lambda item: (item[0], item[1]))
    now = 0
    for abs_tick, _kind, msg in events:
        msg.time = abs_tick - now
        track.append(msg)
        now = abs_tick
    track.append(MetaMessage("end_of_track", time=0))
    return mid


def write_midi(path: str | Path, notes: list[Note], **kwargs) -> Path:
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    notes_to_midi(notes, **kwargs).save(path)
    return path


def _held(pitches: list[int], duration: float = 1.0, start: float = 0.0, velocity: int = 80) -> list[Note]:
    notes = []
    t = start
    for pitch in pitches:
        notes.append(Note(pitch=pitch, onset=t, duration=duration, velocity=velocity))
        t += duration
    return notes


def symmetric_notes() -> list[Note]:
    """C-major palindrome, even quarters, repeated four times (AA form)."""
    phrase = [60, 62, 64, 65, 67, 69, 71, 69, 67, 65, 64, 62, 60]
    notes: list[Note] = []
    t = 0.0
    for _ in range(4):
        chunk = _held(phrase, duration=1.0, start=t)
        notes.extend(chunk)
        t = notes[-1].offset
    return notes


def asymmetric_notes() -> list[Note]:
    """Irregular pitches, IOIs, and no returning sections."""
    pitches = [60, 61, 48, 79, 54, 70, 63, 82, 45, 88, 50, 75, 90, 40, 81, 43, 76, 38, 85, 41]
    iois = [0.2, 1.7, 0.35, 2.5, 0.1, 0.9, 1.3, 0.4, 2.1, 0.15, 1.1, 0.8, 0.25, 1.9, 0.45, 0.7, 2.2, 0.3, 1.4]
    notes: list[Note] = []
    t = 0.0
    for i, pitch in enumerate(pitches):
        dur = iois[i] if i < len(iois) else 0.5
        notes.append(Note(pitch=pitch, onset=t, duration=max(dur * 0.9, 0.05), velocity=50 + (i * 7) % 60))
        t += dur
    return notes


def groove_then_break_notes() -> list[Note]:
    """Established C-major ostinato, then a through-composed tail.

    The first three phrases repeat; the last phrase is irregular. Contextual
    breaking should peak in the tail, not in the groove.
    """
    phrase = [60, 62, 64, 67, 64, 62, 60, 62]
    notes: list[Note] = []
    t = 0.0
    for _ in range(6):
        chunk = _held(phrase, duration=0.5, start=t)
        notes.extend(chunk)
        t = notes[-1].offset
    tail = asymmetric_notes()
    shift = t + 0.5
    for note in tail:
        notes.append(
            Note(
                pitch=note.pitch,
                onset=note.onset + shift,
                duration=note.duration,
                velocity=note.velocity,
                channel=note.channel,
            )
        )
    return notes


def write_sample_dir(directory: str | Path) -> dict[str, Path]:
    directory = Path(directory)
    return {
        "symmetric": write_midi(directory / "symmetric.mid", symmetric_notes(), name="symmetric"),
        "asymmetric": write_midi(directory / "asymmetric.mid", asymmetric_notes(), name="asymmetric"),
    }


FAKE_MSD_A = "TRAAA0000000000001"
FAKE_MSD_B = "TRBBB0000000000002"
FAKE_MD5_A = "a" * 32
FAKE_MD5_B = "b" * 32
FAKE_MD5_CORRUPT = "c" * 32


def write_lmd_matched_fixture(directory: str | Path) -> dict[str, Path | str]:
    """Tiny LMD-matched (+ optional LMD-full) tree for tests, not the real dataset."""
    import json

    from midi_symmetry.lmd import msd_id_to_matched_subpath

    root = Path(directory)
    matched = root / "lmd_matched"
    path_a = matched / msd_id_to_matched_subpath(FAKE_MSD_A) / f"{FAKE_MD5_A}.mid"
    path_b = matched / msd_id_to_matched_subpath(FAKE_MSD_B) / f"{FAKE_MD5_B}.mid"
    write_midi(path_a, symmetric_notes(), name="symmetric")
    write_midi(path_b, asymmetric_notes(), name="asymmetric")
    corrupt = matched / msd_id_to_matched_subpath(FAKE_MSD_A) / f"{FAKE_MD5_CORRUPT}.mid"
    corrupt.write_bytes(b"this is not a midi file")
    full = root / "lmd_full" / FAKE_MD5_A[0] / f"{FAKE_MD5_A}.mid"
    write_midi(full, symmetric_notes(), name="full-symmetric")
    scores_path = root / "match_scores.json"
    scores_path.write_text(
        json.dumps(
            {
                FAKE_MSD_A: {FAKE_MD5_A: 0.91, FAKE_MD5_CORRUPT: 0.11},
                FAKE_MSD_B: {FAKE_MD5_B: 0.77},
            }
        )
    )
    return {
        "root": root,
        "matched": matched,
        "full": full.parent.parent,
        "match_scores": scores_path,
        "midi_a": path_a,
        "midi_b": path_b,
        "corrupt": corrupt,
        "full_midi": full,
        "msd_a": FAKE_MSD_A,
        "msd_b": FAKE_MSD_B,
        "md5_a": FAKE_MD5_A,
        "md5_b": FAKE_MD5_B,
    }
