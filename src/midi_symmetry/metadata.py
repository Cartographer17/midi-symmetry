"""Join optional genre / listening metadata onto song rows.

Genre: tagtraum MSD majority labels (``msd_tagtraum_cd2.cls``).
Popularity: existing Echo Nest fields from SQLite / CSV / JSON.
Listening: Taste Profile triplets are ~3 GiB and are not required;
if a small ``play_count`` column is present in a CSV, it is joined.

Mismatches are recorded, never silently dropped.
"""

from __future__ import annotations

from pathlib import Path
from typing import Any, Iterable

from midi_symmetry.lmd import is_msd_track_id, normalize_msd_id
from midi_symmetry.popularity import load_popularity_table


def _read_text_maybe_zip(path: Path) -> str:
    if path.suffix.lower() == ".zip":
        import zipfile

        with zipfile.ZipFile(path) as zf:
            names = [n for n in zf.namelist() if n.lower().endswith((".cls", ".txt", ".tsv", ".csv"))]
            if not names:
                names = zf.namelist()
            return zf.read(names[0]).decode("utf-8", errors="replace")
    return path.read_text(encoding="utf-8", errors="replace")


def load_tagtraum_cls(path: Path) -> dict[str, dict[str, Any]]:
    """Parse a tagtraum ``.cls`` file: track_id, majority genre, optional extras."""
    text = _read_text_maybe_zip(path)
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
            "genre_source": "tagtraum",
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
        row.setdefault("genre", None)
        return row, notes
    track = normalize_msd_id(str(track))
    row["msd_track_id"] = track
    if popularity:
        pop = popularity.get(track)
        if not pop:
            notes.append("popularity_unmatched")
        else:
            for key in ("song_hotttnesss", "artist_hotttnesss", "artist_familiarity", "year"):
                if row.get(key) in (None, "") and pop.get(key) is not None:
                    row[key] = pop.get(key)
            if not row.get("artist") and pop.get("artist"):
                row["artist"] = pop.get("artist")
            if not row.get("title") and pop.get("title"):
                row["title"] = pop.get("title")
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
