"""Decode uploaded recordings, run configured Magenta models, and analyze their MIDI."""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field, replace
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from typing import Any, Sequence
import wave

from midi_symmetry.collection import CollectionError, load_jobs_csv, pack_collection_zip, process_collection
from midi_symmetry.state_export import add_state_analysis_options, is_protected_output, parse_state_analysis_options

RUNNER_SETTINGS = {
    "mt3": "MIDI_SYMMETRY_MT3_RUNNER",
    "onsets_and_frames": "MIDI_SYMMETRY_ONSETS_AND_FRAMES_RUNNER",
}
AUDIO_FORMATS = {
    ".wav": "wav", ".mp3": "mp3", ".flac": "flac", ".m4a": "mov",
    ".ogg": "ogg", ".aif": "aiff", ".aiff": "aiff",
}
MAX_FILES = 5
MAX_AUDIO_SECONDS = 300
MAX_FILE_BYTES = 50 * 1024**2
MAX_BATCH_BYTES = 100 * 1024**2
SAMPLE_RATE = 16_000
MODEL_TIMEOUT = 40 * 60


@dataclass
class ModelRunner:
    executable: str
    method: str
    version: str
    model_id: str
    decoding: dict[str, Any]
    attribution: str | None = None
    inputs: dict[Path, tuple[Path, Path]] = field(default_factory=dict)
    errors: dict[Path, str] = field(default_factory=dict)

    def transcribe(self, decoded: dict[Path, Path], work: Path) -> None:
        if not decoded:
            return
        work.mkdir()
        jobs = []
        for path, wav in decoded.items():
            midi = work / f"{wav.stem}.mid"
            error = work / f"{wav.stem}.error"
            self.inputs[path] = (midi, error)
            jobs.append(dict(input=str(wav), output=str(midi), error_file=str(error)))
        plan = work / "jobs.json"
        plan.write_text(json.dumps(jobs), encoding="utf-8")
        with (work / "runner.log").open("wb") as log:
            try:
                subprocess.run([self.executable, "--batch", str(plan)], stdin=subprocess.DEVNULL,
                               stdout=log, stderr=subprocess.STDOUT, timeout=MODEL_TIMEOUT, check=False)
            except (OSError, subprocess.TimeoutExpired) as error:
                print(f"{self.method} could not finish: {error}", file=sys.stderr)
        for path, (midi, error) in self.inputs.items():
            if midi.is_file() and midi.stat().st_size > 0:
                continue
            detail = error.read_text(encoding="utf-8", errors="replace")[:300] if error.is_file() else ""
            self.errors[path] = detail.strip() or "The model did not produce MIDI for this recording."

    def predict(self, path: Path) -> dict[str, Path]:
        if path in self.errors:
            raise CollectionError(self.errors[path])
        return {"midi_path": self.inputs[path][0]}


def configured_runners() -> dict[str, ModelRunner]:
    runners = {}
    for key, setting in RUNNER_SETTINGS.items():
        executable = shutil.which(os.environ.get(setting, ""))
        if not executable:
            continue
        try:
            probe = subprocess.run([executable, "--describe"], stdin=subprocess.DEVNULL,
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                   text=True, timeout=8, check=True)
            info = json.loads(probe.stdout)
            if info["method"] != key or not all(isinstance(info[k], str) and info[k].strip()
                                                for k in ("version", "model_id")):
                continue
            decoding = info.get("decoding", {})
            if not isinstance(decoding, dict):
                continue
        except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
            continue
        runners[key] = ModelRunner(executable, key, info["version"], info["model_id"],
                                   decoding, info.get("attribution"))
    return runners


def decode_recording(ffmpeg: str, path: Path, out: Path) -> str | None:
    if not path.is_file():
        return "The recording could not be opened."
    if path.stat().st_size > MAX_FILE_BYTES:
        return "The recording exceeds the 50 MiB limit."
    try:
        subprocess.run([
            ffmpeg, "-v", "error", "-nostdin", "-protocol_whitelist", "file,pipe",
            "-f", AUDIO_FORMATS[path.suffix.lower()], "-threads", "1", "-i", str(path.resolve()),
            "-map", "0:a:0", "-t", str(MAX_AUDIO_SECONDS + 1),
            "-ac", "1", "-ar", str(SAMPLE_RATE), "-c:a", "pcm_s16le", str(out),
        ], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=45, check=True)
        with wave.open(str(out), "rb") as wav:
            frames = wav.getnframes()
    except (OSError, EOFError, wave.Error, subprocess.SubprocessError):
        return "The audio could not be decoded. Check that the file is a valid recording."
    if frames > SAMPLE_RATE * MAX_AUDIO_SECONDS:
        return "The recording is longer than 5 minutes. No partial transcription was saved."
    if frames == 0:
        return "The recording contains no audio samples."
    return None


def emit_progress(stage: str, **fields: Any) -> None:
    print(json.dumps(dict(stage=stage, **fields)), flush=True)


def transcription_batch_main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="midi-symmetry transcribe-batch")
    parser.add_argument("--capabilities", action="store_true", help="list the working decoder and configured model runners")
    parser.add_argument("--jobs", type=Path, help="CSV with path, source_id, and optional display_name")
    parser.add_argument("--out-dir", type=Path, help="directory for a prepared analysis collection")
    parser.add_argument("--models", help="comma-separated model names: mt3,onsets_and_frames")
    parser.add_argument("--zip", type=Path, help="optional ZIP for importing the results into Shiny")
    add_state_analysis_options(parser)
    args = parser.parse_args(argv)
    state_options = parse_state_analysis_options(parser, args)
    ffmpeg = shutil.which("ffmpeg")
    runners = configured_runners() if ffmpeg else {}
    if args.capabilities:
        print(json.dumps(dict(models=list(runners), max_audio_seconds=MAX_AUDIO_SECONDS)))
        return 0
    if not args.jobs or not args.out_dir or not args.models:
        parser.error("Provide --jobs, --out-dir, and --models.")
    models = list(dict.fromkeys(args.models.split(",")))
    if any(key not in runners for key in models):
        parser.error("A selected transcription model is unavailable. Check --capabilities and the model installation.")
    try:
        if is_protected_output(args.out_dir) or (
            args.out_dir.exists() and (not args.out_dir.is_dir() or any(args.out_dir.iterdir()))
        ):
            raise CollectionError("Choose a new empty collection directory outside the reference data.")
        recordings = load_jobs_csv(args.jobs)
        if not 1 <= len(recordings) <= MAX_FILES:
            raise CollectionError("Choose one to five recordings per batch.")
        if any(job.kind != "audio" or job.path.suffix.lower() not in AUDIO_FORMATS for job in recordings):
            raise CollectionError("The batch accepts WAV, MP3, FLAC, M4A, OGG, and AIFF recordings.")
        if sum(job.path.stat().st_size for job in recordings if job.path.is_file()) > MAX_BATCH_BYTES:
            raise CollectionError("The recordings exceed the 100 MiB batch limit.")
        with TemporaryDirectory(prefix="midi-symmetry-audio-") as temporary:
            work = Path(temporary)
            decoded, decode_errors = {}, {}
            for index, job in enumerate(recordings, 1):
                emit_progress("decoding", recording=index, total=len(recordings))
                output = work / f"recording-{index}.wav"
                error = decode_recording(ffmpeg, job.path, output)
                if error:
                    decode_errors[job.path] = error
                else:
                    decoded[job.path] = output
            jobs = []
            for model in models:
                runner = runners[model]
                runner.errors.update(decode_errors)
                emit_progress("transcribing", model=model)
                runner.transcribe(decoded, work / model)
                jobs.extend(
                    replace(job, transcription_method=model, attribution=runner.attribution,
                            timing_source="assumed-default", result_origin="newly_processed",
                            velocity_policy="as_emitted_by_transcription_model")
                    for job in recordings
                )
            emit_progress("analyzing", items=len(jobs))
            result = process_collection(jobs, args.out_dir, audio_runners=runners, state_options=state_options)
        if args.zip:
            pack_collection_zip(result.out_dir, args.zip)
    except (OSError, ValueError, CollectionError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    emit_progress("complete", ready=result.n_ok, failed=result.n_error)
    return 0 if result.n_ok else 1
