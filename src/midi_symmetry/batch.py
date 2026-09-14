"""Batch-score MIDI trees (LMD-matched / LMD-full) into CSV or JSONL."""

from __future__ import annotations

import csv
import json
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable, TextIO

from midi_symmetry.analyze import ALL_METRIC_KEYS, analyze_midi
from midi_symmetry.lmd import LmdPaths, iter_midi_files
from midi_symmetry.msd import MatchScores, resolve_link

IDENTITY_FIELDS = (
    "midi_path",
    "midi_rel",
    "midi_md5",
    "msd_track_id",
    "match_score",
    "artist",
    "title",
    "year",
    "release",
    "subset",
    "error",
)
CSV_FIELDS = IDENTITY_FIELDS + ALL_METRIC_KEYS


@dataclass
class BatchSummary:
    scored: int = 0
    errors: int = 0
    skipped: int = 0
    total_seen: int = 0


def _load_resume_keys(output: Path, fmt: str) -> set[str]:
    if not output.is_file():
        return set()
    keys: set[str] = set()
    if fmt == "csv":
        with output.open(newline="") as handle:
            reader = csv.DictReader(handle)
            for row in reader:
                path = row.get("midi_path")
                if path:
                    keys.add(path)
        return keys
    with output.open() as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            try:
                row = json.loads(line)
            except json.JSONDecodeError:
                continue
            path = row.get("midi_path")
            if path:
                keys.add(str(path))
    return keys


def _record(
    path: Path,
    root: Path,
    subset: str,
    *,
    match_scores: MatchScores | None,
    h5_root: Path | None,
    scores: dict[str, float | int] | None,
    error: str | None,
) -> dict[str, Any]:
    link = resolve_link(path, match_scores=match_scores, h5_root=h5_root)
    try:
        rel = str(path.resolve().relative_to(root.resolve()))
    except ValueError:
        rel = path.name
    row: dict[str, Any] = {
        "midi_path": str(path.resolve()),
        "midi_rel": rel,
        "midi_md5": link.midi_md5,
        "msd_track_id": link.msd_track_id,
        "match_score": link.match_score,
        "artist": link.artist,
        "title": link.title,
        "year": link.year,
        "release": link.release,
        "subset": subset,
        "error": error,
    }
    for key in ALL_METRIC_KEYS:
        row[key] = None if scores is None else scores.get(key)
    return row


def _write_row(handle: TextIO, row: dict[str, Any], fmt: str, writer: csv.DictWriter | None) -> None:
    if fmt == "csv":
        assert writer is not None
        writer.writerow(row)
    else:
        handle.write(json.dumps(row, ensure_ascii=False) + "\n")
    handle.flush()


def iter_jobs(paths: LmdPaths, subset: str) -> Iterable[tuple[str, Path, Path]]:
    trees = paths.trees(subset)
    for subset_name, root in trees:
        for midi_path in iter_midi_files(root):
            yield subset_name, root, midi_path


def run_batch(
    paths: LmdPaths,
    output: Path,
    *,
    subset: str = "auto",
    fmt: str = "jsonl",
    limit: int | None = None,
    resume: bool = False,
    skip_corrupt: bool = True,
    progress_every: int = 25,
    log: TextIO | None = None,
) -> BatchSummary:
    resolved = paths.resolved()
    trees = resolved.trees(subset)
    if not trees:
        raise FileNotFoundError(
            "no LMD tree found; set --lmd-matched / --lmd-full / --lmd-root "
            "or LMD_ROOT / LMD_MATCHED / LMD_FULL"
        )
    missing = [f"{name}={root}" for name, root in trees if not root.is_dir()]
    if missing:
        raise FileNotFoundError("LMD tree(s) not found: " + ", ".join(missing))
    fmt = fmt.lower()
    if fmt not in {"jsonl", "csv"}:
        raise ValueError(f"unsupported batch format: {fmt}")

    match_scores = MatchScores.load(resolved.match_scores) if resolved.match_scores else None
    h5_root = resolved.h5
    done = _load_resume_keys(output, fmt) if resume else set()
    output.parent.mkdir(parents=True, exist_ok=True)
    mode = "a" if resume and output.exists() else "w"
    summary = BatchSummary()
    log = log if log is not None else sys.stderr

    with output.open(mode, newline="" if fmt == "csv" else None) as handle:
        writer: csv.DictWriter | None = None
        if fmt == "csv":
            writer = csv.DictWriter(handle, fieldnames=list(CSV_FIELDS), extrasaction="ignore")
            if mode == "w" or handle.tell() == 0:
                writer.writeheader()

        for subset_name, root, midi_path in iter_jobs(resolved, subset):
            summary.total_seen += 1
            key = str(midi_path.resolve())
            if key in done:
                summary.skipped += 1
                continue
            if limit is not None and summary.scored + summary.errors >= limit:
                break
            scores_map: dict[str, float | int] | None = None
            error: str | None = None
            try:
                scores_map = analyze_midi(midi_path).metric_values()
            except Exception as exc:  # noqa: BLE001 — skip-corrupt batch
                error = f"{type(exc).__name__}: {exc}"
                if not skip_corrupt:
                    raise
                summary.errors += 1
            else:
                summary.scored += 1
            row = _record(
                midi_path,
                root,
                subset_name,
                match_scores=match_scores,
                h5_root=h5_root,
                scores=scores_map,
                error=error,
            )
            _write_row(handle, row, fmt, writer)
            done.add(key)
            finished = summary.scored + summary.errors
            if progress_every and finished % progress_every == 0:
                print(
                    f"lmd batch: scored={summary.scored} errors={summary.errors} "
                    f"skipped={summary.skipped}",
                    file=log,
                )

    print(
        f"lmd batch done: scored={summary.scored} errors={summary.errors} "
        f"skipped={summary.skipped} output={output}",
        file=log,
    )
    return summary
