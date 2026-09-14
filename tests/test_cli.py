import json
from pathlib import Path

from midi_symmetry.cli import main
from midi_symmetry.fixtures import write_midi, write_sample_dir, symmetric_notes


def test_cli_prints_three_scores(tmp_path: Path, capsys):
    path = write_midi(tmp_path / "sym.mid", symmetric_notes())
    assert main([str(path)]) == 0
    out = capsys.readouterr().out
    assert "Pitch" in out
    assert "Rhythm" in out
    assert "Form" in out


def test_cli_json_and_output_file(tmp_path: Path, capsys):
    path = write_midi(tmp_path / "sym.mid", symmetric_notes())
    out_file = tmp_path / "scores.json"
    assert main([str(path), "--json", "-o", str(out_file)]) == 0
    printed = json.loads(capsys.readouterr().out)
    assert {"pitch", "rhythm", "form"} <= printed.keys()
    saved = json.loads(out_file.read_text())
    assert saved["pitch"] == printed["pitch"]


def test_cli_write_samples(tmp_path: Path, capsys):
    target = tmp_path / "samples"
    assert main(["--write-samples", str(target)]) == 0
    assert (target / "symmetric.mid").is_file()
    assert (target / "asymmetric.mid").is_file()
    out = capsys.readouterr().out
    assert "symmetric" in out


def test_cli_demo(tmp_path: Path, capsys, monkeypatch):
    monkeypatch.chdir(tmp_path)
    # Ensure demo can generate samples if package data is missing in editable src.
    write_sample_dir(tmp_path / "packaged")
    assert main(["--demo"]) == 0
    out = capsys.readouterr().out
    assert "Pitch" in out
    assert "Rhythm" in out
    assert "Form" in out


def test_cli_missing_file_returns_error(tmp_path: Path):
    assert main([str(tmp_path / "nope.mid")]) == 1
