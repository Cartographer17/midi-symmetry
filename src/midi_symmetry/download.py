"""Official Lakh MIDI Dataset mirrors and optional downloads.

Archives are multi-GB and are never committed. Prefer ``--list`` and
download only what you need onto a local disk.
"""

from __future__ import annotations

import argparse
import sys
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence

MIRROR = "http://hog.ee.columbia.edu/craffel/lmd"
PROJECT_URL = "https://colinraffel.com/projects/lmd/"
MSD_URL = "http://millionsongdataset.com/"


@dataclass(frozen=True)
class Artifact:
    key: str
    filename: str
    bytes: int
    description: str

    @property
    def url(self) -> str:
        return f"{MIRROR}/{self.filename}"

    @property
    def mib(self) -> float:
        return self.bytes / (1024 * 1024)

    @property
    def large(self) -> bool:
        return self.bytes > 50 * 1024 * 1024


ARTIFACTS: tuple[Artifact, ...] = (
    Artifact("matched", "lmd_matched.tar.gz", 1_407_072_670, "LMD-matched MIDIs (~45k, MSD layout)"),
    Artifact("full", "lmd_full.tar.gz", 1_768_163_879, "LMD-full MIDIs (~176k, MD5 names)"),
    Artifact("h5", "lmd_matched_h5.tar.gz", 6_635_217_072, "MSD HDF5 metadata for matched tracks"),
    Artifact("aligned", "lmd_aligned.tar.gz", 272_169_548, "LMD-aligned (optional)"),
    Artifact("match_scores", "match_scores.json", 7_237_036, "MIDI↔MSD match confidences"),
    Artifact("md5_to_paths", "md5_to_paths.json", 24_857_245, "Original filenames for LMD-full"),
    Artifact("clean_midi", "clean_midi.tar.gz", 0, "Clean MIDI subset with artist/title names"),
)


def get_artifact(key: str) -> Artifact:
    for item in ARTIFACTS:
        if item.key == key or item.filename == key:
            return item
    known = ", ".join(item.key for item in ARTIFACTS)
    raise KeyError(f"unknown LMD artifact {key!r}; expected one of: {known}")


def format_catalog() -> str:
    lines = [
        f"Lakh MIDI Dataset: {PROJECT_URL}",
        f"Million Song Dataset (metadata/features, not audio): {MSD_URL}",
        f"Primary mirror: {MIRROR}/",
        "",
        "Download only what you need. midi-symmetry does not commit these archives.",
        "Practical MIDI↔MSD bridge: LMD-matched + match_scores.json [+ lmd_matched_h5].",
        "",
        f"{'key':<14} {'size':>10}  file",
    ]
    for item in ARTIFACTS:
        size = f"{item.mib:,.0f} MiB" if item.bytes else "(see mirror)"
        lines.append(f"{item.key:<14} {size:>10}  {item.url}")
        lines.append(f"{'':<14} {'':>10}  {item.description}")
    lines.extend(
        [
            "",
            "Example:",
            "  export LMD_ROOT=$HOME/data/lmd",
            "  midi-symmetry --fetch-lmd match_scores --dest $LMD_ROOT",
            "  curl -L -o $LMD_ROOT/lmd_matched.tar.gz "
            f"{MIRROR}/lmd_matched.tar.gz",
            "  tar -xzf $LMD_ROOT/lmd_matched.tar.gz -C $LMD_ROOT",
        ]
    )
    return "\n".join(lines)


def download_artifact(artifact: Artifact, dest_dir: Path, *, force: bool = False) -> Path:
    dest_dir.mkdir(parents=True, exist_ok=True)
    target = dest_dir / artifact.filename
    if target.exists() and not force:
        return target
    tmp = target.with_suffix(target.suffix + ".part")
    urllib.request.urlretrieve(artifact.url, tmp)
    tmp.replace(target)
    return target


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="midi-symmetry --fetch-lmd",
        description="List or download Lakh MIDI Dataset artifacts from the official mirror.",
    )
    parser.add_argument(
        "artifact",
        nargs="*",
        help="Artifact keys to download (default: list only). Try match_scores.",
    )
    parser.add_argument("--dest", type=Path, default=Path("."), help="download directory")
    parser.add_argument("--force", action="store_true", help="overwrite existing files")
    parser.add_argument(
        "--yes",
        action="store_true",
        help="allow multi-GB downloads (matched/full/h5/aligned)",
    )
    parser.add_argument("--list", action="store_true", help="print the catalog and exit")
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)
    if args.list or not args.artifact:
        print(format_catalog())
        return 0
    for key in args.artifact:
        try:
            artifact = get_artifact(key)
        except KeyError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 2
        if artifact.large and not args.yes:
            print(
                f"error: {artifact.filename} is {artifact.mib:,.0f} MiB; "
                "re-run with --yes if you really want it, or download with curl.",
                file=sys.stderr,
            )
            return 2
        if artifact.bytes == 0 and not args.yes:
            print(
                f"error: size of {artifact.filename} is not pre-recorded; pass --yes to fetch.",
                file=sys.stderr,
            )
            return 2
        print(f"downloading {artifact.url} -> {args.dest / artifact.filename}", file=sys.stderr)
        path = download_artifact(artifact, args.dest, force=args.force)
        print(f"wrote {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
