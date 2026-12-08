import csv
import hashlib
import json
import shutil
import sys
import wave
from pathlib import Path
from zipfile import ZipFile

import pytest

from midi_symmetry.transcription.batch import transcription_batch_main


def test_batch_maps_models_to_one_recording_and_keeps_individual_failures(tmp_path, monkeypatch, capsys):
    if not shutil.which("ffmpeg"):
        pytest.skip("ffmpeg is required to exercise the audio decoder")
    midi = Path(__file__).resolve().parents[1] / "samples" / "symmetric.mid"
    runner = '''
import json
from pathlib import Path
import shutil
import sys

method = Path(sys.argv[0]).name
if sys.argv[1] == "--describe":
    print(json.dumps(dict(method=method, version="test runner", model_id=method + "-fixture")))
else:
    assert sys.argv[1] == "--batch"
    jobs = json.loads(Path(sys.argv[2]).read_text())
    assert len(jobs) == 1
    shutil.copyfile(SAMPLE_MIDI, jobs[0]["output"])
'''
    for method in ("mt3", "onsets_and_frames"):
        executable = tmp_path / method
        executable.write_text(f"#!{sys.executable}\nSAMPLE_MIDI = {str(midi)!r}\n{runner}")
        executable.chmod(0o755)
        monkeypatch.setenv(f"MIDI_SYMMETRY_{method.upper()}_RUNNER", str(executable))

    assert transcription_batch_main(["--capabilities"]) == 0
    assert json.loads(capsys.readouterr().out)["models"] == ["mt3", "onsets_and_frames"]

    recording = tmp_path / "recording.wav"
    with wave.open(str(recording), "wb") as wav:
        wav.setparams((1, 2, 16_000, 0, "NONE", "not compressed"))
        wav.writeframes(b"\0" * 32_000)
    invalid = tmp_path / "invalid.wav"
    invalid.write_text("This file is not audio.")
    jobs = tmp_path / "jobs.csv"
    with jobs.open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["path", "source_id", "display_name", "timing_source", "result_origin"])
        writer.writerow([recording, "recording", "Song.wav", "supplied", "cached"])
        writer.writerow([invalid, "invalid", "Invalid.wav", "", ""])
    result = tmp_path / "result"
    archive = tmp_path / "collection.zip"
    assert transcription_batch_main([
        "--jobs", str(jobs), "--out-dir", str(result), "--models", "mt3,onsets_and_frames", "--zip", str(archive),
        "--n-windows", "5", "--active-min", "0.8", "--melodic-confidence-min", "0.75", "--rhythm-bins", "48",
    ]) == 0
    manifest = json.loads((result / "collection_manifest.json").read_text())
    assert (manifest["n_ok"], manifest["n_error"]) == (2, 2)
    ready = [row for row in manifest["items"] if row["status"] == "ok"]
    assert {row["transcription_method"] for row in ready} == {"mt3", "onsets_and_frames"}
    assert len({row["item_id"] for row in ready}) == 2
    assert {row["source_id"] for row in ready} == {"recording"}
    assert {row["input_sha256"] for row in ready} == {hashlib.sha256(recording.read_bytes()).hexdigest()}
    assert {row["display_name"] for row in ready} == {"Song.wav"}
    assert {row["result_origin"] for row in ready} == {"newly_processed"}
    assert {row["timing_source"] for row in ready} == {"assumed-default"}
    for row in ready:
        analysis = row["analyzer_settings"]
        assert (analysis["n_windows"], analysis["window_mode"], analysis["window_beats"]) == (5, "equal_count", None)
        assert analysis["rhythm_bins"] == 48
        assert analysis["thresholds"]["ACTIVE_MIN"] == 0.8
        assert analysis["thresholds"]["MELODIC_CONFIDENCE_MIN"] == 0.75
    with ZipFile(archive) as bundle:
        paths = bundle.namelist()
        assert not any(path.endswith(".wav") for path in paths)
        assert sum(path.endswith("transcribed.mid") for path in paths) == 2
    assert all("audio could not be decoded" in row["error"] for row in manifest["items"] if row["status"] == "error")


def test_unconfigured_batch_does_not_offer_models(monkeypatch, capsys):
    monkeypatch.delenv("MIDI_SYMMETRY_MT3_RUNNER", raising=False)
    monkeypatch.delenv("MIDI_SYMMETRY_ONSETS_AND_FRAMES_RUNNER", raising=False)
    assert transcription_batch_main(["--capabilities"]) == 0
    assert json.loads(capsys.readouterr().out)["models"] == []
