#!/usr/bin/env python3
"""Backfill newer window histories for the exact LMD-matched reference extract."""

from __future__ import annotations

import argparse
import csv
import fcntl
import gzip
import hashlib
import io
import json
import os
import tarfile
import time
from collections import Counter
from concurrent.futures import FIRST_COMPLETED, ProcessPoolExecutor, wait
from pathlib import Path, PurePosixPath
from tempfile import TemporaryDirectory

import midi_symmetry
from midi_symmetry.notes import parse_midi
from midi_symmetry.state_export import STATE_N_WINDOWS, safe_song_id
from midi_symmetry.symmetry_state import analyze_state_series
from midi_symmetry.timing import classify_timing_source, timing_note
from midi_symmetry.validation.io import write_csv

ARCHIVE_SOURCE = "http://hog.ee.columbia.edu/craffel/lmd/lmd_matched.tar.gz"
SCHEMA_VERSION = 1
INDEX_COLUMNS = ("midi_md5", "status", "detail", "timing_source", "timing_note", "n_states", "n_transitions")


def read_reference(songs_path: Path) -> tuple[dict[str, str], dict[str, str], int]:
    """Map hash to a canonical track ID, and permitted archive path to hash."""
    tracks: dict[str, str] = {}
    members: dict[str, str] = {}
    assignments = 0
    with songs_path.open(encoding="utf-8-sig", newline="") as handle:
        rows = csv.DictReader(handle)
        if not {"song_id", "midi_path", "midi_md5"}.issubset(rows.fieldnames or ()):
            raise ValueError("Reference CSV must contain song_id, midi_path, and midi_md5.")
        for row in rows:
            assignments += 1
            digest, track = row["midi_md5"].lower(), row["song_id"]
            member = row["midi_path"]
            parts = PurePosixPath(member).parts
            if (
                not track or len(digest) != 32 or any(ch not in "0123456789abcdef" for ch in digest)
                or not parts or parts[0] != "lmd_matched" or ".." in parts
                or parts[-1] != f"{digest}.mid" or member != "/".join(parts)
            ):
                raise ValueError(f"Invalid MIDI identity at reference CSV row {assignments + 1}.")
            tracks.setdefault(digest, track)
            members[member] = digest
    if not tracks:
        raise ValueError("Reference CSV has no track assignments.")
    return tracks, members, assignments


def atomic_json(path: Path, row: dict) -> None:
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(row, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def result_row(digest: str, status: str, detail: str = "", **fields) -> dict:
    return {
        "midi_md5": digest, "status": status, "detail": detail,
        "timing_source": "", "timing_note": "", "n_states": 0, "n_transitions": 0, **fields,
    }


def short_error(error: Exception) -> str:
    return " ".join(str(error).split())[:300] or type(error).__name__


def analyze_one(path: Path, digest: str, song_id: str, item_dir: Path, member: str) -> dict:
    """Run the state-export state/transition pipeline without the song-level job."""
    try:
        try:
            performance = parse_midi(path)
        except Exception as error:
            result = result_row(digest, "failed", f"Could not parse the verified MIDI: {short_error(error)}")
        else:
            notes = list(performance.notes)
            try:
                states, transitions = analyze_state_series(
                    notes, beats_per_bar=performance.beats_per_bar,
                    n_windows=STATE_N_WINDOWS, song_id=safe_song_id(song_id),
                )
            except Exception as error:
                result = result_row(digest, "failed", f"State analysis failed: {short_error(error)}")
            else:
                if not states or not transitions:
                    result = result_row(digest, "failed", "At least two MIDI notes are needed for state analysis.")
                else:
                    source = classify_timing_source(path)
                    for name, rows in (("states", states), ("transitions", transitions)):
                        partial = item_dir / f"{name}.tmp"
                        write_csv(partial, rows)
                        partial.replace(item_dir / f"{name}.csv")
                    result = result_row(
                        digest, "ready", timing_source=source, timing_note=timing_note(source),
                        n_states=len(states), n_transitions=len(transitions),
                    )
        result["archive_member"] = member
        atomic_json(item_dir / "result.json", result)
        return result
    finally:
        path.unlink(missing_ok=True)


def restore_progress(items: Path, tracks: dict[str, str], retry_failed: bool) -> dict[str, dict]:
    retained: dict[str, dict] = {}
    for digest in tracks:
        directory = items / digest
        marker = directory / "result.json"
        if not marker.exists():
            continue
        row = json.loads(marker.read_text(encoding="utf-8"))
        if row["midi_md5"] != digest:
            raise ValueError(f"Progress record has an unexpected hash: {marker}.")
        if row["status"] == "ready" and all((directory / filename).is_file() for filename in ("states.csv", "transitions.csv")):
            retained[digest] = row
        elif row["status"] == "failed" and not retry_failed:
            retained[digest] = row
    return retained


def copy_and_hash(archive: tarfile.TarFile, member: tarfile.TarInfo, path: Path) -> str:
    digest = hashlib.md5()
    source = archive.extractfile(member)
    if source is None:
        raise tarfile.ReadError(f"Could not read archive member {member.name}.")
    with source, path.open("wb") as destination:
        for block in iter(lambda: source.read(256 * 1024), b""):
            digest.update(block)
            destination.write(block)
    return digest.hexdigest()


def backfill(archive_path: Path, work: Path, tracks: dict[str, str], members: dict[str, str],
             workers: int, retry_failed: bool) -> dict[str, dict]:
    items = work / "items"
    items.mkdir(exist_ok=True)
    results = restore_progress(items, tracks, retry_failed)
    pending = set(tracks) - results.keys()
    if not pending:
        return results
    print(f"Restored {len(results):,} results. Searching the archive for {len(pending):,} MIDI hashes.", flush=True)
    in_flight = set()
    mismatches: dict[str, str] = {}
    started = last_update = time.monotonic()
    scanned = 0

    def harvest() -> None:
        done, _ = wait(in_flight, return_when=FIRST_COMPLETED)
        for future in done:
            row = future.result()
            results[row["midi_md5"]] = row
            in_flight.remove(future)

    with TemporaryDirectory(prefix="pending-midi-", dir=work) as temporary, ProcessPoolExecutor(max_workers=workers) as pool:
        raw_dir = Path(temporary)
        with tarfile.open(archive_path, mode="r|gz", bufsize=1024 * 1024) as archive:
            for member in archive:
                scanned += 1
                now = time.monotonic()
                if now - last_update >= 15:
                    print(f"{len(results):,}/{len(tracks):,} histories finished, {scanned:,} archive entries scanned, {now - started:.0f}s elapsed.", flush=True)
                    last_update = now
                member_name = member.name.removeprefix("./")
                digest = members.get(member_name)
                if digest not in pending or not member.isfile():
                    continue
                raw_path = raw_dir / f"{digest}.mid"
                actual = copy_and_hash(archive, member, raw_path)
                if actual != digest:
                    mismatches[digest] = f"Archive member {member_name} has MD5 {actual}."
                    raw_path.unlink()
                    continue
                item_dir = items / digest
                item_dir.mkdir(exist_ok=True)
                pending.remove(digest)
                in_flight.add(pool.submit(analyze_one, raw_path, digest, tracks[digest], item_dir, member_name))
                if len(in_flight) >= 2 * workers:
                    harvest()
                if not pending:
                    break
        while in_flight:
            harvest()

    for digest in pending:
        if digest in mismatches:
            results[digest] = result_row(digest, "failed", mismatches[digest])
        else:
            results[digest] = result_row(digest, "missing", "No recorded reference path was found in the archive.")
    return results


def write_aggregate(destination: Path, items: Path, ready: list[dict], kind: str) -> None:
    fields: dict[str, None] = {"midi_md5": None}
    for result in ready:
        source = items / result["midi_md5"] / f"{kind}.csv"
        with source.open(encoding="utf-8", newline="") as handle:
            fields.update(dict.fromkeys(csv.DictReader(handle).fieldnames or ()))

    with destination.open("wb") as output, gzip.GzipFile(fileobj=output, mode="wb", mtime=0) as gz:
        with io.TextIOWrapper(gz, encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=list(fields), lineterminator="\n")
            writer.writeheader()
            for result in ready:
                digest = result["midi_md5"]
                with (items / digest / f"{kind}.csv").open(encoding="utf-8", newline="") as source:
                    rows = list(csv.DictReader(source))
                    if len(rows) != result[f"n_{kind}"]:
                        raise ValueError(f"Invalid {kind} row count in progress files for {digest}.")
                    writer.writerows({**row, "midi_md5": digest} for row in rows)


def source_fingerprint() -> str:
    source_root = Path(midi_symmetry.__file__).resolve().parent
    digest = hashlib.sha256()
    for source in sorted(source_root.rglob("*.py")):
        digest.update(source.relative_to(source_root).as_posix().encode() + b"\0" + source.read_bytes() + b"\0")
    return digest.hexdigest()


def write_release(out: Path, work: Path, results: dict[str, dict], config: dict, archive: Path, assignments: int) -> None:
    rows = [results[digest] for digest in sorted(results)]
    ready = [row for row in rows if row["status"] == "ready"]
    counts = dict(Counter(row["status"] for row in rows))
    out.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="reference-release-", dir=out.parent) as temporary:
        staged = Path(temporary) / "release"
        staged.mkdir()
        for kind in ("states", "transitions"):
            write_aggregate(staged / f"reference-{kind}.csv.gz", work / "items", ready, kind)
        with (staged / "reference-history-index.csv").open("w", encoding="utf-8", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=INDEX_COLUMNS, extrasaction="ignore", lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
        atomic_json(staged / "reference-history-provenance.json", {
            **config, "archive_source": ARCHIVE_SOURCE, "archive_bytes": archive.stat().st_size,
            "package_version": midi_symmetry.__version__, "track_assignments": assignments,
            "distinct_midi_hashes": len(rows), "statuses": counts,
            "state_rows": sum(row["n_states"] for row in ready),
            "transition_rows": sum(row["n_transitions"] for row in ready),
        })
        if out.exists():
            raise FileExistsError(f"Choose a new output directory: {out}")
        staged.rename(out)
    print(f"Published locally to {out}. Results by MIDI hash: {counts}.", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", required=True, type=Path, help="complete official lmd_matched.tar.gz")
    parser.add_argument("--songs", required=True, type=Path, help="scored reference songs.csv")
    parser.add_argument("--work-dir", required=True, type=Path, help="private directory for resumable progress")
    parser.add_argument("--out-dir", required=True, type=Path, help="new directory for the final backfilled tables")
    parser.add_argument("--workers", type=int, default=min(4, os.cpu_count() or 1))
    parser.add_argument("--retry-failed", action="store_true", help="retry hashes that failed state analysis")
    args = parser.parse_args()
    if args.workers < 1:
        parser.error("--workers must be at least one")
    archive, songs, work, out = (p.resolve() for p in (args.archive, args.songs, args.work_dir, args.out_dir))
    if not archive.is_file() or not songs.is_file() or out.exists():
        parser.error("Provide an existing archive and songs CSV, and choose a new output directory.")

    work.mkdir(parents=True, exist_ok=True, mode=0o700)
    config = {
        "schema_version": SCHEMA_VERSION, "state_windows": STATE_N_WINDOWS,
        "engine_source_sha256": source_fingerprint(),
        "reference_songs_sha256": hashlib.sha256(songs.read_bytes()).hexdigest(),
    }
    try:
        with (work / ".lock").open("a", encoding="utf-8") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            config_path = work / "configuration.json"
            if config_path.exists() and json.loads(config_path.read_text(encoding="utf-8")) != config:
                raise ValueError("This work directory belongs to a different reference extract or engine. Choose a new directory.")
            atomic_json(config_path, config)
            tracks, members, assignments = read_reference(songs)
            results = backfill(archive, work, tracks, members, args.workers, args.retry_failed)
            write_release(out, work, results, config, archive, assignments)
    except (OSError, ValueError, tarfile.TarError) as error:
        parser.exit(1, f"Backfill could not complete: {error}\n")


if __name__ == "__main__":
    main()
