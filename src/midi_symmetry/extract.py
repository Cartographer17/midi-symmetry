"""Extract song-level and time-window tables without re-parsing MIDI later.

Writes three files under ``out-dir``:

* ``songs.csv`` — identity, 15 scores, component symmetries, z-coords,
  controls (tempo/duration/density), contextual-breaking summaries, genre
* ``windows.csv`` — one row per time window
* ``exclusions.csv`` — corrupt files and metadata mismatches (never silent)

MIDI extraction is the expensive step; analyses A–I should read these tables.
"""

from __future__ import annotations

import csv
import json
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Sequence, TextIO

from midi_symmetry.analyze import ALL_METRIC_KEYS, analyze_midi
from midi_symmetry.lmd import LmdPaths, midi_md5_from_path, msd_id_from_path
from midi_symmetry.metadata import (
    attach_listening,
    aggregate_taste_profile,
    coverage_report,
    join_metadata,
    load_genre_table,
    load_popularity,
)
from midi_symmetry.msd import MatchScores, resolve_link
from midi_symmetry.popularity import load_summary_hotttnesss, merge_summary_hotttnesss, public_midi_path
from midi_symmetry.sample import (
    DEFAULT_SAMPLE_SEED,
    catalog_from_tar,
    catalog_from_tree,
    catalog_letter_diversity,
    extract_sample_from_tar,
    resolve_candidate_path,
    sample_jobs,
    stratified_sample,
    write_sample_plan,
    years_from_popularity,
)
from midi_symmetry.windows import WINDOW_COLUMNS

SONG_IDENTITY = (
    "song_id",
    "midi_path",
    "midi_rel",
    "midi_md5",
    "msd_track_id",
    "match_score",
    "subset",
    "artist",
    "title",
    "year",
    "release",
    "genre",
    "genre_source",
    "msd_song_id",
    "song_hotttnesss",
    "artist_hotttnesss",
    "artist_familiarity",
    "play_count",
    "n_listeners",
    "log_play_count",
)

CONTROL_FIELDS = (
    "duration_beats",
    "duration_seconds",
    "tempo_bpm",
    "n_notes",
    "n_pitched",
    "n_drum",
    "note_density_per_beat",
    "pitched_density_per_beat",
    "beats_per_bar",
)

COORD_FIELDS = ("R_s", "P_s", "R_b", "P_b")
COMPONENT_FIELDS = (
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "ioi_palindrome_symmetry",
    "pitch_transpositional_symmetry",
    "pitch_inversion_symmetry",
    "sequential_contour_symmetry",
)


def _song_id(msd_track_id: str | None, midi_md5: str | None, path: Path) -> str:
    return msd_track_id or midi_md5 or path.stem


def flatten_song(scores: Any, identity: dict[str, Any]) -> dict[str, Any]:
    row = dict(identity)
    row.update(scores.metric_values())
    details = scores.details or {}
    for block in ("components", "coords", "window_summary", "controls"):
        payload = details.get(block) or {}
        for key, value in payload.items():
            row[key] = value
    return row


def song_fieldnames(rows: Sequence[dict[str, Any]] | None = None) -> list[str]:
    preferred = list(SONG_IDENTITY) + list(ALL_METRIC_KEYS)
    extra_order = (
        list(COMPONENT_FIELDS)
        + list(COORD_FIELDS)
        + list(CONTROL_FIELDS)
        + [
            "n_windows",
            "window_span_beats",
            "contextual_event_threshold",
            "contextual_breaking_mean",
            "contextual_breaking_median",
            "contextual_breaking_max",
            "contextual_breaking_variance",
            "contextual_breaking_n_events",
            "contextual_breaking_breaking_duration_proportion",
            "contextual_breaking_strongest_event_location",
            "contextual_breaking_mean_event_spacing",
            "rhythm_contextual_breaking_mean",
            "rhythm_contextual_breaking_max",
            "rhythm_contextual_breaking_n_events",
            "rhythm_contextual_breaking_strongest_event_location",
            "pitch_contextual_breaking_mean",
            "pitch_contextual_breaking_max",
            "pitch_contextual_breaking_n_events",
            "pitch_contextual_breaking_strongest_event_location",
            "mean_established_pattern_confidence",
            "mean_rhythm_window_symmetry",
            "mean_pitch_window_symmetry",
        ]
    )
    seen = set(preferred)
    for key in extra_order:
        if key not in seen:
            preferred.append(key)
            seen.add(key)
    if rows:
        for row in rows:
            for key in row:
                if key not in seen:
                    preferred.append(key)
                    seen.add(key)
    return preferred


@dataclass
class ExtractSummary:
    scored: int = 0
    errors: int = 0
    windows: int = 0
    exclusions: int = 0
    mismatch_notes: list[str] = field(default_factory=list)


def _rel(path: Path, root: Path) -> str:
    try:
        return str(path.resolve().relative_to(root.resolve()))
    except ValueError:
        return path.name


def extract_tree(
    paths: LmdPaths,
    out_dir: Path,
    *,
    subset: str = "auto",
    limit: int | None = None,
    metadata: Path | None = None,
    genre: Path | None = None,
    skip_corrupt: bool = True,
    log: TextIO | None = None,
    sample_tracks: int | None = None,
    seed: int = DEFAULT_SAMPLE_SEED,
    max_midis_per_track: int = 1,
    archive: Path | None = None,
    listening: Path | None = None,
    summary_h5: Path | None = None,
) -> ExtractSummary:
    resolved = paths.resolved()
    trees = resolved.trees(subset)
    if not trees:
        raise FileNotFoundError("no LMD tree found for extract")
    out_dir.mkdir(parents=True, exist_ok=True)
    songs_path = out_dir / "songs.csv"
    windows_path = out_dir / "windows.csv"
    excl_path = out_dir / "exclusions.csv"
    log = log if log is not None else sys.stderr

    match_scores = MatchScores.load(resolved.match_scores) if resolved.match_scores else None
    popularity = load_popularity(metadata)
    genres = load_genre_table(genre)
    years = years_from_popularity(popularity)
    sample_plan = None
    jobs = None
    matched_root = resolved.matched
    archive_path = archive
    if archive_path is None and resolved.root is not None:
        candidate = resolved.root / "lmd_matched.tar.gz"
        if candidate.is_file():
            archive_path = candidate

    if sample_tracks:
        if matched_root is None:
            raise FileNotFoundError("stratified sample requires an LMD-matched tree (--lmd-matched)")
        matched_root.mkdir(parents=True, exist_ok=True)
        tree_catalog = catalog_from_tree(matched_root, match_scores, years=years) if matched_root.is_dir() else []
        diversity = catalog_letter_diversity(tree_catalog)
        n_tree_tracks = len({item.msd_track_id for item in tree_catalog})
        looks_like_prefix = diversity < 8 and n_tree_tracks >= 50
        use_tar = False
        if looks_like_prefix:
            if not (archive_path and archive_path.is_file()):
                raise FileNotFoundError(
                    "on-disk LMD-matched tree looks like a tar prefix "
                    f"({diversity} folder letters, {n_tree_tracks} tracks). "
                    "Pass --archive lmd_matched.tar.gz so the sample is drawn from the full matched frame."
                )
            print(
                f"extract: on-disk tree spans {diversity} folder letters; "
                f"listing {archive_path} for a full-frame sample",
                file=log,
            )
            catalog = catalog_from_tar(archive_path, match_scores, years=years)
            use_tar = True
        else:
            catalog = tree_catalog
        if not catalog:
            raise FileNotFoundError(
                "no LMD-matched MIDI files to sample; extract the archive or pass --archive"
            )
        sample_plan = stratified_sample(
            catalog,
            sample_tracks,
            seed=seed,
            max_midis_per_track=max_midis_per_track,
        )
        if use_tar and archive_path and archive_path.is_file():
            missing = [
                item
                for item in sample_plan.items
                if not resolve_candidate_path(item, matched_root).is_file()
            ]
            if missing:
                print(f"extract: pulling {len(missing)} sampled MIDI files from {archive_path}", file=log)
                extract_sample_from_tar(archive_path, matched_root, sample_plan, log=log)
        jobs = list(sample_jobs(sample_plan, matched_root))
        write_sample_plan(out_dir / "sample.json", sample_plan)
        print(
            f"extract: stratified sample N_tracks={sample_plan.n_tracks_selected} "
            f"N_midi={len(sample_plan.items)} frame={sample_plan.frame_tracks} seed={seed}",
            file=log,
        )

    if summary_h5 and summary_h5.is_file():
        wanted = None
        if sample_plan is not None:
            wanted = sample_plan.wanted_tracks()
        hot = load_summary_hotttnesss(summary_h5, wanted)
        n_hot = merge_summary_hotttnesss(popularity, hot)
        print(f"extract: song_hotttnesss from summary HDF5 for {n_hot} tracks", file=log)

    if listening and listening.is_file():
        if sample_plan is not None:
            song_ids = {
                str(popularity[track]["song_id"])
                for track in sample_plan.wanted_tracks()
                if track in popularity and popularity[track].get("song_id")
            }
        else:
            song_ids = {
                str(row["song_id"]) for row in popularity.values() if row.get("song_id")
            }
        print(f"extract: aggregating Taste Profile for {len(song_ids)} song_ids from {listening}", file=log)
        taste = aggregate_taste_profile(listening, song_ids or None)
        n_listen = attach_listening(popularity, taste)
        print(f"extract: Taste Profile matched {n_listen} tracks", file=log)

    summary = ExtractSummary()
    song_rows: list[dict[str, Any]] = []

    with windows_path.open("w", newline="") as win_handle, excl_path.open("w", newline="") as excl_handle:
        win_writer = csv.DictWriter(win_handle, fieldnames=list(WINDOW_COLUMNS), extrasaction="ignore")
        win_writer.writeheader()
        excl_writer = csv.DictWriter(
            excl_handle,
            fieldnames=["midi_path", "midi_md5", "msd_track_id", "reason", "detail"],
        )
        excl_writer.writeheader()

        job_iter = jobs if jobs is not None else _jobs(resolved, subset)
        for subset_name, root, midi_path in job_iter:
            if limit is not None and summary.scored + summary.errors >= limit:
                break
            if not midi_path.is_file():
                summary.errors += 1
                summary.exclusions += 1
                excl_writer.writerow(
                    {
                        "midi_path": public_midi_path(str(midi_path)),
                        "midi_md5": midi_md5_from_path(midi_path),
                        "msd_track_id": msd_id_from_path(midi_path),
                        "reason": "midi_not_on_disk",
                        "detail": "sampled path missing after archive extract",
                    }
                )
                continue
            link = resolve_link(midi_path, match_scores=match_scores, h5_root=resolved.h5)
            identity = {
                "song_id": _song_id(link.msd_track_id, link.midi_md5, midi_path),
                "midi_path": public_midi_path(str(midi_path.resolve())),
                "midi_rel": _rel(midi_path, root),
                "midi_md5": link.midi_md5 or midi_md5_from_path(midi_path),
                "msd_track_id": link.msd_track_id or msd_id_from_path(midi_path),
                "match_score": link.match_score,
                "subset": subset_name,
                "artist": link.artist,
                "title": link.title,
                "year": link.year,
                "release": link.release,
            }
            try:
                scores = analyze_midi(midi_path)
            except Exception as exc:  # noqa: BLE001
                if not skip_corrupt:
                    raise
                summary.errors += 1
                summary.exclusions += 1
                excl_writer.writerow(
                    {
                        "midi_path": public_midi_path(identity["midi_path"]),
                        "midi_md5": identity["midi_md5"],
                        "msd_track_id": identity["msd_track_id"],
                        "reason": "unreadable_midi",
                        "detail": f"{type(exc).__name__}: {exc}",
                    }
                )
                continue

            extra = {
                "song_id": identity["song_id"],
                "midi_path": identity["midi_path"],
                "msd_track_id": identity["msd_track_id"],
                "midi_md5": identity["midi_md5"],
            }
            # Re-attach identity onto windows (analyze_midi has no path context).
            windows = scores.details.get("windows") or []
            for row in windows:
                row.update(extra)
                if not row.get("song_id"):
                    row["song_id"] = identity["song_id"]
                win_writer.writerow({k: row.get(k) for k in WINDOW_COLUMNS})
            summary.windows += len(windows)

            song = flatten_song(scores, identity)
            song, notes = join_metadata(song, popularity=popularity, genre=genres)
            if listening and song.get("play_count") in (None, ""):
                notes.append("listening_unmatched")
            for note in notes:
                summary.mismatch_notes.append(note)
                summary.exclusions += 1
                excl_writer.writerow(
                    {
                        "midi_path": public_midi_path(identity["midi_path"]),
                        "midi_md5": identity["midi_md5"],
                        "msd_track_id": identity["msd_track_id"],
                        "reason": note,
                        "detail": "",
                    }
                )
            song_rows.append(song)
            summary.scored += 1
            if summary.scored % 25 == 0:
                print(f"extract: scored={summary.scored} errors={summary.errors}", file=log)

    fields = song_fieldnames(song_rows)
    with songs_path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for row in song_rows:
            writer.writerow({k: row.get(k) for k in fields})

    coverage = coverage_report(summary.scored, summary.mismatch_notes)
    coverage.update(_value_coverage(song_rows))
    manifest = {
        "scored": summary.scored,
        "errors": summary.errors,
        "n_windows": summary.windows,
        "exclusions": summary.exclusions,
        "coverage": coverage,
        "sampling": None if sample_plan is None else _sampling_manifest(sample_plan),
        "songs": str(songs_path),
        "windows_path": str(windows_path),
        "exclusions_path": str(excl_path),
        "notes": {
            "windows": "Equal-time form windows with contextual B_t = C_t * D(W_t, mean of priors).",
            "exclusions": "Corrupt MIDI and unmatched genre/popularity/listening ids; songs are still kept unless unreadable.",
            "sampling": (
                "If sampling is set, unique MSD tracks were drawn by stratified random sample "
                "from the LMD-matched frame (not a tar prefix)."
            ),
        },
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(
        f"extract done: scored={summary.scored} errors={summary.errors} "
        f"windows={summary.windows} exclusions={summary.exclusions} out={out_dir}",
        file=log,
    )
    return summary


def _value_coverage(rows: Sequence[dict[str, Any]]) -> dict[str, int]:
    keys = (
        "song_hotttnesss",
        "artist_hotttnesss",
        "artist_familiarity",
        "play_count",
        "n_listeners",
        "genre",
    )
    out: dict[str, int] = {}
    for key in keys:
        out[f"n_with_{key}"] = sum(1 for row in rows if row.get(key) not in (None, ""))
    tracks = {row.get("msd_track_id") for row in rows if row.get("msd_track_id")}
    out["n_unique_msd_tracks"] = len(tracks)
    return out


def _sampling_manifest(plan) -> dict[str, Any]:
    payload = plan.as_dict()
    payload.pop("items", None)
    payload["n_midi_selected"] = len(plan.items)
    payload["letters"] = sorted({item.msd_track_id[2] for item in plan.items})
    return payload


def _jobs(paths: LmdPaths, subset: str):
    from midi_symmetry.batch import iter_jobs

    return iter_jobs(paths, subset)


def run_cli(argv: Sequence[str] | None = None) -> int:
    import argparse

    parser = argparse.ArgumentParser(
        prog="midi-symmetry extract",
        description="Write song + window feature tables from a local LMD tree.",
    )
    parser.add_argument("--lmd-root", type=Path)
    parser.add_argument("--lmd-matched", type=Path)
    parser.add_argument("--lmd-full", type=Path)
    parser.add_argument("--match-scores", type=Path)
    parser.add_argument("--lmd-h5", type=Path)
    parser.add_argument("--subset", default="auto", choices=("auto", "matched", "full", "both"))
    parser.add_argument("--limit", type=int)
    parser.add_argument("--out-dir", type=Path, default=Path("analysis/features"))
    parser.add_argument("--metadata", type=Path, help="MSD track_metadata.db or popularity CSV")
    parser.add_argument("--genre", type=Path, help="tagtraum .cls or genre CSV keyed by track id")
    parser.add_argument(
        "--sample-tracks",
        type=int,
        metavar="N",
        help="stratified random sample of N unique MSD tracks (not a tar prefix)",
    )
    parser.add_argument("--seed", type=int, default=DEFAULT_SAMPLE_SEED)
    parser.add_argument(
        "--max-midis-per-track",
        type=int,
        default=1,
        help="MIDI files kept per sampled track (highest match_score first)",
    )
    parser.add_argument(
        "--archive",
        type=Path,
        help="lmd_matched.tar.gz used to list/extract sampled files when the on-disk tree is a prefix",
    )
    parser.add_argument(
        "--listening",
        type=Path,
        help="Taste Profile train_triplets.txt or .zip (user, song_id, play_count)",
    )
    parser.add_argument(
        "--summary-h5",
        type=Path,
        help="msd_summary_file.h5 for song_hotttnesss",
    )
    parser.add_argument("--strict", action="store_true")
    args = parser.parse_args(list(argv) if argv is not None else None)
    from midi_symmetry.lmd import merge_paths

    paths = merge_paths(
        LmdPaths.from_env(),
        root=args.lmd_root,
        matched=args.lmd_matched,
        full=args.lmd_full,
        match_scores=args.match_scores,
        h5=args.lmd_h5,
    )
    try:
        extract_tree(
            paths,
            args.out_dir,
            subset=args.subset,
            limit=args.limit,
            metadata=args.metadata,
            genre=args.genre,
            skip_corrupt=not args.strict,
            sample_tracks=args.sample_tracks,
            seed=args.seed,
            max_midis_per_track=args.max_midis_per_track,
            archive=args.archive,
            listening=args.listening,
            summary_h5=args.summary_h5,
        )
    except FileNotFoundError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    return 0
