"""Beat positions come from ticks. Tempo metadata alone does not move them."""

from pathlib import Path

import mido
import pytest

from midi_symmetry.fixtures import write_midi
from midi_symmetry.notes import Note, parse_midi
from midi_symmetry.timing import (
    classify_timing_source,
    has_single_tempo,
    match_window_boundaries,
    note_times_seconds,
    rewrite_midi_preserving_seconds,
)


def _scale() -> list[Note]:
    return [Note(60, 0.0, 1.0), Note(64, 1.0, 1.0), Note(67, 2.0, 1.0)]


def _starts(path: Path) -> list[float]:
    return [row["start_seconds"] for row in note_times_seconds(parse_midi(path))]


def test_changing_only_tempo_metadata_keeps_beat_positions(tmp_path: Path):
    src = tmp_path / "original.mid"
    write_midi(src, _scale(), tempo=600_000)  # 100 BPM; a beat is 0.6 seconds
    original = parse_midi(src)
    original_beats = [note.onset for note in original.notes]
    original_seconds = _starts(src)
    assert original_seconds == pytest.approx([0.0, 0.6, 1.2])

    mid = mido.MidiFile(str(src))
    for track in mid.tracks:
        for msg in track:
            if msg.type == "set_tempo":
                msg.tempo = 1_000_000  # 60 BPM, ticks unchanged
    tempo_only = tmp_path / "tempo_only.mid"
    mid.save(tempo_only)

    reread = parse_midi(tempo_only)
    assert [note.onset for note in reread.notes] == pytest.approx(original_beats)
    assert _starts(tempo_only) == pytest.approx([0.0, 1.0, 2.0])

    rewritten = tmp_path / "rewritten.mid"
    rewrite_midi_preserving_seconds(src, rewritten, tempo_bpm=60)
    assert _starts(rewritten) == pytest.approx(original_seconds)
    rewritten_beats = [note.onset for note in parse_midi(rewritten).notes]
    assert rewritten_beats == pytest.approx([0.0, 0.6, 1.2])
    assert rewritten_beats[1] != pytest.approx(original_beats[1])
    assert parse_midi(rewritten).tempo_bpm == pytest.approx(60.0)


def test_more_than_one_tempo_is_not_a_single_tempo(tmp_path: Path):
    src = tmp_path / "one.mid"
    write_midi(src, _scale(), tempo=500_000)
    assert has_single_tempo(src) is True
    mid = mido.MidiFile(str(src))
    for track in mid.tracks:
        track.append(mido.MetaMessage("set_tempo", tempo=400_000, time=1))
    changed = tmp_path / "two.mid"
    mid.save(changed)
    assert has_single_tempo(changed) is False
    assert has_single_tempo(tmp_path / "missing.mid") is False


def test_missing_tempo_or_meter_is_assumed_default(tmp_path: Path):
    src = tmp_path / "supplied.mid"
    write_midi(src, _scale()[:2])
    assert classify_timing_source(src) == "supplied"

    mid = mido.MidiFile(str(src))
    for track in mid.tracks:
        track[:] = [msg for msg in track if msg.type not in {"set_tempo", "time_signature"}]
    bare = tmp_path / "bare.mid"
    mid.save(bare)
    assert classify_timing_source(bare) == "assumed-default"


def test_window_match_uses_seconds_not_window_index():
    shifted = match_window_boundaries(
        [
            {"window_index": 0, "start_time": 0, "end_time": 1},
            {"window_index": 1, "start_time": 1, "end_time": 2},
        ],
        [
            {"window_index": 0, "start_time": 5, "end_time": 6},
            {"window_index": 1, "start_time": 6, "end_time": 7},
        ],
        seconds_per_beat_a=0.5,
        seconds_per_beat_b=0.5,
    )
    assert shifted["matches"] == []
    assert shifted["unmatched_a"] == [0, 1]

    aligned = match_window_boundaries(
        [{"window_index": 0, "start_time": 0, "end_time": 1}],
        [{"window_index": 3, "start_time": 0, "end_time": 2}],
        seconds_per_beat_a=0.5,
        seconds_per_beat_b=0.25,
    )
    assert len(aligned["matches"]) == 1
    pair = aligned["matches"][0]
    assert pair["window_a"] == 0
    assert pair["window_b"] == 3
    assert pair["same_index"] is False
    assert pair["start_seconds"] == pytest.approx(0.0)
    assert pair["end_seconds"] == pytest.approx(0.5)
    assert "not a claim that eight is optimal" in aligned["note"]
