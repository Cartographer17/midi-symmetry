#!/usr/bin/env python3
"""Prepare the isolated Magenta piano transcription runtime on Linux."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from onsets_and_frames import (
    CHECKPOINT_SHA256,
    CHECKPOINT_URL,
    DATA_BYTES,
    DATA_SHA256,
    INDEX_SHA256,
    MAGENTA_MODULE,
    MAGENTA_VERSION,
    TENSORFLOW_VERSION,
    runtime_path,
)

PYTHON_VERSION = "3.8.20"
REQUIREMENTS = (
    f"tensorflow-cpu=={TENSORFLOW_VERSION}",
    "tensorflow-probability==0.17.0",
    "tensorflow-datasets==4.6.0",
    "tensorflow-metadata==1.10.0",
    "protobuf==3.19.6",
    "numpy==1.23.5",
    "scipy==1.10.1",
    "numba==0.58.1",
    "librosa==0.7.2",
    "resampy==0.4.3",
    "note-seq==0.0.3",
    "pretty-midi==0.2.11.post0",
    "tf-slim==1.1.0",
    "sox==1.4.1",
    "mir-eval==0.7",
    "six==1.16.0",
)
CHECKPOINT_MEMBERS = (
    "train/checkpoint",
    "train/model.ckpt.index",
    "train/model.ckpt.meta",
    "train/model.ckpt.data-00000-of-00001",
)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def install_checkpoint(runtime: Path) -> None:
    model = runtime / "checkpoint"
    archive = runtime / "maestro_checkpoint.zip"
    if not archive.is_file() or sha256(archive) != CHECKPOINT_SHA256:
        with tempfile.TemporaryDirectory(dir=runtime) as scratch:
            download = Path(scratch) / archive.name
            subprocess.run(["curl", "--fail", "--silent", "--show-error", "--location", "--retry", "2",
                            "--max-time", "300", "--output", str(download), CHECKPOINT_URL], check=True)
            if sha256(download) != CHECKPOINT_SHA256:
                raise ValueError("The public MAESTRO checkpoint archive did not match the pinned SHA-256.")
            download.replace(archive)
    index = model / "train" / "model.ckpt.index"
    weights = model / "train" / "model.ckpt.data-00000-of-00001"
    if all((model / member).is_file() for member in CHECKPOINT_MEMBERS):
        if sha256(index) == INDEX_SHA256 and weights.stat().st_size == DATA_BYTES and sha256(weights) == DATA_SHA256:
            return
    with tempfile.TemporaryDirectory(dir=runtime) as scratch, zipfile.ZipFile(archive) as package:
        staged = Path(scratch)
        for member in CHECKPOINT_MEMBERS:
            package.extract(member, staged)
        (model / "train").mkdir(parents=True, exist_ok=True)
        for member in CHECKPOINT_MEMBERS:
            (staged / member).replace(model / member)


def install_python(runtime: Path) -> None:
    uv = shutil.which("uv")
    if uv is None:
        raise ValueError("Install uv to create the isolated Python 3.8 runtime.")
    env = os.environ.copy()
    env.update(UV_CACHE_DIR=str(runtime / "uv-cache"), UV_PYTHON_INSTALL_DIR=str(runtime / "python"),
               CUDA_VISIBLE_DEVICES="-1", TF_CPP_MIN_LOG_LEVEL="2", PYTHONNOUSERSITE="1")
    env.pop("PYTHONPATH", None)
    env.pop("PYTHONHOME", None)
    venv = runtime / "venv"
    python = venv / "bin" / "python"
    subprocess.run([uv, "python", "install", "--no-bin", PYTHON_VERSION], env=env, check=True)
    if not python.is_file():
        subprocess.run([uv, "venv", "--python", PYTHON_VERSION, str(venv)], env=env, check=True)
    pip = [uv, "pip", "install", "--python", str(python)]
    subprocess.run([*pip, "--no-deps", f"magenta=={MAGENTA_VERSION}"], env=env, check=True)
    subprocess.run([*pip, *REQUIREMENTS], env=env, check=True)
    site_packages = subprocess.check_output([str(python), "-c", "import sysconfig; print(sysconfig.get_path('purelib'))"],
                                            env=env, text=True).strip()
    # Let librosa 0.7.2 find Numba's relocated jit decorator. No model or preprocessing code changes.
    shim = Path(site_packages) / "numba" / "decorators.py"
    if not shim.exists():
        shim.write_text("from numba.core.decorators import jit\n", encoding="utf-8")
    subprocess.run([str(python), "-c", f"import {MAGENTA_MODULE}"], env=env, check=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime", type=Path, default=runtime_path())
    args = parser.parse_args()
    runtime = args.runtime.expanduser().resolve()
    runtime.mkdir(parents=True, exist_ok=True)
    ready = runtime / "ready.json"
    ready.unlink(missing_ok=True)
    try:
        install_checkpoint(runtime)
        install_python(runtime)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Could not prepare Onsets and Frames: {error}", file=sys.stderr)
        return 1
    ready.write_text(json.dumps({"magenta": MAGENTA_VERSION, "tensorflow_cpu": TENSORFLOW_VERSION,
                                 "checkpoint_sha256": CHECKPOINT_SHA256}) + "\n", encoding="utf-8")
    print(f"Onsets and Frames is ready in {runtime}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
