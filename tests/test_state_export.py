"""Single-file state export. Calls the existing analyzers; does not retune them."""

from __future__ import annotations

import csv
import json
import re
from pathlib import Path

import pytest

from midi_symmetry.analyze import ALL_METRIC_KEYS, analyze_notes
from midi_symmetry.cli import main
from midi_symmetry.extract import CONTROL_FIELDS
from midi_symmetry.fixtures import write_midi
from midi_symmetry.notes import Note, parse_midi
from midi_symmetry.state_export import (
    STATE_N_WINDOWS,
    StateExportError,
    export_one_midi,
    is_protected_output,
    safe_song_id,
)
from midi_symmetry.symmetry_state import analyze_state_series
from midi_symmetry.thresholds import ACTIVE_MIN

ROOT = Path(__file__).resolve().parents[1]
BUNDLED = ROOT / "samples" / "symmetric.mid"


def _canon(value):
    if isinstance(value, bool):
        return value
    if value is None or value == "":
        return None
    if isinstance(value, str):
        if value == "True":
            return True
        if value == "False":
            return False
        try:
            number = float(value)
        except ValueError:
            return value
        if re.fullmatch(r"-?\d+", value):
            return int(value)
        return number
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        return value
    return value


def _same(left, right) -> bool:
    a = _canon(left)
    b = _canon(right)
    if isinstance(a, bool) or isinstance(b, bool):
        return a == b
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return float(a) == float(b)
    return a == b


def _read_csv(path: Path) -> list[dict[str, str]]:
    with path.open(newline="") as handle:
        return list(csv.DictReader(handle))


def test_safe_song_id_strips_shell_and_path_characters():
    assert safe_song_id("../../etc/passwd.mid") == "passwd"
    assert safe_song_id("my file (1).midi") == "my_file_1"
    assert safe_song_id("9lives.mid").startswith("s_")
    assert safe_song_id("") == "upload"


def test_refuses_committed_corpus_directories():
    assert is_protected_output(ROOT / "analysis" / "features")
    assert is_protected_output(ROOT / "shiny" / "data" / "validation")
    assert not is_protected_output(ROOT / "tmp_export_out")


def test_state_export_matches_direct_analyzers(tmp_path: Path, monkeypatch):
    calls = {"n": 0}
    real = parse_midi

    def wrapped(source):
        calls["n"] += 1
        return real(source)

    monkeypatch.setattr("midi_symmetry.state_export.parse_midi", wrapped)
    out = tmp_path / "out"
    result = export_one_midi(BUNDLED, out, display_name="symmetric.mid")
    assert calls["n"] == 1

    performance = real(BUNDLED)
    song_id = result["manifest"]["song_id"]
    states, transitions = analyze_state_series(
        performance.notes,
        beats_per_bar=performance.beats_per_bar,
        n_windows=STATE_N_WINDOWS,
        song_id=song_id,
    )
    assert result["states"] == states
    assert result["transitions"] == transitions
    assert len(states) == 8
    assert len(transitions) == 8

    scores = analyze_notes(
        performance.notes,
        beats_per_bar=performance.beats_per_bar,
        extra={
            "time_signature": f"{performance.numerator}/{performance.denominator}",
            "ticks_per_beat": performance.ticks_per_beat,
            "tempo_bpm": performance.tempo_bpm,
            "tempo_us_per_beat": performance.tempo_us_per_beat,
        },
    )
    for key in ALL_METRIC_KEYS:
        assert result["song"][key] == getattr(scores, key)
    for key in CONTROL_FIELDS:
        assert result["song"][key] == scores.details["controls"][key]
    assert result["song"]["pitch_transpositional_symmetry"] == scores.pitch_transpositional_symmetry
    assert "S_transposition" not in result["song"]

    song_csv = _read_csv(out / "song.csv")
    state_csv = _read_csv(out / "states.csv")
    trans_csv = _read_csv(out / "transitions.csv")
    assert len(song_csv) == 1
    assert len(state_csv) == len(states)
    assert len(trans_csv) == len(transitions)
    for key in list(ALL_METRIC_KEYS) + list(CONTROL_FIELDS):
        assert _same(song_csv[0][key], result["song"][key])
    for exported, direct in zip(state_csv, states):
        assert set(direct) <= set(exported)
        for key, value in direct.items():
            assert _same(exported[key], value), key
        for key in set(exported) - set(direct):
            assert exported[key] in ("", None)
    for exported, direct in zip(trans_csv, transitions):
        assert set(direct) <= set(exported)
        for key, value in direct.items():
            assert _same(exported[key], value), key
        for key in set(exported) - set(direct):
            assert exported[key] in ("", None)

    manifest = json.loads((out / "manifest.json").read_text())
    assert manifest["input_filename"] == "symmetric.mid"
    assert manifest["n_windows"] == 8
    assert manifest["beats_per_bar"] == performance.beats_per_bar
    assert manifest["time_signature"] == f"{performance.numerator}/{performance.denominator}"
    assert manifest["n_notes"] == len(performance.notes)
    assert manifest["schema_version"] == "0.8.0"
    assert manifest["package_version"] == "0.8.0"
    assert manifest["thresholds"]["ACTIVE_MIN"] == 0.70
    assert "were not fitted" in manifest["thresholds_note"]
    assert "S_transposition" in manifest["pitch_name_note"]
    assert "pitch_transpositional_symmetry" in manifest["pitch_name_note"]


def test_cli_state_export_on_bundled_midi(tmp_path: Path, capsys):
    out = tmp_path / "cli-out"
    assert main(["state-export", str(BUNDLED), "--out-dir", str(out), "--display-name", "My Song.mid"]) == 0
    err = capsys.readouterr().err
    assert "Traceback" not in err
    manifest = json.loads((out / "manifest.json").read_text())
    assert manifest["input_filename"] == "My Song.mid"
    assert manifest["song_id"] == "My_Song"
    assert (out / "song.csv").is_file()
    assert (out / "states.csv").is_file()
    assert (out / "transitions.csv").is_file()


def test_corrupt_midi_is_a_controlled_failure(tmp_path: Path, capsys):
    bad = tmp_path / "corrupt.mid"
    bad.write_bytes(b"this is not a midi file")
    out = tmp_path / "out"
    assert main(["state-export", str(bad), "--out-dir", str(out)]) == 1
    captured = capsys.readouterr()
    assert captured.err.startswith("error:")
    assert "Traceback" not in captured.err
    assert not (out / "song.csv").exists()
    assert not (out / "states.csv").exists()


def test_too_few_notes_is_a_controlled_failure(tmp_path: Path, capsys):
    path = write_midi(tmp_path / "one.mid", [Note(pitch=60, onset=0.0, duration=1.0)])
    out = tmp_path / "out"
    assert main(["state-export", str(path), "--out-dir", str(out)]) == 1
    err = capsys.readouterr().err
    assert "enough notes" in err
    assert "Traceback" not in err
    assert not (out / "song.csv").exists()


def test_protected_output_is_refused(tmp_path: Path):
    with pytest.raises(StateExportError, match="analysis/"):
        export_one_midi(BUNDLED, ROOT / "analysis" / "features")
    assert not (ROOT / "analysis" / "features" / "song.csv").exists()
    header = (ROOT / "analysis" / "features" / "songs.csv").read_text(encoding="utf-8").splitlines()[0]
    assert header.startswith("song_id,")


def test_thresholds_are_not_reassigned_by_the_export_wrapper():
    assert ACTIVE_MIN == 0.70
    source = (ROOT / "src" / "midi_symmetry" / "state_export.py").read_text(encoding="utf-8")
    assert re.search(r"^\s*ACTIVE_MIN\s*=", source, re.M) is None
    assert "STATE_N_WINDOWS = 8" in source
