#!/usr/bin/env python3
"""Stage the existing MIDI engine and a relocatable CPython 3.12 for Linux."""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
from importlib.metadata import distribution
from pathlib import Path
from tempfile import TemporaryDirectory


def runtime_paths(executable: Path) -> tuple[Path, Path]:
    info = subprocess.check_output(
        [str(executable), "-I", "-B", "-c", (
            "import json, platform, sys, sysconfig; "
            "print(json.dumps([sys.platform, platform.machine(), sys.version_info[:2], "
            "sys.executable, sysconfig.get_path('stdlib')]))"
        )],
        text=True,
    )
    system, arch, version, binary, stdlib = json.loads(info)
    if (system, arch, version) != ("linux", "x86_64", [3, 12]):
        raise ValueError("Choose a relocatable Linux x86-64 CPython 3.12 runtime.")
    return Path(binary).resolve(), Path(stdlib)


def stage_dependency(name: str, destination: Path) -> None:
    package = distribution(name)
    for relative in package.files or ():
        # Wheel metadata may also list an installed console script outside site-packages.
        if ".." in relative.parts or "__pycache__" in relative.parts or relative.is_absolute():
            continue
        source = package.locate_file(relative)
        if source.is_file():
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)


def stage_engine(app: Path, runtime: Path, repository: Path) -> None:
    if not (app / "app.R").is_file():
        raise ValueError(f"Shiny app.R is missing from {app}")
    final = app / "engine"
    if final.exists():
        raise ValueError(f"The engine is already staged in {final}. Use a fresh app directory.")
    binary, stdlib = runtime_paths(runtime)

    with TemporaryDirectory(prefix="midi-engine-", dir=app) as temporary:
        engine = Path(temporary) / "engine"
        stdlib_target = engine / "lib" / "python3.12"
        shutil.copytree(stdlib, stdlib_target, ignore=shutil.ignore_patterns(
            "site-packages", "__pycache__", "idlelib", "tkinter", "test", "tests", "ensurepip", "config-*"
        ))
        executable = engine / "bin" / "python3.12"
        executable.parent.mkdir()
        shutil.copy2(binary, executable)
        site_packages = stdlib_target / "site-packages"
        shutil.copytree(repository / "src" / "midi_symmetry", site_packages / "midi_symmetry",
                        ignore=shutil.ignore_patterns("__pycache__"))
        for dependency in ("mido", "packaging"):
            stage_dependency(dependency, site_packages)

        # Bundle assembly and the host may use different service accounts.
        # The outer staging directory remains private on the build machine.
        engine.chmod(0o755)
        for path in engine.rglob("*"):
            path.chmod(0o755 if path.is_dir() else 0o644)
        executable.chmod(0o755)

        smoke_output = Path(temporary) / "upload-check"
        subprocess.run([
            str(executable), "-I", "-B", "-m", "midi_symmetry", "state-export",
            str(repository / "samples" / "symmetric.mid"), "--out-dir", str(smoke_output),
        ], cwd=app, check=True)
        for name in ("song.csv", "states.csv", "transitions.csv", "manifest.json"):
            if not (smoke_output / name).is_file():
                raise RuntimeError(f"The staged MIDI engine produced no {name}.")
        engine.rename(final)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-dir", type=Path, required=True, help="Fresh copy of the shiny/ app")
    parser.add_argument("--runtime-python", type=Path, required=True, help="Relocatable Linux CPython 3.12 executable")
    args = parser.parse_args()
    try:
        stage_engine(args.app_dir.resolve(), args.runtime_python.resolve(), Path(__file__).resolve().parents[1])
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Could not stage MIDI processing: {error}")


if __name__ == "__main__":
    main()
