#!/usr/bin/env python3
"""Prepare the original MIR presentation's Magenta MT3 CPU runtime."""

import argparse
import base64
import hashlib
import json
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
from tempfile import NamedTemporaryFile
from urllib.parse import quote
from urllib.request import urlopen


MT3_COMMIT = "7ecf19d75f5d5863ef46c5b47aceba0ab3bcbff9"
T5X_COMMIT = "2045b332cf19887885a74ef1bd6b2adb2a7ca634"
CHECKPOINT_SHA256 = "1a5ef8eddadfb4065840ed8e9c167b3856bd0a31218214b51fc69ea7593678b5"
GIN_CONFIGS = {
    "model.gin": "9d785ee75460d4b8ae30c2fa8b46d860c4b84f34c67f23933130189e293c5206",
    "mt3.gin": "b99b0827011ee8c58d3db8aad0d3c306c3ae2da8daccc8bad4c4f307efab55df",
}
PREFIX = "checkpoints/mt3/"
BUCKET = "https://storage.googleapis.com/mt3/"
EXPECTED_FILES = 295
EXPECTED_BYTES = 171_589_452


def download_checkpoint(root: Path) -> None:
    listing_url = (
        "https://storage.googleapis.com/storage/v1/b/mt3/o"
        "?prefix=checkpoints/mt3/&fields=items(name,size,md5Hash),nextPageToken"
    )
    with urlopen(listing_url, timeout=45) as response:
        listing = json.load(response)
    files = [item for item in listing["items"] if not item["name"].endswith("/")]
    if listing.get("nextPageToken") or len(files) != EXPECTED_FILES or sum(int(item["size"]) for item in files) != EXPECTED_BYTES:
        raise RuntimeError("The official MT3 checkpoint inventory differs from the MIR presentation.")

    def retrieve(item: dict) -> None:
        name = item["name"]
        relative = PurePosixPath(name.removeprefix(PREFIX))
        if not name.startswith(PREFIX) or relative.is_absolute() or ".." in relative.parts:
            raise RuntimeError(f"Unexpected checkpoint path {name!r}.")
        destination = root / relative
        wanted = base64.b64decode(item["md5Hash"])
        if destination.is_file() and destination.stat().st_size == int(item["size"]):
            with destination.open("rb") as existing:
                if hashlib.file_digest(existing, "md5").digest() == wanted:
                    return
        destination.parent.mkdir(parents=True, exist_ok=True)
        with NamedTemporaryFile(dir=destination.parent, delete=False) as staged:
            temporary = Path(staged.name)
            try:
                with urlopen(BUCKET + quote(name), timeout=45) as response:
                    digest = hashlib.md5()
                    while block := response.read(256 * 1024):
                        staged.write(block)
                        digest.update(block)
                if staged.tell() != int(item["size"]) or digest.digest() != wanted:
                    raise RuntimeError(f"Checkpoint shard failed integrity verification: {name}")
                staged.close()
                temporary.replace(destination)
            finally:
                temporary.unlink(missing_ok=True)

    with ThreadPoolExecutor(max_workers=10) as workers:
        list(workers.map(retrieve, files))
    with (root / "checkpoint").open("rb") as handle:
        if hashlib.file_digest(handle, "sha256").hexdigest() != CHECKPOINT_SHA256:
            raise RuntimeError("Checkpoint index differs from the original MIR model.")
    print(f"Verified {EXPECTED_FILES} official MT3 checkpoint files.", flush=True)


def install_runtime(root: Path) -> None:
    uv = shutil.which("uv")
    if uv is None:
        raise RuntimeError("Install uv before setting up the MT3 runtime.")
    env = dict(os.environ)
    env.setdefault("UV_CACHE_DIR", str(root / "uv-cache"))
    python = root / "venv" / "bin" / "python"
    if not python.is_file():
        subprocess.run([uv, "venv", "--python", sys.executable, str(root / "venv")], check=True, env=env)
    install = [uv, "pip", "install", "--python", str(python)]
    subprocess.run([
        *install, "--overrides", str(Path(__file__).with_name("mt3_overrides.txt")),
        "jax[cpu]==0.12.0.1", "tensorflow==2.21.0", "tensorflow-cpu==2.21.0",
        "note-seq==0.0.5", "tensorboard==2.22.0", "librosa==0.11.0", "t5==0.9.4", "mir_eval==0.8.2",
        "immutabledict==4.3.1",
        f"t5x @ git+https://github.com/google-research/t5x@{T5X_COMMIT}",
    ], check=True, env=env)
    subprocess.run([
        *install, "--no-deps", f"mt3 @ git+https://github.com/magenta/mt3@{MT3_COMMIT}",
    ], check=True, env=env)


def download_configs(root: Path) -> None:
    # Upstream supplies these in its checkout, but its wheels omit the gin files.
    root.mkdir(parents=True, exist_ok=True)
    for name, expected in GIN_CONFIGS.items():
        destination = root / name
        if destination.is_file() and hashlib.sha256(destination.read_bytes()).hexdigest() == expected:
            continue
        url = f"https://raw.githubusercontent.com/magenta/mt3/{MT3_COMMIT}/mt3/gin/{name}"
        with urlopen(url, timeout=30) as response:
            config = response.read()
        if hashlib.sha256(config).hexdigest() != expected:
            raise RuntimeError(f"The official MT3 configuration failed verification: {name}.")
        with NamedTemporaryFile(dir=root, delete=False) as staged:
            staged.write(config)
            staged.close()
            Path(staged.name).replace(destination)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runtime_dir", type=Path, help="private directory for Python dependencies and checkpoint")
    args = parser.parse_args()
    if sys.version_info[:2] != (3, 12):
        parser.error("Run this setup with Python 3.12.")
    root = args.runtime_dir.expanduser().resolve()
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    try:
        install_runtime(root)
        download_configs(root / "gin")
        download_checkpoint(root / "checkpoint")
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"MT3 setup failed: {error}\n")
    print(f"MT3 CPU runtime prepared at {root}.")


if __name__ == "__main__":
    main()
