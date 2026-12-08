#!/usr/bin/env python3
"""Run Magenta's published Onsets and Frames piano model on local CPU."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import wave
from dataclasses import dataclass
from pathlib import Path

MAGENTA_VERSION = "2.1.4"
TENSORFLOW_VERSION = "2.9.1"
CHECKPOINT_URL = "https://storage.googleapis.com/magentadata/models/onsets_frames_transcription/maestro_checkpoint.zip"
CHECKPOINT_SHA256 = "336c6e442328b387851afca54e0b1145bbe55041021464b7881d3e0b1e61d030"
INDEX_SHA256 = "613f3971f8b184184827e3c5a2fb65e541da9af71197a88cc08c7c2f74aab61c"
DATA_SHA256 = "1129ee1a381bd15c01f753555918acd60046498224234fb067c2ccd4bc25039f"
DATA_BYTES = 292_348_336
MAX_AUDIO_SECONDS = 300
MAX_AUDIO_BYTES = 64 * 1024 * 1024
MAX_BATCH_JOBS = 8
BATCH_TIMEOUT_SECONDS = 480
MAGENTA_MODULE = "magenta.models.onsets_frames_transcription.onsets_frames_transcription_transcribe"


@dataclass(frozen=True)
class Job:
    input: Path
    output: Path
    error_file: Path | None = None


def runtime_path() -> Path:
    default = Path(__file__).resolve().parents[2] / "work" / "onsets-runtime"
    return Path(os.environ.get("MIDI_SYMMETRY_OAF_RUNTIME", str(default))).expanduser().resolve()


def engine() -> tuple[Path, Path]:
    runtime = runtime_path()
    python = runtime / "venv" / "bin" / "python"
    model = runtime / "checkpoint" / "train"
    index = model / "model.ckpt.index"
    weights = model / "model.ckpt.data-00000-of-00001"
    ready = runtime / "ready.json"
    if not python.is_file() or not ready.is_file():
        raise ValueError("The Onsets and Frames CPU runtime is unavailable. Run its setup script first.")
    installed = json.loads(ready.read_text(encoding="utf-8"))
    if installed != {"magenta": MAGENTA_VERSION, "tensorflow_cpu": TENSORFLOW_VERSION, "checkpoint_sha256": CHECKPOINT_SHA256}:
        raise ValueError("The Onsets and Frames runtime version is out of date. Run its setup script again.")
    if not index.is_file() or hashlib.sha256(index.read_bytes()).hexdigest() != INDEX_SHA256:
        raise ValueError("The official Onsets and Frames checkpoint index is unavailable or changed.")
    if not weights.is_file() or weights.stat().st_size != DATA_BYTES or not (model / "checkpoint").is_file():
        raise ValueError("The official Onsets and Frames checkpoint is incomplete.")
    return python, model


def describe() -> dict:
    engine()
    return {
        "method": "onsets_and_frames",
        "version": MAGENTA_VERSION,
        "model_id": "magenta-onsets-and-frames-maestro-2019",
        "checkpoint_sha256": CHECKPOINT_SHA256,
        "max_audio_seconds": MAX_AUDIO_SECONDS,
        "attribution": "Google Magenta’s official MAESTRO piano checkpoint. Hawthorne et al., Onsets and Frames, ISMIR 2018.",
        "decoding": {
            "backend": f"TensorFlow CPU {TENSORFLOW_VERSION}",
            "config": "onsets_frames",
            "checkpoint_sha256": CHECKPOINT_SHA256,
            "sample_rate_hz": 16000,
            "onset_threshold": 0.5,
            "frame_threshold": 0.5,
            "max_audio_seconds": MAX_AUDIO_SECONDS,
        },
    }


def check_wav(path: Path) -> None:
    if not path.is_file() or path.stat().st_size > MAX_AUDIO_BYTES:
        raise ValueError("Choose a WAV file of at most 64 MiB.")
    try:
        with wave.open(str(path)) as audio:
            frames = audio.getnframes()
            rate = audio.getframerate()
            if not rate or not frames or frames > rate * MAX_AUDIO_SECONDS:
                raise ValueError(f"Choose a nonempty WAV of at most {MAX_AUDIO_SECONDS} seconds.")
            if audio.getsampwidth() != 2 or audio.getnchannels() not in (1, 2):
                raise ValueError("Use 16-bit PCM WAV with one or two channels.")
            if len(audio.readframes(frames)) != frames * audio.getnchannels() * 2:
                raise ValueError("The WAV recording is incomplete.")
    except (wave.Error, EOFError) as error:
        raise ValueError("The file could not be decoded as PCM WAV.") from error


def report_error(job: Job, message: str) -> None:
    if job.error_file is not None:
        try:
            job.error_file.write_text(message + "\n", encoding="utf-8")
            return
        except OSError:
            pass
    print(message, file=sys.stderr)


def run_magenta(python: Path, model: Path, wavs: list[Path], deadline: float) -> None:
    env = os.environ.copy()
    env.update(CUDA_VISIBLE_DEVICES="-1", TF_NUM_INTRAOP_THREADS="2", TF_NUM_INTEROP_THREADS="1",
               OMP_NUM_THREADS="2", OPENBLAS_NUM_THREADS="1", TF_CPP_MIN_LOG_LEVEL="2", PYTHONNOUSERSITE="1")
    env.pop("PYTHONPATH", None)
    env.pop("PYTHONHOME", None)
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        return
    command = [str(python), "-m", MAGENTA_MODULE, f"--model_dir={model}",
               f"--checkpoint_path={model / 'model.ckpt'}", "--config=onsets_frames", *map(str, wavs)]
    try:
        result = subprocess.run(command, capture_output=True, timeout=remaining, env=env, check=False)
    except subprocess.TimeoutExpired:
        return
    if result.returncode and os.environ.get("MIDI_SYMMETRY_OAF_DEBUG") == "1":
        sys.stderr.buffer.write(result.stderr[-8000:])


def transfer_midi(staged_wav: Path, output: Path) -> bool:
    produced = Path(str(staged_wav) + ".midi")
    if not produced.is_file():
        return False
    with produced.open("rb") as handle:
        if handle.read(4) != b"MThd" or produced.stat().st_size < 22:
            return False
    with tempfile.NamedTemporaryFile(dir=output.parent, delete=False) as pending:
        temp_path = Path(pending.name)
    try:
        shutil.copyfile(produced, temp_path)
        temp_path.replace(output)
    finally:
        temp_path.unlink(missing_ok=True)
    return True


def transcribe(jobs: list[Job]) -> int:
    python, model = engine()
    deadline = time.monotonic() + BATCH_TIMEOUT_SECONDS
    if hasattr(os, "sched_getaffinity"):
        os.sched_setaffinity(0, sorted(os.sched_getaffinity(0))[:2])
    completed = 0
    with tempfile.TemporaryDirectory(prefix="midi-symmetry-oaf-") as directory:
        queued = []
        for index, job in enumerate(jobs):
            try:
                check_wav(job.input)
                staged = Path(directory) / f"item-{index}.wav"
                shutil.copyfile(job.input, staged)
                job.output.parent.mkdir(parents=True, exist_ok=True)
                queued.append((job, staged))
            except (OSError, ValueError) as error:
                report_error(job, str(error) if isinstance(error, ValueError) else "The WAV file could not be prepared.")
        if queued:
            run_magenta(python, model, [wav for _, wav in queued], deadline)
        for job, staged in queued:
            try:
                produced = transfer_midi(staged, job.output)
                if not produced and len(queued) > 1 and time.monotonic() < deadline:
                    run_magenta(python, model, [staged], deadline)
                    produced = transfer_midi(staged, job.output)
                if produced:
                    if job.error_file is not None:
                        job.error_file.unlink(missing_ok=True)
                    completed += 1
                else:
                    report_error(job, "Onsets and Frames did not produce a usable MIDI file.")
            except OSError:
                report_error(job, "The transcription result could not be stored.")
    return completed


def batch_jobs(path: Path) -> list[Job]:
    records = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(records, list) or not 1 <= len(records) <= MAX_BATCH_JOBS:
        raise ValueError(f"Supply one to {MAX_BATCH_JOBS} WAV jobs.")
    jobs = []
    for record in records:
        if not isinstance(record, dict) or any(not isinstance(record.get(key), str) for key in ("input", "output", "error_file")):
            raise ValueError("Each job needs an input, output, and error_file path.")
        paths = [Path(record[key]) for key in ("input", "output", "error_file")]
        if any(not item.is_absolute() for item in paths):
            raise ValueError("Batch job paths must be absolute.")
        jobs.append(Job(*paths))
    return jobs


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--describe", action="store_true")
    mode.add_argument("--batch", type=Path)
    parser.add_argument("input", type=Path, nargs="?")
    parser.add_argument("output", type=Path, nargs="?")
    args = parser.parse_args()
    try:
        if args.describe:
            print(json.dumps(describe(), ensure_ascii=False))
            return 0
        if args.batch:
            jobs = batch_jobs(args.batch)
        elif args.input is not None and args.output is not None:
            jobs = [Job(args.input, args.output)]
        else:
            parser.error("choose INPUT_WAV OUTPUT_MIDI, --batch JOBS.json, or --describe")
        return 0 if transcribe(jobs) else 1
    except (OSError, ValueError) as error:
        print(str(error), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
