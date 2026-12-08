"""Analyze a collection as one directory per item.

Audio inputs go through an injectable transcriber. One session is the
caller's responsibility: this module calls ``predict`` on the object it
was given and does not construct a model per file.

MIDI inputs, including saved Onsets and Frames or MT3 files, go to
``export_one_midi``. Each successful item directory holds that
exporter's ``song.csv`` (one row), ``states.csv``, ``transitions.csv``,
and ``manifest.json``, plus ``provenance.json``.

The collection root holds ``collection_manifest.json`` and the ``items/``
directories. It does not hold a concatenated ``song.csv``. The bundle
loader expects one song row per directory.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import shutil
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Mapping, Sequence

from midi_symmetry import __version__
from midi_symmetry.state_export import (
    StateExportError,
    export_one_midi,
    is_protected_output,
    safe_song_id,
)
from midi_symmetry.timing import (
    TIMING_SOURCES,
    classify_timing_source,
    file_sha256,
    has_single_tempo,
    timing_note,
)
from midi_symmetry.validation.io import write_json

FORMAT_VERSION = 1
RESULT_ORIGINS = ("newly_processed", "imported", "cached", "reference")
AUDIO_SUFFIXES = {".wav", ".mp3", ".flac", ".ogg", ".aiff", ".aif", ".m4a"}
MIDI_SUFFIXES = {".mid", ".midi"}
ANALYSIS_FILES = ("song.csv", "states.csv", "transitions.csv", "manifest.json")

VELOCITY_MIDI = "midi_velocity"
VELOCITY_AMPLITUDE = "transcription_amplitude_as_midi_velocity"
VELOCITY_SAVED = "as_stored_in_saved_midi"


class CollectionError(Exception):
    """A failure of the collection as a whole, before per-item work."""


@dataclass
class CollectionJob:
    path: Path
    source_id: str
    kind: str
    transcription_method: str | None = None
    transcription_version: str | None = None
    model_id: str | None = None
    decoding: dict[str, Any] = field(default_factory=dict)
    result_origin: str = "newly_processed"
    group: str | None = None
    attribution: str | None = None
    timing_source: str | None = None
    velocity_policy: str | None = None
    display_name: str | None = None


@dataclass
class CollectionBatchResult:
    manifest: dict[str, Any]
    out_dir: Path
    n_ok: int
    n_error: int


def _blank(value: str | None) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def _kind_for(path: Path, declared: str | None, method: str | None) -> str:
    if declared:
        kind = declared.strip().lower()
        if kind not in {"midi", "audio", "saved_midi"}:
            raise CollectionError(f"Unsupported kind {declared!r} for {path.name}.")
        return kind
    suffix = path.suffix.lower()
    if suffix in AUDIO_SUFFIXES:
        return "audio"
    if suffix in MIDI_SUFFIXES and method:
        return "saved_midi"
    if suffix in MIDI_SUFFIXES:
        return "midi"
    raise CollectionError(
        f"Cannot tell whether {path.name} is audio or MIDI. Set the kind column."
    )


def load_jobs_csv(path: str | Path) -> list[CollectionJob]:
    """Read a job table.

    Required columns: ``path``, ``source_id``.
    Optional: ``kind``, ``transcription_method``, ``transcription_version``,
    ``model_id``, ``decoding_json``, ``result_origin``, ``group``,
    ``attribution``, ``timing_source``, ``velocity_policy``, ``display_name``.
    """
    job_path = Path(path)
    if not job_path.is_file():
        raise CollectionError(f"Jobs file not found: {job_path}")
    jobs: list[CollectionJob] = []
    with job_path.open(newline="") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames is None or "path" not in reader.fieldnames or "source_id" not in reader.fieldnames:
            raise CollectionError("Jobs CSV needs path and source_id columns.")
        for line_no, row in enumerate(reader, start=2):
            raw_path = _blank(row.get("path"))
            source_id = _blank(row.get("source_id"))
            if raw_path is None or source_id is None:
                raise CollectionError(f"Jobs CSV line {line_no} is missing path or source_id.")
            method = _blank(row.get("transcription_method"))
            item_path = Path(raw_path)
            if not item_path.is_absolute():
                item_path = (job_path.parent / item_path).resolve()
            origin = _blank(row.get("result_origin")) or "newly_processed"
            if origin not in RESULT_ORIGINS:
                raise CollectionError(f"Jobs CSV line {line_no} has result_origin {origin!r}.")
            timing = _blank(row.get("timing_source"))
            if timing is not None and timing not in TIMING_SOURCES:
                raise CollectionError(f"Jobs CSV line {line_no} has timing_source {timing!r}.")
            decoding: dict[str, Any] = {}
            raw_decoding = _blank(row.get("decoding_json"))
            if raw_decoding:
                try:
                    decoded = json.loads(raw_decoding)
                except json.JSONDecodeError as exc:
                    raise CollectionError(f"Jobs CSV line {line_no} has invalid decoding_json.") from exc
                if not isinstance(decoded, dict):
                    raise CollectionError(f"Jobs CSV line {line_no} decoding_json must be an object.")
                decoding = decoded
            jobs.append(
                CollectionJob(
                    path=item_path,
                    source_id=source_id,
                    kind=_kind_for(item_path, _blank(row.get("kind")), method),
                    transcription_method=method,
                    transcription_version=_blank(row.get("transcription_version")),
                    model_id=_blank(row.get("model_id")),
                    decoding=decoding,
                    result_origin=origin,
                    group=_blank(row.get("group")),
                    attribution=_blank(row.get("attribution")),
                    timing_source=timing,
                    velocity_policy=_blank(row.get("velocity_policy")),
                    display_name=_blank(row.get("display_name")),
                )
            )
    return jobs


_ITEM_ID_LIMIT = 80
_ITEM_ID_DIGEST = 12


def make_item_id(source_id: str, method: str | None, input_sha256: str) -> str:
    """Stable id for one analysis version of a recording.

    ``source_id`` is not the item id. Two methods on one recording share
    ``source_id`` and receive different item ids. The hash suffix is kept
    even when the source label is longer than the id limit.
    """
    method_label = method or "midi"
    digest = hashlib.sha256(
        f"{source_id}\n{method_label}\n{input_sha256}".encode()
    ).hexdigest()[:_ITEM_ID_DIGEST]
    suffix = f"_{digest}"
    room = _ITEM_ID_LIMIT - len(suffix)
    stem = safe_song_id(f"{source_id}_{method_label}", fallback="item")
    stem = stem[:room].strip("._-") or "item"
    if stem[0].isdigit():
        stem = f"s_{stem}"[:room]
    return f"{stem}{suffix}"


def _input_kind(job: CollectionJob) -> str:
    if job.kind == "audio":
        return "audio_transcription"
    if job.kind == "saved_midi":
        return "saved_transcription"
    return "original_midi"


def _resolve_timing(job: CollectionJob, midi_path: Path | None) -> str:
    if job.timing_source:
        return job.timing_source
    if job.kind in {"audio", "saved_midi"} or job.transcription_method:
        return "assumed-default"
    if midi_path is None or not midi_path.is_file():
        return "assumed-default"
    return classify_timing_source(midi_path)


def _velocity_policy(job: CollectionJob) -> str:
    if job.velocity_policy:
        return job.velocity_policy
    if job.kind == "audio":
        return VELOCITY_AMPLITUDE
    if job.kind == "saved_midi":
        return VELOCITY_SAVED
    return VELOCITY_MIDI


def save_transcriber_midi(result: Any, dest: Path) -> Path:
    """Write the MIDI object returned by a runner. Does not invent notes."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    payload = result
    if isinstance(result, dict) and result.get("midi_path"):
        shutil.copyfile(result["midi_path"], dest)
        return dest
    midi = result.get("midi") if isinstance(result, dict) else result
    if midi is None:
        raise CollectionError("The transcription runner did not return a MIDI file.")
    if hasattr(midi, "save"):
        midi.save(dest)
        return dest
    if hasattr(midi, "write"):
        midi.write(str(dest))
        return dest
    raise CollectionError("The transcription runner returned a MIDI object this batch cannot write.")


def _clear_analysis(dest: Path) -> None:
    for name in ANALYSIS_FILES:
        path = dest / name
        if path.is_file():
            path.unlink()


def _runner_facts(transcriber: Any) -> dict[str, Any]:
    decoding = getattr(transcriber, "decoding", None)
    if not isinstance(decoding, dict):
        decoding = {}
    return {
        "transcription_method": getattr(transcriber, "method", None),
        "transcription_version": getattr(transcriber, "version", None),
        "model_id": getattr(transcriber, "model_id", None) or getattr(transcriber, "sha256", None),
        "decoding": dict(decoding),
    }


def _song_row_count(path: Path) -> int:
    with path.open(newline="") as handle:
        rows = list(csv.DictReader(handle))
    return len(rows)


def _process_one(
    job: CollectionJob,
    dest: Path,
    *,
    item_id: str,
    input_hash: str,
    read_error: str | None,
    transcriber: Any | None,
    transcriber_error: str | None,
    state_options: Mapping[str, float | int | None] | None,
) -> dict[str, Any]:
    display = job.display_name or job.path.name
    dest.mkdir(parents=True, exist_ok=True)
    _clear_analysis(dest)

    record: dict[str, Any] = {
        "item_id": item_id,
        "source_id": job.source_id,
        "directory": f"items/{item_id}",
        "status": "error",
        "error": None,
        "display_name": display,
        "group": job.group,
        "result_origin": job.result_origin,
        "input_kind": _input_kind(job),
        "input_sha256": input_hash,
        "transcription_method": job.transcription_method,
        "transcription_version": job.transcription_version,
        "model_id": job.model_id,
        "decoding": dict(job.decoding),
        "timing_source": None,
        "timing_note": None,
        "velocity_policy": _velocity_policy(job),
        "attribution": job.attribution,
        "analyzer_version": __version__,
        "analyzer_settings": None,
    }

    def fail(message: str) -> dict[str, Any]:
        record["status"] = "error"
        record["error"] = message
        _clear_analysis(dest)
        if job.kind == "audio":
            (dest / "transcribed.mid").unlink(missing_ok=True)
        record["timing_source"] = record["timing_source"] or _resolve_timing(job, None)
        record["timing_note"] = timing_note(record["timing_source"])
        write_json(dest / "provenance.json", record)
        return record

    if read_error:
        return fail(read_error)

    midi_path = job.path
    try:
        if job.kind == "audio":
            if transcriber is None:
                return fail(
                    transcriber_error
                    or "No transcription runner was provided for this audio file."
                )
            facts = _runner_facts(transcriber)
            ignored = []
            for key in ("transcription_method", "transcription_version", "model_id"):
                supplied = record[key]
                actual = facts[key]
                if supplied and actual and supplied != actual:
                    ignored.append(key)
                record[key] = actual
            supplied_decoding = record["decoding"]
            record["decoding"] = facts["decoding"]
            if supplied_decoding and supplied_decoding != facts["decoding"]:
                ignored.append("decoding")
            if ignored:
                record["label_note"] = (
                    "Jobs CSV labels for "
                    + ", ".join(ignored)
                    + " were ignored. This file was newly transcribed, so the "
                    "record uses the runner's method, model, and decoding settings."
                )
            midi_path = dest / "transcribed.mid"
            try:
                save_transcriber_midi(transcriber.predict(job.path), midi_path)
            except Exception as exc:  # noqa: BLE001 — one bad file must not stop the batch
                return fail(f"Transcription failed ({type(exc).__name__}: {exc}).")
        timing = _resolve_timing(job, midi_path)
        record["timing_source"] = timing
        record["timing_note"] = timing_note(timing)
        single = has_single_tempo(midi_path) if midi_path.is_file() else False
        record["single_tempo"] = single
        record["alignment_eligible"] = single
        record["alignment_note"] = (
            "One tempo is recorded. A boundary comparison can use that tempo only. "
            "It does not show that two versions are the same excerpt of a recording."
            if single
            else "This file changes tempo, or its tempo events could not be read. "
            "It is not eligible for a cross-version alignment claim that uses one "
            "seconds-per-beat value."
        )
        try:
            exported = export_one_midi(
                midi_path,
                dest,
                song_id=item_id,
                display_name=display,
                **(state_options or {}),
            )
        except StateExportError as exc:
            return fail(str(exc))
        song_csv = dest / "song.csv"
        if not song_csv.is_file() or _song_row_count(song_csv) != 1:
            return fail("The exporter did not write exactly one song row.")
        manifest = exported["manifest"]
        record["status"] = "ok"
        record["error"] = None
        record["analyzer_version"] = manifest.get("package_version", __version__)
        record["analyzer_settings"] = {
            "n_windows": manifest.get("n_windows"),
            "window_mode": manifest.get("window_mode"),
            "window_beats": manifest.get("window_beats"),
            "rhythm_bins": manifest.get("rhythm_bins"),
            "thresholds": manifest.get("thresholds"),
            "schema_version": manifest.get("schema_version"),
            "extract_schema_version": manifest.get("extract_schema_version"),
        }
        record["song_id"] = manifest.get("song_id")
        write_json(dest / "provenance.json", record)
        return record
    except Exception as exc:  # noqa: BLE001 — per-item isolation
        return fail(f"The item could not be analyzed ({type(exc).__name__}: {exc}).")


def process_collection(
    jobs: Sequence[CollectionJob],
    out_dir: str | Path,
    *,
    transcriber: Any | None = None,
    transcriber_error: str | None = None,
    audio_runners: Mapping[str, Any] | None = None,
    state_options: Mapping[str, float | int | None] | None = None,
) -> CollectionBatchResult:
    """Analyze each job. A failed item does not remove successful items."""
    dest = Path(out_dir)
    if is_protected_output(dest):
        raise CollectionError(
            "Refusing to write a collection under analysis/ or shiny/data/. "
            "Choose a working directory outside the committed corpus."
        )
    if (dest / "song.csv").exists():
        raise CollectionError(
            "Refusing to write a collection into a directory that already has song.csv. "
            "The bundle loader expects one song row, so a collection is not a single song.csv."
        )
    items_root = dest / "items"
    items_root.mkdir(parents=True, exist_ok=True)
    records: list[dict[str, Any]] = []
    seen: dict[str, int] = {}
    for job in jobs:
        runner = transcriber if audio_runners is None else audio_runners.get(job.transcription_method)
        input_hash = ""
        read_error = None
        if job.path.is_file():
            try:
                input_hash = file_sha256(job.path)
            except OSError as exc:
                read_error = f"Could not read {job.path.name}: {exc}"
        else:
            read_error = f"File not found: {job.path.name}"
        method_for_id = job.transcription_method
        if job.kind == "audio" and runner is not None:
            method_for_id = getattr(runner, "method", None) or "audio"
        item_id = make_item_id(job.source_id, method_for_id, input_hash or job.path.name)
        seen[item_id] = seen.get(item_id, 0) + 1
        if seen[item_id] > 1:
            mark = f"_{seen[item_id]}"
            suffix = item_id[-13:]
            stem = item_id[:-13]
            room = _ITEM_ID_LIMIT - len(suffix) - len(mark)
            item_id = f"{stem[:room]}{mark}{suffix}"
        records.append(
            _process_one(
                job,
                items_root / item_id,
                item_id=item_id,
                input_hash=input_hash,
                read_error=read_error,
                transcriber=runner,
                transcriber_error=transcriber_error,
                state_options=state_options,
            )
        )

    collection_id = hashlib.sha256(
        "\n".join(record["item_id"] for record in records).encode()
    ).hexdigest()[:12]
    manifest = {
        "format_version": FORMAT_VERSION,
        "collection_id": f"c_{collection_id}",
        "analyzer_version": __version__,
        "n_ok": sum(1 for record in records if record["status"] == "ok"),
        "n_error": sum(1 for record in records if record["status"] != "ok"),
        "concatenated_song_csv": False,
        "items": records,
    }
    write_json(dest / "collection_manifest.json", manifest)
    if (dest / "song.csv").exists():
        raise CollectionError("The collection writer unexpectedly created a root song.csv.")
    return CollectionBatchResult(
        manifest=manifest,
        out_dir=dest,
        n_ok=manifest["n_ok"],
        n_error=manifest["n_error"],
    )


def pack_collection_zip(root: str | Path, zip_path: str | Path) -> Path:
    """Zip the manifest and per-item directories. Paths inside the zip are relative."""
    import zipfile

    root = Path(root)
    manifest = root / "collection_manifest.json"
    if not manifest.is_file():
        raise CollectionError(f"No collection_manifest.json in {root}.")
    destination = Path(zip_path)
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        destination.unlink()
    with zipfile.ZipFile(destination, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.write(manifest, "collection_manifest.json")
        items = root / "items"
        if items.is_dir():
            for path in sorted(items.rglob("*")):
                if path.is_file():
                    archive.write(path, path.relative_to(root).as_posix())
    return destination


def open_basic_pitch(model_path: str | Path):
    """Construct one Basic Pitch session. Callers reuse it for the whole batch."""
    from midi_symmetry.transcription.basic_pitch import BasicPitchSession

    return BasicPitchSession(model_path)


def collection_batch_main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="midi-symmetry collection-batch",
        description=(
            "Analyze each row of a jobs CSV into its own directory and write "
            "collection_manifest.json. Audio uses one Basic Pitch session when "
            "--basic-pitch-model is set. MIDI uses the existing per-file exporter. "
            "A failed item does not remove successful items."
        ),
    )
    parser.add_argument("--jobs", type=Path, required=True, help="CSV with path and source_id")
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--zip", type=Path, default=None, help="optional collection ZIP to write")
    parser.add_argument(
        "--basic-pitch-model",
        type=Path,
        default=None,
        help="ONNX checkpoint. Loaded once and reused for every audio row.",
    )
    args = parser.parse_args(list(argv) if argv is not None else None)
    try:
        jobs = load_jobs_csv(args.jobs)
    except CollectionError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    transcriber = None
    transcriber_error = None
    if any(job.kind == "audio" for job in jobs):
        if args.basic_pitch_model is None:
            transcriber_error = (
                "Audio rows need --basic-pitch-model. MIDI rows are still analyzed."
            )
        else:
            try:
                transcriber = open_basic_pitch(args.basic_pitch_model)
            except Exception as exc:  # noqa: BLE001 — report and keep MIDI rows
                transcriber_error = f"{type(exc).__name__}: {exc}"
    try:
        result = process_collection(
            jobs,
            args.out_dir,
            transcriber=transcriber,
            transcriber_error=transcriber_error,
        )
    except CollectionError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    if args.zip is not None:
        pack_collection_zip(result.out_dir, args.zip)
        print(f"wrote {args.zip}")
    for item in result.manifest["items"]:
        status = item["status"]
        detail = item.get("error") or item.get("directory")
        print(f"{status}\t{item['item_id']}\t{item['source_id']}\t{detail}")
    print(f"collection {result.manifest['collection_id']}: ok={result.n_ok} error={result.n_error}")
    if result.n_ok == 0:
        return 1
    return 0
