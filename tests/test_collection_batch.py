"""Per-item collection export. One failure leaves the other items in place."""

import csv
import json
from pathlib import Path

import pytest

from midi_symmetry.collection import (
    load_jobs_csv,
    make_item_id,
    open_basic_pitch,
    pack_collection_zip,
    process_collection,
)
from midi_symmetry.fixtures import write_midi
from midi_symmetry.notes import Note
from midi_symmetry.transcription.basic_pitch import BasicPitchSession


def _melody() -> list[Note]:
    return [Note(60 + step, float(step), 0.5, 90) for step in range(6)]


class FakeRunner:
    method = "basic_pitch"
    version = "test-runner"
    model_id = "fake-checkpoint"
    decoding = {"onset_threshold": 0.5, "frame_threshold": 0.3}

    def __init__(self):
        self.calls = 0

    def predict(self, audio_path):
        self.calls += 1
        dest = Path(audio_path).with_suffix(".predicted.mid")
        write_midi(dest, _melody())
        return {"midi_path": dest}


def _write_jobs(path: Path, rows: list[dict]) -> None:
    fields = sorted({key for row in rows for key in row})
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


def test_batch_keeps_successes_and_does_not_concatenate_song_csv(tmp_path: Path):
    good = tmp_path / "good.mid"
    saved = tmp_path / "saved_mt3.mid"
    bad = tmp_path / "broken.mid"
    missing = tmp_path / "missing.mid"
    audio_a = tmp_path / "take.wav"
    audio_b = tmp_path / "take_again.wav"
    write_midi(good, _melody())
    write_midi(saved, _melody())
    bad.write_bytes(b"this is not a midi file")
    audio_a.write_bytes(b"RIFFnot-really-audio")
    audio_b.write_bytes(b"RIFFnot-really-audio")

    jobs_path = tmp_path / "jobs.csv"
    _write_jobs(
        jobs_path,
        [
            {
                "path": good.name,
                "source_id": "recording-alpha",
                "kind": "midi",
                "group": "Session",
                "result_origin": "newly_processed",
            },
            {
                "path": saved.name,
                "source_id": "recording-alpha",
                "kind": "saved_midi",
                "transcription_method": "mt3",
                "transcription_version": "cached-mt3",
                "model_id": "mt3-example",
                "result_origin": "cached",
                "attribution": "Saved MT3 MIDI. Example attribution stays with the item.",
                "group": "Session",
            },
            {
                "path": "oaf.mid",
                "source_id": "recording-beta",
                "kind": "saved_midi",
                "transcription_method": "onsets_and_frames",
                "result_origin": "imported",
                "attribution": "Saved Onsets and Frames MIDI.",
            },
            {
                "path": bad.name,
                "source_id": "recording-bad",
                "kind": "midi",
            },
            {
                "path": missing.name,
                "source_id": "recording-missing",
                "kind": "midi",
            },
            {
                "path": audio_a.name,
                "source_id": "recording-audio",
                "kind": "audio",
                "result_origin": "newly_processed",
            },
            {
                "path": audio_b.name,
                "source_id": "recording-audio",
                "kind": "audio",
                "transcription_method": "basic_pitch",
                "result_origin": "newly_processed",
            },
        ],
    )
    # The Onsets and Frames row points at a real file written under that name.
    write_midi(tmp_path / "oaf.mid", _melody())

    jobs = load_jobs_csv(jobs_path)
    runner = FakeRunner()
    out = tmp_path / "collection"
    result = process_collection(jobs, out, transcriber=runner)

    assert runner.calls == 2
    assert result.n_ok == 5
    assert result.n_error == 2
    assert not (out / "song.csv").exists()
    manifest = json.loads((out / "collection_manifest.json").read_text())
    assert manifest["concatenated_song_csv"] is False
    by_source: dict[str, list[dict]] = {}
    for item in manifest["items"]:
        by_source.setdefault(item["source_id"], []).append(item)
        item_dir = out / item["directory"]
        assert item_dir.is_dir()
        if item["status"] == "ok":
            with (item_dir / "song.csv").open(newline="") as handle:
                rows = list(csv.DictReader(handle))
            assert len(rows) == 1
            assert rows[0]["song_id"] == item["item_id"]
            provenance = json.loads((item_dir / "provenance.json").read_text())
            assert provenance["source_id"] == item["source_id"]
            assert provenance["item_id"] == item["item_id"]
            assert provenance["input_sha256"]
            assert provenance["analyzer_version"]
            assert provenance["analyzer_settings"]["n_windows"] == 8
        else:
            assert not (item_dir / "song.csv").exists()
            assert item["error"]

    alpha = by_source["recording-alpha"]
    assert len(alpha) == 2
    assert len({item["item_id"] for item in alpha}) == 2
    methods = {item["transcription_method"] for item in alpha}
    assert methods == {None, "mt3"}
    cached = next(item for item in alpha if item["transcription_method"] == "mt3")
    assert cached["result_origin"] == "cached"
    assert "MT3" in cached["attribution"]
    assert cached["timing_source"] == "assumed-default"
    supplied = next(item for item in alpha if item["transcription_method"] is None)
    assert supplied["timing_source"] == "supplied"
    assert supplied["result_origin"] == "newly_processed"
    assert supplied["velocity_policy"] == "midi_velocity"

    oaf = by_source["recording-beta"][0]
    assert oaf["status"] == "ok"
    assert oaf["transcription_method"] == "onsets_and_frames"
    assert oaf["result_origin"] == "imported"
    assert oaf["group"] is None

    audio_items = by_source["recording-audio"]
    assert len(audio_items) == 2
    assert {item["status"] for item in audio_items} == {"ok"}
    assert {item["source_id"] for item in audio_items} == {"recording-audio"}
    assert len({item["item_id"] for item in audio_items}) == 2
    assert all(item["input_kind"] == "audio_transcription" for item in audio_items)
    assert all(item["timing_source"] == "assumed-default" for item in audio_items)
    assert all(item["model_id"] == "fake-checkpoint" for item in audio_items)
    assert all(item["velocity_policy"] == "transcription_amplitude_as_midi_velocity" for item in audio_items)

    # Stable: the same inputs produce the same item id.
    rerun = process_collection(jobs[:1], tmp_path / "again", transcriber=runner)
    assert rerun.manifest["items"][0]["item_id"] == manifest["items"][0]["item_id"]

    zip_path = pack_collection_zip(out, tmp_path / "collection.zip")
    import zipfile

    with zipfile.ZipFile(zip_path) as archive:
        names = set(archive.namelist())
    assert "collection_manifest.json" in names
    assert any(name.endswith("/song.csv") for name in names)
    assert "song.csv" not in names


def test_item_id_keeps_source_identity_separate():
    left = make_item_id("rec", None, "abc")
    right = make_item_id("rec", "mt3", "abc")
    assert left != right
    assert make_item_id("rec", "mt3", "abc") == right


def test_long_source_labels_keep_a_unique_hash_suffix():
    shared = "recording-" + ("a" * 300)
    first = make_item_id(shared + "one", "basic_pitch", "same-bytes")
    second = make_item_id(shared + "two", "basic_pitch", "same-bytes")
    assert len(first) <= 80
    assert len(second) <= 80
    assert first != second
    assert first[-13] == "_" and second[-13] == "_"
    assert first[-12:] != second[-12:]


def test_new_transcription_keeps_the_runner_labels(tmp_path: Path):
    audio = tmp_path / "clip.wav"
    audio.write_bytes(b"RIFFnot-audio")
    jobs_path = tmp_path / "jobs.csv"
    _write_jobs(
        jobs_path,
        [
            {
                "path": audio.name,
                "source_id": "rec",
                "kind": "audio",
                "transcription_method": "mt3",
                "transcription_version": "jobs-csv-version",
                "model_id": "jobs-csv-model",
                "decoding_json": '{"onset_threshold": 0.1}',
            }
        ],
    )
    result = process_collection(load_jobs_csv(jobs_path), tmp_path / "out", transcriber=FakeRunner())
    item = result.manifest["items"][0]
    assert item["status"] == "ok"
    assert item["transcription_method"] == "basic_pitch"
    assert item["transcription_version"] == "test-runner"
    assert item["model_id"] == "fake-checkpoint"
    assert item["decoding"]["onset_threshold"] == 0.5
    assert "ignored" in item["label_note"]
    assert "mt3" not in item["item_id"] or "basic_pitch" in item["item_id"]


def test_tempo_change_is_not_alignment_eligible(tmp_path: Path):
    import mido

    src = tmp_path / "changing.mid"
    write_midi(src, _melody(), tempo=500_000)
    mid = mido.MidiFile(str(src))
    for track in mid.tracks:
        track.append(mido.MetaMessage("set_tempo", tempo=400_000, time=1))
    changed = tmp_path / "two-tempos.mid"
    mid.save(changed)
    jobs_path = tmp_path / "jobs.csv"
    _write_jobs(jobs_path, [{"path": changed.name, "source_id": "piece", "kind": "midi"}])
    result = process_collection(load_jobs_csv(jobs_path), tmp_path / "out")
    item = result.manifest["items"][0]
    assert item["status"] == "ok"
    assert item["single_tempo"] is False
    assert item["alignment_eligible"] is False
    assert "not eligible" in item["alignment_note"]


def test_audio_without_runner_does_not_drop_midi(tmp_path: Path):
    midi = tmp_path / "ok.mid"
    write_midi(midi, _melody())
    audio = tmp_path / "clip.wav"
    audio.write_bytes(b"not audio")
    jobs_path = tmp_path / "jobs.csv"
    _write_jobs(
        jobs_path,
        [
            {"path": midi.name, "source_id": "m", "kind": "midi"},
            {"path": audio.name, "source_id": "a", "kind": "audio"},
        ],
    )
    result = process_collection(
        load_jobs_csv(jobs_path),
        tmp_path / "out",
        transcriber=None,
        transcriber_error="No runner configured.",
    )
    assert result.n_ok == 1
    assert result.n_error == 1
    failed = next(item for item in result.manifest["items"] if item["status"] != "ok")
    assert "No runner configured" in failed["error"]


def test_basic_pitch_session_requires_a_real_file(tmp_path: Path):
    missing = tmp_path / "nmp.onnx"
    with pytest.raises(FileNotFoundError):
        BasicPitchSession(missing)
    with pytest.raises(FileNotFoundError):
        open_basic_pitch(missing)


def test_cli_constructs_one_session(monkeypatch, tmp_path: Path):
    created = []

    class Sentinel:
        method = "basic_pitch"
        version = "0.4.0"
        model_id = "sentinel"
        decoding = {"onset_threshold": 0.5}

        def __init__(self, path):
            created.append(Path(path))

        def predict(self, audio_path):
            dest = Path(audio_path).with_suffix(".predicted.mid")
            write_midi(dest, _melody())
            return {"midi_path": dest}

    monkeypatch.setattr("midi_symmetry.transcription.basic_pitch.BasicPitchSession", Sentinel)
    audio = tmp_path / "a.wav"
    other = tmp_path / "b.wav"
    audio.write_bytes(b"a")
    other.write_bytes(b"b")
    model = tmp_path / "nmp.onnx"
    model.write_bytes(b"not-a-real-model")
    jobs = tmp_path / "jobs.csv"
    _write_jobs(
        jobs,
        [
            {"path": audio.name, "source_id": "same", "kind": "audio"},
            {"path": other.name, "source_id": "same", "kind": "audio"},
        ],
    )
    from midi_symmetry.collection import collection_batch_main

    code = collection_batch_main(
        ["--jobs", str(jobs), "--out-dir", str(tmp_path / "out"), "--basic-pitch-model", str(model)]
    )
    assert code == 0
    assert created == [model]
    manifest = json.loads((tmp_path / "out" / "collection_manifest.json").read_text())
    assert manifest["n_ok"] == 2
    assert len({item["item_id"] for item in manifest["items"]}) == 2
    assert {item["source_id"] for item in manifest["items"]} == {"same"}
