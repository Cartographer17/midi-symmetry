import json
from pathlib import Path

from midi_symmetry.analyze import ALL_METRIC_KEYS
from midi_symmetry.cli import main
from midi_symmetry.fixtures import write_midi, write_sample_dir, symmetric_notes

TITLES = [
    "Rhythmic rotational symmetry",
    "Rhythmic reflection symmetry",
    "Pitch-class transposition (distributional) [alias]",
    "Pitch-class inversion (distributional) [alias]",
    "Temporal / phrase reflection symmetry",
    "Repetition / self-similarity",
    "Overall rhythmic symmetry",
    "Overall pitch symmetry",
    "Rhythmic symmetry breaking",
    "Pitch symmetry breaking",
    "Combined rhythm-and-pitch symmetry breaking",
    "Average symmetry-breaking strength",
    "Maximum symmetry-breaking strength",
    "Variance of symmetry-breaking strength",
    "Number of major symmetry-breaking events",
]


def test_cli_prints_all_fifteen_scores(tmp_path: Path, capsys):
    path = write_midi(tmp_path / "sym.mid", symmetric_notes())
    assert main([str(path)]) == 0
    out = capsys.readouterr().out
    for i, title in enumerate(TITLES, start=1):
        assert f"{i:2d}. {title}" in out or f"{i}. {title}" in out
        assert title in out


def test_cli_json_and_output_file(tmp_path: Path, capsys):
    path = write_midi(tmp_path / "sym.mid", symmetric_notes())
    out_file = tmp_path / "scores.json"
    assert main([str(path), "--json", "-o", str(out_file)]) == 0
    printed = json.loads(capsys.readouterr().out)
    assert set(printed["scores"]) == set(ALL_METRIC_KEYS)
    assert printed["schema_version"] == "0.8.0"
    assert "pitch_class_transposition_distribution_similarity" in printed["canonical_pitch"]
    assert "melodic_transposition_symmetry" in printed["sequential_pitch"]
    saved = json.loads(out_file.read_text())
    assert saved["scores"]["overall_pitch_symmetry"] == printed["scores"]["overall_pitch_symmetry"]
    assert "deprecated_aliases" in printed


def test_cli_write_samples(tmp_path: Path, capsys):
    target = tmp_path / "samples"
    assert main(["--write-samples", str(target)]) == 0
    assert (target / "symmetric.mid").is_file()
    assert (target / "asymmetric.mid").is_file()
    out = capsys.readouterr().out
    assert "symmetric" in out


def test_cli_demo(tmp_path: Path, capsys, monkeypatch):
    monkeypatch.chdir(tmp_path)
    write_sample_dir(tmp_path / "packaged")
    assert main(["--demo"]) == 0
    out = capsys.readouterr().out
    assert "Rhythmic rotational symmetry" in out
    assert "Number of major symmetry-breaking events" in out
    assert "Melodic transposition symmetry" in out


def test_cli_missing_file_returns_error(tmp_path: Path):
    assert main([str(tmp_path / "nope.mid")]) == 1
