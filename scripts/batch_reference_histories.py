#!/usr/bin/env python3
"""Build reference state and transition histories, one run per MIDI hash.

Reads shiny/data/songs.csv, extracts the listed LMD-matched files from
lmd_matched.tar.gz, and runs export_one_midi once per distinct midi_md5.
Results are copied onto every MSD track assignment that shares that hash.
"""

from __future__ import annotations

import csv
import gzip
import json
import os
import subprocess
import sys
import traceback
from concurrent.futures import ProcessPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SONGS = ROOT / "shiny" / "data" / "songs.csv"
TAR = Path(os.environ.get("LMD_MATCHED_TAR", "/home/ubuntu/data/lmd/lmd_matched.tar.gz"))
EXTRACT_ROOT = Path(os.environ.get("LMD_EXTRACT_ROOT", "/home/ubuntu/data/lmd/extracted"))
WORK = Path(os.environ.get("REF_HISTORY_WORK", "/home/ubuntu/data/lmd/reference-histories"))
OUT_DIR = ROOT / "shiny" / "data" / "reference_histories"
LMD_URL = "http://hog.ee.columbia.edu/craffel/lmd/lmd_matched.tar.gz"


def git_commit() -> str:
    try:
        return subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
        ).strip()
    except (OSError, subprocess.CalledProcessError):
        return "unknown"


def load_assignments() -> list[dict[str, str]]:
    with SONGS.open(newline="") as handle:
        return list(csv.DictReader(handle))


def unique_files(rows: list[dict[str, str]]) -> list[dict[str, str]]:
    seen: dict[str, dict[str, str]] = {}
    for row in rows:
        digest = (row.get("midi_md5") or "").strip()
        if not digest or digest in seen:
            continue
        seen[digest] = {
            "midi_md5": digest,
            "midi_path": (row.get("midi_path") or "").strip(),
            "title": (row.get("title") or "").strip(),
        }
    return list(seen.values())


def extract_needed(files: list[dict[str, str]]) -> None:
    EXTRACT_ROOT.mkdir(parents=True, exist_ok=True)
    missing = []
    for item in files:
        dest = EXTRACT_ROOT / item["midi_path"]
        if not dest.is_file():
            missing.append(item["midi_path"])
    if not missing:
        return
    list_path = WORK / "members.txt"
    list_path.write_text("\n".join(missing) + "\n")
    subprocess.check_call(
        ["tar", "-xzf", str(TAR), "-C", str(EXTRACT_ROOT), "-T", str(list_path)],
    )


def write_table(path: Path, rows: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fields: list[str] = []
    seen = set()
    for row in rows:
        for key in row:
            if key not in seen:
                seen.add(key)
                fields.append(key)
    with gzip.open(path, "wt", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            writer.writerow({key: row.get(key, "") for key in fields})


def clone_rows(rows: list[dict], song_id: str, midi_md5: str) -> list[dict]:
    cloned = []
    for row in rows:
        out = dict(row)
        out["song_id"] = song_id
        out["midi_md5"] = midi_md5
        cloned.append(out)
    return cloned


def process_one(item: dict[str, str]) -> dict:
    sys.path.insert(0, str(ROOT / "src"))
    from midi_symmetry.state_export import StateExportError, export_one_midi

    digest = item["midi_md5"]
    source = EXTRACT_ROOT / item["midi_path"]
    if not source.is_file():
        return {
            "midi_md5": digest,
            "ok": False,
            "reason": "missing file",
            "midi_path": item["midi_path"],
        }
    out_dir = WORK / "one" / digest
    try:
        exported = export_one_midi(
            source,
            out_dir,
            song_id=digest,
            display_name=item["title"] or digest,
        )
        return {
            "midi_md5": digest,
            "ok": True,
            "states": exported["states"],
            "transitions": exported["transitions"],
            "midi_path": item["midi_path"],
        }
    except StateExportError as exc:
        return {
            "midi_md5": digest,
            "ok": False,
            "reason": str(exc),
            "midi_path": item["midi_path"],
        }
    except Exception as exc:  # noqa: BLE001
        return {
            "midi_md5": digest,
            "ok": False,
            "reason": f"parse error: {exc}",
            "midi_path": item["midi_path"],
        }


def main() -> int:
    sys.path.insert(0, str(ROOT / "src"))
    from midi_symmetry import __version__

    WORK.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    checkpoint = WORK / "checkpoint.jsonl"
    done: dict[str, dict] = {}
    if checkpoint.exists():
        with checkpoint.open() as handle:
            for line in handle:
                if not line.strip():
                    continue
                record = json.loads(line)
                done[record["midi_md5"]] = record

    assignments = load_assignments()
    by_hash: dict[str, list[dict[str, str]]] = {}
    for row in assignments:
        digest = (row.get("midi_md5") or "").strip()
        by_hash.setdefault(digest, []).append(row)
    files = unique_files(assignments)
    print(f"tracks={len(assignments)} hashes={len(files)} already={len(done)}", flush=True)
    if not TAR.is_file():
        print(f"missing archive {TAR}", flush=True)
        return 1
    extract_needed(files)

    pending = [item for item in files if item["midi_md5"] not in done]
    workers = int(os.environ.get("REF_HISTORY_WORKERS", "4"))
    print(f"pending={len(pending)} workers={workers}", flush=True)
    finished = len(done)
    with checkpoint.open("a") as handle:
        with ProcessPoolExecutor(max_workers=workers) as pool:
            futures = [pool.submit(process_one, item) for item in pending]
            for future in as_completed(futures):
                record = future.result()
                handle.write(json.dumps(record) + "\n")
                handle.flush()
                done[record["midi_md5"]] = record
                finished += 1
                if finished % 25 == 0 or not record["ok"]:
                    print(
                        f"{finished}/{len(files)} {record['midi_md5']} "
                        f"{'ok' if record['ok'] else record.get('reason')}",
                        flush=True,
                    )

    states: list[dict] = []
    transitions: list[dict] = []
    failures: list[dict] = []
    processed_hashes = 0
    for digest, record in done.items():
        tracks = by_hash.get(digest, [])
        if not record.get("ok"):
            reason = record.get("reason") or "not processed"
            for track in tracks:
                failures.append(
                    {
                        "song_id": track.get("song_id") or track.get("msd_track_id") or "",
                        "midi_md5": digest,
                        "title": track.get("title") or "",
                        "reason": reason,
                    }
                )
            continue
        processed_hashes += 1
        for track in tracks:
            song_id = track.get("song_id") or track.get("msd_track_id") or ""
            states.extend(clone_rows(record["states"], song_id, digest))
            transitions.extend(clone_rows(record["transitions"], song_id, digest))

    write_table(OUT_DIR / "states.csv.gz", states)
    write_table(OUT_DIR / "transitions.csv.gz", transitions)
    fail_path = OUT_DIR / "failures.csv"
    with fail_path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=["song_id", "midi_md5", "title", "reason"])
        writer.writeheader()
        writer.writerows(failures)
    provenance = {
        "product": "reference state and transition histories",
        "engine": "midi_symmetry.state_export.export_one_midi",
        "engine_version": __version__,
        "git_commit": git_commit(),
        "created_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "lmd_source": LMD_URL,
        "lmd_archive": TAR.name,
        "n_track_assignments": len(assignments),
        "n_distinct_midi_hashes": len(files),
        "n_processed_hashes": processed_hashes,
        "n_failed_hashes": len(files) - processed_hashes,
        "n_failed_track_assignments": len(failures),
        "n_state_rows": len(states),
        "n_transition_rows": len(transitions),
        "n_windows": 8,
        "note": (
            "One engine run per distinct MIDI hash. "
            "Rows are copied onto every MSD track assignment that shares that hash. "
            "windows.csv remains the older production-window product."
        ),
    }
    (OUT_DIR / "provenance.json").write_text(json.dumps(provenance, indent=2) + "\n")
    print(json.dumps(provenance, indent=2), flush=True)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception:
        traceback.print_exc()
        raise
