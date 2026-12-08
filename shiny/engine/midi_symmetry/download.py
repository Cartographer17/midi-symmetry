"""Official Lakh MIDI Dataset mirrors and optional downloads.

Archives are multi-GB and are never committed. Prefer ``--list`` and
download only what you need onto a local disk.
"""

from __future__ import annotations

import argparse
import gzip
import sys
import tarfile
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
    base_url: str = MIRROR

    @property
    def url(self) -> str:
        return f"{self.base_url.rstrip('/')}/{self.filename}"

    @property
    def mib(self) -> float:
        return self.bytes / (1024 * 1024)

    @property
    def large(self) -> bool:
        return self.bytes > 50 * 1024 * 1024


MSD_ADDITIONAL = "http://millionsongdataset.com/sites/default/files/AdditionalFiles"
MSD_CHALLENGE = "http://millionsongdataset.com/sites/default/files/challenge"

ARTIFACTS: tuple[Artifact, ...] = (
    Artifact("matched", "lmd_matched.tar.gz", 1_407_072_670, "LMD-matched MIDIs (~45k, MSD layout)"),
    Artifact("full", "lmd_full.tar.gz", 1_768_163_879, "LMD-full MIDIs (~176k, MD5 names)"),
    Artifact("h5", "lmd_matched_h5.tar.gz", 6_635_217_072, "MSD HDF5 metadata for matched tracks"),
    Artifact("aligned", "lmd_aligned.tar.gz", 272_169_548, "LMD-aligned (optional)"),
    Artifact("match_scores", "match_scores.json", 7_237_036, "MIDI↔MSD match confidences"),
    Artifact("md5_to_paths", "md5_to_paths.json", 24_857_245, "Original filenames for LMD-full"),
    Artifact("clean_midi", "clean_midi.tar.gz", 0, "Clean MIDI subset with artist/title names"),
    Artifact(
        "track_metadata",
        "track_metadata.db",
        746_180_608,
        "MSD SQLite: artist_hotttnesss, artist_familiarity, year (1M tracks)",
        base_url=MSD_ADDITIONAL,
    ),
    Artifact(
        "tagtraum_cd2",
        "msd_tagtraum_cd2.cls.zip",
        1_500_000,
        "tagtraum MSD majority genre labels (zipped .cls, track_id → genre)",
        base_url="https://www.tagtraum.com/genres",
    ),
    Artifact(
        "tagtraum_cd2c",
        "msd_tagtraum_cd2c.cls.zip",
        1_200_000,
        "tagtraum MSD consensus genre labels (fewer, higher-agreement tags)",
        base_url="https://www.tagtraum.com/genres",
    ),
    Artifact(
        "taste_profile",
        "train_triplets.txt.zip",
        512_137_572,
        "Echo Nest Taste Profile train triplets (user, song_id, play_count). Uncompressed ~3 GiB; do not commit.",
        base_url=MSD_CHALLENGE,
    ),
    Artifact(
        "msd_summary",
        "msd_summary_file.h5",
        316_104_481,
        "MSD summary HDF5 for all ~1M tracks, including song_hotttnesss when present",
        base_url=MSD_ADDITIONAL,
    ),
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
        "Practical MIDI↔MSD bridge: LMD-matched + match_scores.json + track_metadata.db.",
        "Song-level listening: taste_profile (triplets). Song hotttnesss: msd_summary HDF5.",
        "Genre: tagtraum_cd2 (majority) has broader coverage than tagtraum_cd2c (consensus).",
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


def _safe_member_name(name: str) -> Path | None:
    path = Path(name.replace("\\", "/"))
    if path.is_absolute() or ".." in path.parts:
        return None
    return path


def stream_extract_tar_gz(
    url: str,
    dest: Path,
    *,
    suffixes: Sequence[str],
    max_files: int,
    log=sys.stderr,
) -> list[Path]:
    """Download a remote .tar.gz only far enough to extract ``max_files`` members."""
    dest.mkdir(parents=True, exist_ok=True)
    suffixes_l = tuple(s.lower() for s in suffixes)
    extracted: list[Path] = []
    request = urllib.request.Request(url, headers={"User-Agent": "midi-symmetry/0.4"})
    print(f"streaming {url} until {max_files} files {suffixes_l}", file=log)
    with urllib.request.urlopen(request) as response:
        with gzip.GzipFile(fileobj=response) as gz:
            with tarfile.open(fileobj=gz, mode="r|") as tar:
                for member in tar:
                    if not member.isfile():
                        continue
                    rel = _safe_member_name(member.name)
                    if rel is None:
                        continue
                    if not str(rel).lower().endswith(suffixes_l):
                        continue
                    try:
                        tar.extract(member, dest, filter="data")
                    except TypeError:
                        tar.extract(member, dest)
                    extracted.append(dest / rel)
                    if len(extracted) % 50 == 0:
                        print(f"  extracted {len(extracted)}/{max_files}", file=log)
                    if len(extracted) >= max_files:
                        break
    print(f"extracted {len(extracted)} files under {dest}", file=log)
    return extracted


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="midi-symmetry fetch-lmd",
        description="List or download Lakh MIDI / MSD artifacts from official mirrors.",
    )
    parser.add_argument(
        "artifact",
        nargs="*",
        help="Artifact keys (match_scores, track_metadata, matched, ...).",
    )
    parser.add_argument("--dest", type=Path, default=Path("."), help="download / extract directory")
    parser.add_argument("--force", action="store_true", help="overwrite existing files")
    parser.add_argument(
        "--yes",
        action="store_true",
        help="allow multi-GB full-archive downloads",
    )
    parser.add_argument(
        "--max-files",
        type=int,
        metavar="N",
        help="stream-extract at most N MIDI/HDF5 files from a .tar.gz (partial slice)",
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
        if args.max_files:
            suffixes = (".h5", ".hdf5") if key == "h5" else (".mid", ".midi")
            paths = stream_extract_tar_gz(
                artifact.url,
                args.dest,
                suffixes=suffixes,
                max_files=args.max_files,
            )
            print(f"extracted {len(paths)} files")
            continue
        if artifact.large and not args.yes:
            print(
                f"error: {artifact.filename} is {artifact.mib:,.0f} MiB; "
                "re-run with --yes for the full archive, or --max-files N for a slice.",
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
