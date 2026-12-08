#!/usr/bin/env python3
"""Run the original Magenta MT3 checkpoint on normalized recordings."""

import argparse
import hashlib
from importlib.metadata import distribution, version
import json
from pathlib import Path
import sys
from tempfile import NamedTemporaryFile
from time import perf_counter

from mt3_setup import CHECKPOINT_SHA256, EXPECTED_BYTES, EXPECTED_FILES, GIN_CONFIGS, MT3_COMMIT, T5X_COMMIT


def describe(checkpoint: Path, configs: Path) -> dict:
    files = [path for path in checkpoint.rglob("*") if path.is_file()]
    if len(files) != EXPECTED_FILES or sum(path.stat().st_size for path in files) != EXPECTED_BYTES:
        raise RuntimeError("The official MT3 checkpoint files are incomplete. Run mt3_setup.py again.")
    with (checkpoint / "checkpoint").open("rb") as handle:
        if hashlib.file_digest(handle, "sha256").hexdigest() != CHECKPOINT_SHA256:
            raise RuntimeError("The MT3 checkpoint index failed verification.")
    for name, expected in GIN_CONFIGS.items():
        if hashlib.sha256((configs / name).read_bytes()).hexdigest() != expected:
            raise RuntimeError(f"The MT3 configuration failed verification: {name}.")
    for package, expected in (("mt3", MT3_COMMIT), ("t5x", T5X_COMMIT)):
        origin = json.loads(distribution(package).read_text("direct_url.json") or "{}")
        if origin.get("vcs_info", {}).get("commit_id") != expected:
            raise RuntimeError(f"The installed {package} revision differs from the MIR presentation.")
    versions = {key: version(key) for key in ("jax", "tensorflow", "note-seq", "librosa")}
    return {
        "method": "mt3",
        "version": MT3_COMMIT,
        "model_id": f"magenta/mt3@{CHECKPOINT_SHA256}",
        "decoding": {
            "checkpoint": "gs://mt3/checkpoints/mt3/",
            "checkpoint_index_sha256": CHECKPOINT_SHA256,
            "t5x_commit": T5X_COMMIT,
            "device": "CPU",
            "audio_sample_rate_hz": 16000,
            "audio_channels": 1,
            "velocity_bins": 1,
            "encoder_input_frames": 256,
            "decoder_output_tokens": 1024,
            "model_batch_size": 8,
            "algorithm": "beam search (one beam) with note ties",
            "runtime_versions": versions,
        },
        "attribution": "Magenta MT3, Gardner et al., ICLR 2022. https://github.com/magenta/mt3",
    }


def transcribe(model, source: Path, destination: Path) -> int:
    import librosa
    import note_seq

    if source.resolve() == destination.resolve():
        raise ValueError("Use a separate destination for the MIDI output.")
    try:
        audio, _ = librosa.load(str(source), sr=16000, mono=True)
    except Exception as error:
        raise ValueError("MT3 could not decode the recording as audio.") from error
    if not len(audio):
        raise ValueError("The recording has no samples.")
    sequence = model(audio)
    if not sequence.notes:
        raise ValueError("MT3 detected no notes in the recording.")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=destination.parent, suffix=".mid", delete=False) as staged:
        temporary = Path(staged.name)
    try:
        note_seq.sequence_proto_to_midi_file(sequence, str(temporary))
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)
    return len(sequence.notes)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime-dir", required=True, type=Path)
    parser.add_argument("--describe", action="store_true")
    parser.add_argument("--batch", type=Path, help="JSON list of input, output, and optional error_file paths")
    parser.add_argument("input", type=Path, nargs="?")
    parser.add_argument("output", type=Path, nargs="?")
    args = parser.parse_args()
    modes = int(args.describe) + int(args.batch is not None) + int(args.input is not None and args.output is not None)
    if modes != 1 or (args.input is None) != (args.output is None):
        parser.error("Use --describe, --batch JOBS.json, or INPUT_WAV OUTPUT_MIDI.")

    try:
        checkpoint = args.runtime_dir / "checkpoint"
        configs = args.runtime_dir / "gin"
        metadata = describe(checkpoint, configs)
        if args.describe:
            print(json.dumps(metadata))
            return
        if args.batch:
            jobs = json.loads(args.batch.read_text(encoding="utf-8"))
            if not isinstance(jobs, list) or not all(
                isinstance(job, dict)
                and all(isinstance(job.get(field), str) and Path(job[field]).is_absolute() for field in ("input", "output"))
                and (job.get("error_file") is None or isinstance(job["error_file"], str))
                for job in jobs
            ):
                raise ValueError("The batch must list objects with absolute input and output paths.")
            if not jobs:
                return
        else:
            jobs = [{"input": str(args.input), "output": str(args.output)}]

        from mt3_inference import InferenceModel

        start = perf_counter()
        model = InferenceModel(checkpoint, configs)
        print(f"Loaded official MT3 checkpoint in {perf_counter() - start:.1f}s.", file=sys.stderr)
        for job in jobs:
            source, destination = Path(job["input"]), Path(job["output"])
            start = perf_counter()
            try:
                notes = transcribe(model, source, destination)
            except Exception as error:
                detail = " ".join(str(error).split())[:300] or type(error).__name__
                if not args.batch:
                    raise ValueError(detail) from error
                if error_file := job.get("error_file"):
                    target = Path(error_file)
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_text(detail + "\n", encoding="utf-8")
                print(f"Could not transcribe {source.name}. {detail}", file=sys.stderr)
            else:
                print(f"Transcribed {source.name} in {perf_counter() - start:.1f}s with {notes} MIDI notes.", file=sys.stderr)
    except (OSError, RuntimeError, ValueError, ImportError) as error:
        parser.exit(1, f"MT3 failed: {error}\n")


if __name__ == "__main__":
    main()
