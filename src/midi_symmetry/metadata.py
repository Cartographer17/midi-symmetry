"""Join optional genre / listening metadata onto song rows.

Genre: tagtraum MSD majority labels (``msd_tagtraum_cd2.cls``).
Popularity: Echo Nest fields from SQLite / CSV / JSON / MSD summary HDF5.
Listening: Echo Nest Taste Profile triplets (user, song_id, play_count).
The ~3 GiB uncompressed dump is never committed; stream the zip.

Mismatches are recorded, never silently dropped.
"""

from __future__ import annotations

import math
from collections import defaultdict
from io import TextIOWrapper
from pathlib import Path
from typing import Any, Iterable

from midi_symmetry.lmd import is_msd_track_id, normalize_msd_id
from midi_symmetry.popularity import load_popularity_table

LISTENING_FIELDS = ("play_count", "n_listeners", "log_play_count")


def _read_text_maybe_zip(path: Path) -> str:
    if path.suffix.lower() == ".zip":
        import zipfile

        with zipfile.ZipFile(path) as zf:
            names = [n for n in zf.namelist() if n.lower().endswith((".cls", ".txt", ".tsv", ".csv"))]
            if not names:
                names = zf.namelist()
            return zf.read(names[0]).decode("utf-8", errors="replace")
    return path.read_text(encoding="utf-8", errors="replace")


def _tagtraum_source(path: Path) -> str:
    name = path.name.lower()
    if "cd2c" in name:
        return "tagtraum_cd2c"
    if "cd2" in name:
        return "tagtraum_cd2"
    return "tagtraum"


def load_tagtraum_cls(path: Path) -> dict[str, dict[str, Any]]:
    """Parse a tagtraum ``.cls`` file: track_id, majority genre, optional extras."""
    text = _read_text_maybe_zip(path)
    source = _tagtraum_source(path)
    out: dict[str, dict[str, Any]] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.replace(",", "\t").split("\t")
        if len(parts) == 1:
            parts = line.split()
        track = parts[0].strip()
        if not is_msd_track_id(track):
            continue
        genre = parts[1].strip() if len(parts) > 1 else None
        extra = parts[2].strip() if len(parts) > 2 else None
        out[normalize_msd_id(track)] = {
            "genre": genre or None,
            "genre_source": source,
            "genre_extra": extra,
        }
    return out


def load_genre_table(path: Path | None) -> dict[str, dict[str, Any]]:
    if path is None:
        return {}
    suffix = path.suffix.lower()
    if suffix == ".zip":
        return load_tagtraum_cls(path)
    if suffix in {".cls", ".txt", ".tsv"}:
        return load_tagtraum_cls(path)
    if suffix == ".csv":
        import csv

        out: dict[str, dict[str, Any]] = {}
        with path.open(newline="") as handle:
            for row in csv.DictReader(handle):
                track = row.get("msd_track_id") or row.get("track_id")
                if not track or not is_msd_track_id(track):
                    continue
                out[normalize_msd_id(track)] = {
                    "genre": row.get("genre") or row.get("majority_genre"),
                    "genre_source": row.get("genre_source") or "csv",
                    "genre_extra": row.get("tags") or row.get("top_tag"),
                }
        return out
    return load_tagtraum_cls(path)


def aggregate_taste_profile(
    path: Path,
    song_ids: set[str] | None = None,
) -> dict[str, dict[str, Any]]:
    """Stream Taste Profile triplets to ``song_id → {play_count, n_listeners}``.

    Official file is ``train_triplets.txt`` (optionally zipped): 
    ``user_id<TAB>song_id<TAB>play_count``. Does not load the ~3 GiB text into RAM.
    """
    play: dict[str, int] = defaultdict(int)
    listeners: dict[str, int] = defaultdict(int)
    wanted = song_ids
    for user, song, count in _iter_triplets(path):
        if wanted is not None and song not in wanted:
            continue
        play[song] += count
        listeners[song] += 1
        _ = user
    return {
        song: {
            "play_count": play[song],
            "n_listeners": listeners[song],
            "log_play_count": math.log1p(play[song]),
        }
        for song in play
    }


def _iter_triplets(path: Path):
    if path.suffix.lower() == ".zip":
        import zipfile

        with zipfile.ZipFile(path) as zf:
            names = [n for n in zf.namelist() if n.lower().endswith(".txt")] or zf.namelist()
            with zf.open(names[0]) as raw:
                yield from _parse_triplet_lines(TextIOWrapper(raw, encoding="utf-8", errors="replace"))
        return
    with path.open(encoding="utf-8", errors="replace") as handle:
        yield from _parse_triplet_lines(handle)


def _parse_triplet_lines(lines: Iterable[str]):
    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t") if "\t" in line else line.split(",")
        if len(parts) < 3:
            continue
        song = parts[1].strip()
        try:
            count = int(float(parts[2]))
        except (TypeError, ValueError):
            continue
        if not song:
            continue
        yield parts[0].strip(), song, count


def attach_listening(
    popularity: dict[str, dict[str, Any]],
    taste: dict[str, dict[str, Any]],
) -> int:
    """Copy Taste Profile aggregates onto popularity rows via ``song_id``."""
    filled = 0
    for row in popularity.values():
        song = row.get("song_id") or row.get("msd_song_id")
        if not song:
            continue
        stats = taste.get(str(song))
        if not stats:
            continue
        row["play_count"] = stats.get("play_count")
        row["n_listeners"] = stats.get("n_listeners")
        row["log_play_count"] = stats.get("log_play_count")
        filled += 1
    return filled


def join_metadata(
    row: dict[str, Any],
    *,
    popularity: dict[str, dict[str, Any]] | None = None,
    genre: dict[str, dict[str, Any]] | None = None,
) -> tuple[dict[str, Any], list[str]]:
    """Fill popularity/genre onto a song row. Return (row, mismatch notes)."""
    notes: list[str] = []
    track = row.get("msd_track_id")
    if not track:
        notes.append("no_msd_track_id")
        row.setdefault("song_hotttnesss", None)
        row.setdefault("artist_hotttnesss", None)
        row.setdefault("artist_familiarity", None)
        row.setdefault("play_count", None)
        row.setdefault("n_listeners", None)
        row.setdefault("log_play_count", None)
        row.setdefault("genre", None)
        return row, notes
    track = normalize_msd_id(str(track))
    row["msd_track_id"] = track
    if popularity:
        pop = popularity.get(track)
        if not pop:
            notes.append("popularity_unmatched")
        else:
            for key in (
                "song_hotttnesss",
                "artist_hotttnesss",
                "artist_familiarity",
                "year",
                "play_count",
                "n_listeners",
                "log_play_count",
                "song_id",
            ):
                if row.get(key) in (None, "") and pop.get(key) is not None:
                    row[key] = pop.get(key)
            if row.get("msd_song_id") in (None, "") and pop.get("song_id"):
                row["msd_song_id"] = pop.get("song_id")
            if not row.get("artist") and pop.get("artist"):
                row["artist"] = pop.get("artist")
            if not row.get("title") and pop.get("title"):
                row["title"] = pop.get("title")
            if row.get("play_count") is not None and row.get("log_play_count") in (None, ""):
                try:
                    row["log_play_count"] = math.log1p(float(row["play_count"]))
                except (TypeError, ValueError):
                    pass
    if genre:
        g = genre.get(track)
        if not g:
            notes.append("genre_unmatched")
            row.setdefault("genre", None)
            row.setdefault("genre_source", None)
        else:
            row["genre"] = g.get("genre")
            row["genre_source"] = g.get("genre_source")
            row["genre_extra"] = g.get("genre_extra")
    else:
        row.setdefault("genre", None)
    return row, notes


def coverage_report(
    n_songs: int,
    notes: Iterable[str],
) -> dict[str, int]:
    counts: dict[str, int] = {}
    for note in notes:
        counts[note] = counts.get(note, 0) + 1
    counts["n_songs"] = n_songs
    return counts


def load_popularity(path: Path | None) -> dict[str, dict[str, Any]]:
    if path is None:
        return {}
    return load_popularity_table(path)
