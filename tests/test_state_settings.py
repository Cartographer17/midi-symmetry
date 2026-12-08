import csv
import json
from pathlib import Path

import pytest

from midi_symmetry.cli import main
from midi_symmetry.notes import Note, parse_midi
from midi_symmetry.state_export import export_one_midi
from midi_symmetry.symmetry_state import _soft_actives, analyze_state_series


SAMPLE = Path(__file__).resolve().parents[1] / "samples" / "symmetric.mid"


def test_fixed_beat_windows_anchor_to_first_note_and_clip_the_remainder():
    notes = [Note(60, 1.25, 0.5), Note(64, 1.75, 0.5), Note(67, 3.25, 0.5), Note(65, 5.5, 0.5)]
    states, transitions = analyze_state_series(notes, window_beats=2)
    boundaries = [(1.25, 3.25), (3.25, 5.25), (5.25, 6.0)]
    for rows in (states, transitions):
        assert [(row["start_time"], row["end_time"]) for row in rows] == boundaries
    assert [row["n_windows"] for row in states] == [3, 3, 3]
    assert [row["n_notes"] for row in states] == [2, 1, 1]
    single, _ = analyze_state_series(notes, window_beats=16)
    assert [(row["start_time"], row["end_time"]) for row in single] == [(1.25, 6.0)]
    with pytest.raises(ValueError, match="more than 128 windows"):
        analyze_state_series(notes, window_beats=0.01)


def test_custom_activation_preserves_raw_fits_and_breaking():
    notes = parse_midi(SAMPLE).notes
    default, _ = analyze_state_series(notes)
    strict, strict_transitions = analyze_state_series(notes, active_min=0.95)
    assert "transposition" in default[2]["transform_actives"].split(",")
    assert "transposition" not in strict[2]["transform_actives"].split(",")
    assert "transposition" not in strict_transitions[2]["continuation_current_groups"].split(",")
    for previous, revised in zip(default, strict):
        for key in previous:
            if key.startswith(("S_", "C_", "D_", "B_")) or "support" in key:
                assert previous[key] == revised[key]
    assert _soft_actives({"rotation": 0.80, "reflection": 0.74}, active_min=0.80)[2:] == (False, "")
    assert _soft_actives({"rotation": 0.80, "reflection": 0.76}, active_min=0.80)[2:] == (True, "reflection")


def test_melodic_confidence_changes_support_only():
    pitches = (60, 60, 62, 62, 62, 62, 64, 70)
    notes = [Note(pitch, i, 1.0) for i, pitch in enumerate(pitches)]
    default, _ = analyze_state_series(notes, n_windows=2)
    strict, _ = analyze_state_series(notes, n_windows=2, melodic_confidence_min=0.8)
    a, b = default[1], strict[1]
    assert a["transposition_support_alignment_confidence"] == b["transposition_support_alignment_confidence"] == 0.75
    assert a["transposition_melodic_support_eligible"]
    assert not b["transposition_melodic_support_eligible"]
    assert not a["transposition_chroma_support_eligible"]
    assert not b["transposition_support_eligible"]
    assert a["transposition_activation_source"] == "melody"
    assert b["transposition_activation_source"] == "none"
    for key in ("S_transposition", "C_transposition", "D_transposition", "B_transposition"):
        assert a[key] == b[key]


def test_rhythm_bins_change_real_local_support():
    notes = [Note(60, 0, 0.08), Note(64, 0.1, 0.08), Note(67, 0.2, 0.08), Note(60, 2, 0.1)]
    usual, _ = analyze_state_series(notes, n_windows=2, rhythm_bins=16)
    finer, _ = analyze_state_series(notes, n_windows=2, rhythm_bins=48)
    assert usual[0]["n_occupied_beat_classes"] == 1
    assert finer[0]["n_occupied_beat_classes"] == 3
    assert not usual[0]["rotation_support_eligible"]
    assert finer[0]["rotation_support_eligible"]
    assert usual[0]["S_pc_transposition_distribution"] == finer[0]["S_pc_transposition_distribution"]


def test_state_export_records_settings_without_changing_song_summary(tmp_path):
    original = export_one_midi(SAMPLE, tmp_path / "default")
    assert original["manifest"]["n_windows"] == 8
    assert original["manifest"]["window_mode"] == "equal_count"
    assert original["manifest"]["rhythm_bins"] == 16
    assert original["manifest"]["thresholds"]["MELODIC_CONFIDENCE_MIN"] == 0.50

    output = tmp_path / "configured"
    assert main([
        "state-export", str(SAMPLE), "--out-dir", str(output), "--window-beats", "6",
        "--active-min", "0.9", "--melodic-confidence-min", "0.75", "--rhythm-bins", "48",
    ]) == 0
    manifest = json.loads((output / "manifest.json").read_text())
    assert manifest["window_mode"] == "fixed_beats"
    assert manifest["window_beats"] == 6
    assert manifest["rhythm_bins"] == 48
    assert manifest["thresholds"]["ACTIVE_MIN"] == 0.9
    assert manifest["thresholds"]["MELODIC_CONFIDENCE_MIN"] == 0.75
    with (output / "states.csv").open(newline="") as handle:
        rows = list(csv.DictReader(handle))
    assert manifest["n_windows"] == manifest["state_series_n_windows"] == len(rows)
    assert (output / "song.csv").read_bytes() == (tmp_path / "default" / "song.csv").read_bytes()


@pytest.mark.parametrize("flags", [
    ["--n-windows", "8", "--window-beats", "4"],
    ["--n-windows", "129"],
    ["--window-beats", "nan"],
    ["--active-min", "1.01"],
    ["--melodic-confidence-min", "-0.1"],
    ["--rhythm-bins", "17"],
])
def test_cli_rejects_invalid_settings_before_export(tmp_path, flags):
    output = tmp_path / "invalid"
    with pytest.raises(SystemExit) as error:
        main(["state-export", str(SAMPLE), "--out-dir", str(output), *flags])
    assert error.value.code == 2
    assert not output.exists()
