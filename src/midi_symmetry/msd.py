"""Million Song Dataset join for LMD-matched files.

``match_scores.json`` from the LMD release maps MSD track ids to MIDI MD5s::

    {"TRRNARX128F4264AEB": {"cd3b9c8bb118575bcd712cffdba85fce": 0.70, ...}, ...}

(The inverse orientation, MIDI MD5 → MSD id, is also accepted.)

LMD-matched HDF5 files are the MSD per-track metadata, laid out the same
way as LMD-matched MIDI directories. Reading them requires optional
``h5py`` (``pip install midi-symmetry[datasets]``).
"""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from midi_symmetry.lmd import (
    h5_path_for_track,
    is_msd_track_id,
    midi_md5_from_path,
    msd_id_from_path,
    normalize_md5,
    normalize_msd_id,
)


@dataclass(frozen=True)
class MsdLink:
    msd_track_id: str | None
    midi_md5: str | None
    match_score: float | None
    artist: str | None = None
    title: str | None = None
    year: int | None = None
    release: str | None = None


class MatchScores:
    """Inverted index: MIDI MD5 → (msd_id, score) pairs, best first."""

    def __init__(self, midi_to_msd: dict[str, list[tuple[str, float]]]):
        self._midi_to_msd = midi_to_msd

    @classmethod
    def load(cls, path: Path) -> MatchScores:
        raw = json.loads(path.read_text())
        if not isinstance(raw, dict):
            raise ValueError(f"match_scores.json must be an object: {path}")
        return cls.from_mapping(raw)

    @classmethod
    def from_mapping(cls, raw: dict[str, Any]) -> MatchScores:
        midi_to_msd: dict[str, list[tuple[str, float]]] = {}
        if not raw:
            return cls(midi_to_msd)
        sample_key = next(iter(raw))
        msd_outer = is_msd_track_id(str(sample_key))
        for outer, inner in raw.items():
            if not isinstance(inner, dict):
                continue
            if msd_outer or is_msd_track_id(str(outer)):
                msd_id = normalize_msd_id(str(outer))
                for midi_key, score in inner.items():
                    md5 = normalize_md5(str(midi_key))
                    midi_to_msd.setdefault(md5, []).append((msd_id, float(score)))
            else:
                md5 = normalize_md5(str(outer))
                for msd_key, score in inner.items():
                    msd_id = normalize_msd_id(str(msd_key))
                    midi_to_msd.setdefault(md5, []).append((msd_id, float(score)))
        for md5, pairs in midi_to_msd.items():
            pairs.sort(key=lambda item: item[1], reverse=True)
        return cls(midi_to_msd)

    def pairs_for_md5(self, midi_md5: str) -> list[tuple[str, float]]:
        return list(self._midi_to_msd.get(normalize_md5(midi_md5), []))

    def best_for_md5(self, midi_md5: str) -> tuple[str, float] | None:
        pairs = self.pairs_for_md5(midi_md5)
        return pairs[0] if pairs else None

    def score(self, midi_md5: str, msd_id: str) -> float | None:
        want = normalize_msd_id(msd_id)
        for track, value in self.pairs_for_md5(midi_md5):
            if track == want:
                return value
        return None


def read_msd_h5(path: Path) -> dict[str, Any]:
    """Read artist/title/year/release from an MSD-style HDF5 file.

    Returns an empty dict if the file is missing, unreadable, or h5py is
    not installed.
    """
    if not path.is_file():
        return {}
    try:
        import h5py
    except ImportError:
        return {}
    try:
        with h5py.File(path, "r") as handle:
            meta = _row(handle, "metadata", "songs")
            musicbrainz = _row(handle, "musicbrainz", "songs")
            year_raw = musicbrainz.get("year", 0)
            try:
                year = int(year_raw)
            except (TypeError, ValueError):
                year = 0
            return {
                "artist": _as_str(meta.get("artist_name")),
                "title": _as_str(meta.get("title")),
                "release": _as_str(meta.get("release")),
                "year": year if year > 0 else None,
            }
    except OSError:
        return {}


def _row(handle: Any, group: str, dataset: str) -> dict[str, Any]:
    try:
        table = handle[group][dataset]
        row = table[0]
    except (KeyError, IndexError, TypeError):
        return {}
    names = getattr(row, "dtype", None)
    if names is not None and getattr(names, "names", None):
        return {key: row[key] for key in names.names}
    return {}


def _as_str(value: Any) -> str | None:
    if value is None:
        return None
    if isinstance(value, bytes):
        text = value.decode("utf-8", errors="replace")
    else:
        text = str(value)
    text = text.replace("\x00", "").strip()
    return text or None


def resolve_link(
    path: Path,
    *,
    match_scores: MatchScores | None = None,
    h5_root: Path | None = None,
) -> MsdLink:
    midi_md5 = midi_md5_from_path(path)
    msd_id = msd_id_from_path(path)
    match_score: float | None = None

    if match_scores is not None and midi_md5:
        if msd_id is not None:
            match_score = match_scores.score(midi_md5, msd_id)
        if msd_id is None:
            best = match_scores.best_for_md5(midi_md5)
            if best:
                msd_id, match_score = best

    artist = title = release = None
    year = None
    if h5_root is not None and msd_id is not None:
        meta = read_msd_h5(h5_path_for_track(h5_root, msd_id))
        artist = meta.get("artist")
        title = meta.get("title")
        release = meta.get("release")
        year = meta.get("year")

    return MsdLink(
        msd_track_id=msd_id,
        midi_md5=midi_md5,
        match_score=match_score,
        artist=artist,
        title=title,
        year=year,
        release=release,
    )


# Re-export path helpers used with HDF5 so callers can import from one place.
__all__ = [
    "MatchScores",
    "MsdLink",
    "h5_path_for_track",
    "is_midi_md5",
    "is_msd_track_id",
    "read_msd_h5",
    "resolve_link",
]
