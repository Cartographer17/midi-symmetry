"""Lakh MIDI Dataset (LMD) layout, config, and file walking.

LMD-matched follows Million Song Dataset track-ID directories::

    lmd_matched/A/A/B/TRAABVM128F92CA9DC/<md5>.mid

LMD-full is keyed by MIDI MD5::

    lmd_full/c/<32-hex-md5>.mid

Paths can be set by CLI flags or environment variables: ``LMD_ROOT``,
``LMD_MATCHED``, ``LMD_FULL``, ``LMD_MATCH_SCORES``, ``LMD_H5`` / ``MSD_H5``.
"""

from __future__ import annotations

import os
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Iterator

MIDI_SUFFIXES = {".mid", ".midi"}
MSD_TRACK_RE = re.compile(r"^TR[A-Z0-9]{16}$", re.IGNORECASE)
MD5_RE = re.compile(r"^[0-9a-f]{32}$", re.IGNORECASE)

ENV_ROOT = "LMD_ROOT"
ENV_MATCHED = "LMD_MATCHED"
ENV_FULL = "LMD_FULL"
ENV_MATCH_SCORES = "LMD_MATCH_SCORES"
ENV_H5 = "LMD_H5"
ENV_H5_ALIAS = "MSD_H5"


def is_msd_track_id(value: str) -> bool:
    return bool(MSD_TRACK_RE.match(value.strip()))


def is_midi_md5(value: str) -> bool:
    return bool(MD5_RE.match(value.strip()))


def normalize_msd_id(value: str) -> str:
    return value.strip().upper()


def normalize_md5(value: str) -> str:
    return value.strip().lower()


def msd_id_from_path(path: Path) -> str | None:
    """Return the MSD track id encoded in an LMD-matched path, if any."""
    for part in path.parts:
        if is_msd_track_id(part):
            return normalize_msd_id(part)
    return None


def midi_md5_from_path(path: Path) -> str | None:
    """LMD files are named by MD5 checksum; also accept any 32-hex stem."""
    stem = path.stem
    if is_midi_md5(stem):
        return normalize_md5(stem)
    return None


def msd_id_to_matched_subpath(msd_id: str) -> Path:
    track = normalize_msd_id(msd_id)
    if not is_msd_track_id(track):
        raise ValueError(f"not an MSD track id: {msd_id}")
    return Path(track[2]) / track[3] / track[4] / track


def h5_path_for_track(h5_root: Path, msd_id: str) -> Path:
    track = normalize_msd_id(msd_id)
    return h5_root.joinpath(*msd_id_to_matched_subpath(track).parts[:-1], f"{track}.h5")


def iter_midi_files(root: Path) -> Iterator[Path]:
    if not root.is_dir():
        return
    for path in sorted(root.rglob("*")):
        if path.is_file() and path.suffix.lower() in MIDI_SUFFIXES:
            yield path


@dataclass
class LmdPaths:
    root: Path | None = None
    matched: Path | None = None
    full: Path | None = None
    match_scores: Path | None = None
    h5: Path | None = None

    @classmethod
    def from_env(cls, environ: dict[str, str] | None = None) -> LmdPaths:
        env = environ if environ is not None else os.environ
        root = _optional_path(env.get(ENV_ROOT))
        h5 = _optional_path(env.get(ENV_H5)) or _optional_path(env.get(ENV_H5_ALIAS))
        return cls(
            root=root,
            matched=_optional_path(env.get(ENV_MATCHED)),
            full=_optional_path(env.get(ENV_FULL)),
            match_scores=_optional_path(env.get(ENV_MATCH_SCORES)),
            h5=h5,
        )

    def resolved(self) -> LmdPaths:
        """Fill matched/full/json/h5 from ``root`` when those dirs exist."""
        matched = self.matched
        full = self.full
        scores = self.match_scores
        h5 = self.h5
        if self.root is not None:
            if matched is None:
                candidate = self.root / "lmd_matched"
                matched = candidate if candidate.is_dir() else None
            if full is None:
                candidate = self.root / "lmd_full"
                full = candidate if candidate.is_dir() else None
            if scores is None:
                candidate = self.root / "match_scores.json"
                scores = candidate if candidate.is_file() else None
            if h5 is None:
                for name in ("lmd_matched_h5", "lmd_matched_metadata", "msd_h5"):
                    candidate = self.root / name
                    if candidate.is_dir():
                        h5 = candidate
                        break
        return LmdPaths(
            root=self.root,
            matched=matched,
            full=full,
            match_scores=scores,
            h5=h5,
        )

    def trees(self, subset: str) -> list[tuple[str, Path]]:
        """Return (subset_name, directory) pairs to walk."""
        resolved = self.resolved()
        wanted = subset.lower()
        out: list[tuple[str, Path]] = []
        if wanted in {"matched", "both", "auto"} and resolved.matched is not None:
            out.append(("matched", resolved.matched))
        if wanted in {"full", "both"} and resolved.full is not None:
            out.append(("full", resolved.full))
        if wanted == "auto" and not out and resolved.full is not None:
            out.append(("full", resolved.full))
        return out


def _optional_path(value: str | None) -> Path | None:
    if value is None or value.strip() == "":
        return None
    return Path(value).expanduser()


def merge_paths(
    base: LmdPaths,
    *,
    root: Path | None = None,
    matched: Path | None = None,
    full: Path | None = None,
    match_scores: Path | None = None,
    h5: Path | None = None,
) -> LmdPaths:
    return LmdPaths(
        root=root if root is not None else base.root,
        matched=matched if matched is not None else base.matched,
        full=full if full is not None else base.full,
        match_scores=match_scores if match_scores is not None else base.match_scores,
        h5=h5 if h5 is not None else base.h5,
    )
