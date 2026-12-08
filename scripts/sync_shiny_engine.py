#!/usr/bin/env python3
"""Copy src/midi_symmetry into shiny/engine so the published app is self-contained.

shinyapps.io installs the shiny/ directory. It does not see the repository src/ tree.
Run this after engine edits. CI runs it with --check and fails if the copy drifted.
"""

from __future__ import annotations

import filecmp
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "src" / "midi_symmetry"
DEST = ROOT / "shiny" / "engine" / "midi_symmetry"
SKIP_DIR_NAMES = {"__pycache__", ".pytest_cache"}
SKIP_SUFFIXES = {".pyc", ".pyo"}


def tracked_files(root: Path) -> dict[Path, Path]:
    found: dict[Path, Path] = {}
    if not root.exists():
        return found
    for path in root.rglob("*"):
        if not path.is_file():
            continue
        if any(part in SKIP_DIR_NAMES for part in path.parts):
            continue
        if path.suffix in SKIP_SUFFIXES:
            continue
        found[path.relative_to(root)] = path
    return found


def drift() -> list[str]:
    src_files = tracked_files(SRC)
    dest_files = tracked_files(DEST)
    problems: list[str] = []
    for rel in sorted(set(src_files) | set(dest_files)):
        src = src_files.get(rel)
        dest = dest_files.get(rel)
        if src is None:
            problems.append(f"extra {rel.as_posix()}")
        elif dest is None:
            problems.append(f"missing {rel.as_posix()}")
        elif not filecmp.cmp(src, dest, shallow=False):
            problems.append(f"differs {rel.as_posix()}")
    return problems


def sync() -> None:
    if DEST.exists():
        shutil.rmtree(DEST)
    DEST.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(
        SRC,
        DEST,
        ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "*.pyo", ".pytest_cache"),
    )


def main() -> int:
    check = "--check" in sys.argv[1:]
    if not SRC.is_dir():
        print(f"missing source tree {SRC}", file=sys.stderr)
        return 1
    if check:
        problems = drift()
        if problems:
            print("shiny/engine/midi_symmetry is out of date with src/midi_symmetry.", file=sys.stderr)
            print("Run: python scripts/sync_shiny_engine.py", file=sys.stderr)
            for item in problems[:40]:
                print(f"  {item}", file=sys.stderr)
            if len(problems) > 40:
                print(f"  ... {len(problems) - 40} more", file=sys.stderr)
            return 1
        print("shiny/engine/midi_symmetry matches src/midi_symmetry")
        return 0
    sync()
    print(f"copied {SRC} -> {DEST}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
