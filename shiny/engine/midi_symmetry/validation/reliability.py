"""Same-song / multi-MIDI reliability (modest sample; do not hide poor ICC)."""

from __future__ import annotations

import json
import math
import random
import tarfile
import urllib.request
from collections import defaultdict
from pathlib import Path
from typing import Any, Iterable

from midi_symmetry.analyze import ALL_METRIC_KEYS, analyze_midi
from midi_symmetry.download import MIRROR
from midi_symmetry.lmd import midi_md5_from_path, msd_id_from_path, msd_id_to_matched_subpath
from midi_symmetry.notes import Note
from midi_symmetry.statsutil import pearson_r, spearman_rho
from midi_symmetry.validation.constants import MAJOR_FEATURES, VALIDATION_SEED
from midi_symmetry.validation.notesutil import clone
from midi_symmetry.validation.scoring import score_notes
from midi_symmetry.validation.synthetic import (
    example_exact_motif,
    example_perfect_aaaa,
    example_regular_then_break,
    example_verse_chorus,
)

RELIABILITY_FEATURES = tuple(
    key
    for key in MAJOR_FEATURES
    if key
    not in {
        "variance_breaking_strength",
    }
)


def transcription_noise(notes: list[Note], rng: random.Random, amount: float = 0.08) -> list[Note]:
    """Cheap 'another MIDI realization': small timing / pitch / duration jitter."""
    out = []
    for note in notes:
        onset = max(0.0, note.onset + rng.gauss(0.0, amount * 0.15))
        dur = max(0.05, note.duration * (1.0 + rng.gauss(0.0, amount)))
        pitch = note.pitch
        if (not note.is_drum) and rng.random() < amount * 0.25:
            pitch = note.pitch + rng.choice([-1, 1])
        vel = min(127, max(1, int(note.velocity + rng.gauss(0.0, 6))))
        out.append(clone(note, pitch=pitch, onset=onset, duration=dur, velocity=vel))
    return sorted(out, key=lambda n: (n.onset, n.pitch))


def synthetic_multirealization_rows(
    *,
    n_realizations: int = 5,
    seed: int = VALIDATION_SEED,
) -> list[dict[str, Any]]:
    rng = random.Random(seed)
    sources = {
        "perfect_aaaa": example_perfect_aaaa,
        "exact_motif": example_exact_motif,
        "verse_chorus": example_verse_chorus,
        "regular_then_break": example_regular_then_break,
    }
    rows = []
    for song, builder in sources.items():
        base = builder()
        for i in range(n_realizations):
            notes = transcription_noise(base, rng, amount=0.06 + 0.02 * i)
            scored = score_notes(notes)
            row = {
                "source": "synthetic_transcription_noise",
                "msd_track_id": f"SYN_{song}",
                "midi_md5": f"{song}_{i}",
                "match_score": 1.0 - 0.05 * i,
                "realization": i,
                "song": song,
            }
            for key in ALL_METRIC_KEYS:
                row[key] = scored.get(key)
            for key in (
                "ioi_palindrome_symmetry",
                "sequential_contour_symmetry",
                "melodic_transposition_symmetry",
                "melodic_inversion_symmetry",
                "R_s",
                "P_s",
                "contextual_breaking_mean",
                "contextual_breaking_max",
                "mean_established_pattern_confidence",
            ):
                row[key] = scored.get(key)
            rows.append(row)
    return rows


def icc1(groups: list[list[float]]) -> dict[str, float | None]:
    """Unbalanced one-way ICC(1): (BMS - WMS) / (BMS + (k0-1) WMS)."""
    groups = [[float(x) for x in g] for g in groups if len(g) >= 1]
    groups = [g for g in groups if len(g) >= 2] or groups
    n = len(groups)
    if n < 2:
        return {"icc": None, "n_groups": float(n), "n_obs": 0.0, "k0": None, "within_var": None, "between_var": None}
    ns = [len(g) for g in groups]
    N = sum(ns)
    grand = sum(sum(g) for g in groups) / N
    ssb = sum(len(g) * (sum(g) / len(g) - grand) ** 2 for g in groups)
    ssw = sum(sum((x - sum(g) / len(g)) ** 2 for x in g) for g in groups)
    dfb = n - 1
    dfw = N - n
    if dfb <= 0 or dfw <= 0:
        return {"icc": None, "n_groups": float(n), "n_obs": float(N), "k0": None, "within_var": None, "between_var": None}
    bms = ssb / dfb
    wms = ssw / dfw
    k0 = (N - sum(k * k for k in ns) / N) / dfb
    denom = bms + (k0 - 1.0) * wms
    icc = (bms - wms) / denom if denom else None
    within = ssw / N
    between = ssb / N
    return {
        "icc": icc,
        "n_groups": float(n),
        "n_obs": float(N),
        "k0": k0,
        "within_var": within,
        "between_var": between,
        "bms": bms,
        "wms": wms,
    }


def cv(values: list[float]) -> float | None:
    if len(values) < 2:
        return None
    mean = sum(values) / len(values)
    if abs(mean) < 1e-12:
        return None
    var = sum((x - mean) ** 2 for x in values) / len(values)
    return math.sqrt(var) / abs(mean)


def reliability_table(rows: list[dict[str, Any]], *, group_key: str = "msd_track_id") -> list[dict[str, Any]]:
    groups: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for row in rows:
        gid = row.get(group_key)
        if gid:
            groups[str(gid)].append(row)
    multi = {k: v for k, v in groups.items() if len(v) >= 2}
    out = []
    for feature in RELIABILITY_FEATURES:
        grouped = []
        for items in multi.values():
            vals = [item.get(feature) for item in items]
            nums = [float(v) for v in vals if isinstance(v, (int, float)) and math.isfinite(float(v))]
            if len(nums) >= 2:
                grouped.append(nums)
        stats = icc1(grouped)
        cvs = [cv(g) for g in grouped]
        cvs_f = [c for c in cvs if c is not None]
        # Same-song pairwise |diff| vs random between-song pairs.
        same_diffs = []
        song_means = []
        for g in grouped:
            song_means.append(sum(g) / len(g))
            for i in range(len(g)):
                for j in range(i + 1, len(g)):
                    same_diffs.append(abs(g[i] - g[j]))
        between_diffs = []
        for i in range(len(song_means)):
            for j in range(i + 1, len(song_means)):
                between_diffs.append(abs(song_means[i] - song_means[j]))
        mean_same = sum(same_diffs) / len(same_diffs) if same_diffs else None
        mean_between = sum(between_diffs) / len(between_diffs) if between_diffs else None
        ratio = (mean_between / mean_same) if mean_same and mean_same > 1e-12 and mean_between is not None else None
        same_sorted = sorted(same_diffs)
        median_same = same_sorted[len(same_sorted) // 2] if same_sorted else None
        firsts, seconds = [], []
        for g in grouped:
            if len(g) >= 2:
                firsts.append(g[0])
                seconds.append(g[1])
        rank_stab = spearman_rho(firsts, seconds) if len(firsts) >= 3 else None
        pair = pairwise_correlations(
            [item for items in multi.values() for item in items],
            feature,
        )
        out.append(
            {
                "feature": feature,
                "n_songs": stats["n_groups"],
                "n_midis": stats["n_obs"],
                "icc": stats["icc"],
                "within_var": stats["within_var"],
                "between_var": stats["between_var"],
                "mean_within_cv": (sum(cvs_f) / len(cvs_f) if cvs_f else None),
                "mean_abs_diff_same_song": mean_same,
                "median_abs_diff_same_song": median_same,
                "mean_abs_diff_between_song": mean_between,
                "between_over_within_absdiff": ratio,
                "rank_stability": rank_stab,
                "same_song_r": pair.get("same_song_r"),
                "diff_song_r": pair.get("diff_song_r"),
                "same_gt_between": (False if ratio is None else ratio > 1.0),
                "hypothesis_same_much_closer": (False if ratio is None else ratio > 1.5),
            }
        )
    return out


def attach_match_scores(items: list[dict[str, Any]], match_scores: dict[str, dict[str, float]]) -> list[dict[str, Any]]:
    """Fill match_score from the official JSON when streaming omitted it."""
    out = []
    for item in items:
        row = dict(item)
        if row.get("match_score") is None:
            track = str(row.get("msd_track_id") or "")
            md5 = str(row.get("midi_md5") or "")
            row["match_score"] = (match_scores.get(track) or {}).get(md5)
        out.append(row)
    return out


def cap_midis_per_track(items: list[dict[str, Any]], max_midis: int = 4) -> list[dict[str, Any]]:
    by_track: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for item in items:
        by_track[str(item["msd_track_id"])].append(item)
    kept = []
    for track, rows in by_track.items():
        rows = sorted(
            rows,
            key=lambda r: (
                -(float(r["match_score"]) if isinstance(r.get("match_score"), (int, float)) else -1.0),
                str(r.get("midi_md5") or ""),
            ),
        )
        kept.extend(rows[:max_midis])
    return kept


def high_vs_low_match(
    rows: list[dict[str, Any]],
    *,
    feature: str = "overall_rhythmic_symmetry",
    split: float | None = None,
) -> dict[str, Any]:
    """Does higher match_score improve same-song reliability?"""
    by_song: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for row in rows:
        if row.get("msd_track_id"):
            by_song[str(row["msd_track_id"])].append(row)
    song_means = []
    prepared = []
    for items in by_song.values():
        if len(items) < 2:
            continue
        scores = [item.get("match_score") for item in items]
        nums = [float(s) for s in scores if isinstance(s, (int, float))]
        if not nums:
            continue
        mean_m = sum(nums) / len(nums)
        vals = [float(item[feature]) for item in items if isinstance(item.get(feature), (int, float))]
        if len(vals) < 2:
            continue
        song_means.append(mean_m)
        prepared.append((mean_m, vals))
    if not prepared:
        return {
            "feature": feature,
            "split_match_score": split,
            "high_icc": None,
            "low_icc": None,
            "n_high_songs": 0,
            "n_low_songs": 0,
        }
    if split is None:
        ordered = sorted(song_means)
        split = ordered[len(ordered) // 2]
    high, low = [], []
    for mean_m, vals in prepared:
        (high if mean_m >= split else low).append(vals)
    return {
        "feature": feature,
        "split_match_score": split,
        "split_rule": "median of per-song mean match_score" if split is not None else "fixed",
        "high_icc": icc1(high).get("icc"),
        "low_icc": icc1(low).get("icc"),
        "n_high_songs": len(high),
        "n_low_songs": len(low),
    }


def pairwise_correlations(rows: list[dict[str, Any]], feature: str) -> dict[str, float | None]:
    """Random MIDI-pair correlations: same song vs different songs."""
    by_song: dict[str, list[float]] = defaultdict(list)
    for row in rows:
        val = row.get(feature)
        sid = row.get("msd_track_id")
        if sid and isinstance(val, (int, float)):
            by_song[str(sid)].append(float(val))
    same_a, same_b = [], []
    for vals in by_song.values():
        if len(vals) < 2:
            continue
        # Use first two realizations as a pair.
        same_a.append(vals[0])
        same_b.append(vals[1])
    songs = list(by_song)
    diff_a, diff_b = [], []
    for i in range(0, len(songs) - 1, 2):
        a = by_song[songs[i]]
        b = by_song[songs[i + 1]]
        if a and b:
            diff_a.append(a[0])
            diff_b.append(b[0])
    return {
        "same_song_r": pearson_r(same_a, same_b),
        "diff_song_r": pearson_r(diff_a, diff_b),
        "n_same_pairs": float(len(same_a)),
        "n_diff_pairs": float(len(diff_a)),
    }


def _load_match_scores(path: Path) -> dict[str, dict[str, float]]:
    raw = json.loads(path.read_text())
    out: dict[str, dict[str, float]] = {}
    for track, midis in raw.items():
        if isinstance(midis, dict) and len(midis) >= 2:
            out[track] = {str(k): float(v) for k, v in midis.items()}
    return out


def sample_multi_tracks(
    match_scores: dict[str, dict[str, float]],
    *,
    n_tracks: int = 40,
    max_midis: int = 4,
    seed: int = VALIDATION_SEED,
) -> list[tuple[str, list[tuple[str, float]]]]:
    rng = random.Random(seed)
    eligible = [(t, sorted(ms.items(), key=lambda kv: (-kv[1], kv[0]))) for t, ms in match_scores.items() if len(ms) >= 2]
    rng.shuffle(eligible)
    picked = []
    for track, midis in eligible:
        picked.append((track, midis[:max_midis]))
        if len(picked) >= n_tracks:
            break
    return picked


def extract_multi_from_tar(
    tar_path: Path,
    picked: list[tuple[str, list[tuple[str, float]]]],
    dest: Path,
) -> list[dict[str, Any]]:
    wanted: dict[str, dict[str, Any]] = {}
    for track, midis in picked:
        for md5, score in midis:
            rel = msd_id_to_matched_subpath(track) / f"{md5}.mid"
            wanted[str(rel).replace("\\", "/")] = {
                "msd_track_id": track,
                "midi_md5": md5,
                "match_score": score,
            }
    dest.mkdir(parents=True, exist_ok=True)
    found: list[dict[str, Any]] = []
    with tarfile.open(tar_path, "r:*") as tar:
        for member in tar:
            if not member.isfile():
                continue
            name = member.name.replace("\\", "/")
            # LMD members look like lmd_matched/A/A/B/TR.../md5.mid
            tail = name.split("lmd_matched/", 1)[-1] if "lmd_matched/" in name else name
            meta = wanted.get(tail) or wanted.get(name)
            if meta is None:
                continue
            target = dest / tail
            target.parent.mkdir(parents=True, exist_ok=True)
            extracted = tar.extractfile(member)
            if extracted is None:
                continue
            target.write_bytes(extracted.read())
            row = dict(meta)
            row["midi_path"] = str(target)
            found.append(row)
            if len(found) >= len(wanted):
                break
    return found


def stream_multi_from_url(
    picked: list[tuple[str, list[tuple[str, float]]]],
    dest: Path,
    *,
    url: str = f"{MIRROR}/lmd_matched.tar.gz",
    max_tracks: int = 40,
) -> list[dict[str, Any]]:
    """Stream the matched tar until ``max_tracks`` multi-MIDI tracks are extracted.

    This does *not* require the full 1.3 GiB on disk. It walks sequentially
    and keeps a track only when a second MIDI for that track appears.
    The requested ``picked`` list is preferred when those members appear;
    otherwise the first multi-MIDI folders in the archive are used so the
    reliability table is still real LMD, just a convenience slice.
    """
    dest.mkdir(parents=True, exist_ok=True)
    want_tracks = {t for t, _ in picked}
    want_md5 = {t: {m for m, _ in midis} for t, midis in picked}
    scores = {t: dict(midis) for t, midis in picked}

    found_by_track: dict[str, list[dict[str, Any]]] = defaultdict(list)
    kept_tracks: set[str] = set()
    request = urllib.request.Request(url, headers={"User-Agent": "midi-symmetry-validation/0.8"})
    import gzip

    with urllib.request.urlopen(request, timeout=120) as response:
        with gzip.GzipFile(fileobj=response) as gz:
            with tarfile.open(fileobj=gz, mode="r|") as tar:
                for member in tar:
                    if not member.isfile() or not member.name.lower().endswith(".mid"):
                        continue
                    path = Path(member.name)
                    track = msd_id_from_path(path)
                    md5 = midi_md5_from_path(path)
                    if not track or not md5:
                        continue
                    if want_tracks and track not in want_tracks and len(kept_tracks) >= max_tracks:
                        # Still accept files for tracks we already started.
                        if track not in found_by_track:
                            continue
                    if want_md5.get(track) and md5 not in want_md5[track]:
                        continue
                    rel = path
                    target = dest / Path(*path.parts[-5:]) if len(path.parts) >= 5 else dest / path.name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    handle = tar.extractfile(member)
                    if handle is None:
                        continue
                    target.write_bytes(handle.read())
                    found_by_track[track].append(
                        {
                            "msd_track_id": track,
                            "midi_md5": md5,
                            "match_score": (scores.get(track) or {}).get(md5),
                            "midi_path": str(target),
                        }
                    )
                    if len(found_by_track[track]) >= 2:
                        kept_tracks.add(track)
                    if len(kept_tracks) >= max_tracks and all(
                        t in kept_tracks for t in list(found_by_track) if t in kept_tracks
                    ):
                        # Stop once we have enough completed multi-MIDI tracks
                        # and are past their folders. Keep going a bit if the
                        # current track is incomplete.
                        current_complete = all(len(v) >= 2 for k, v in found_by_track.items() if k in kept_tracks)
                        if current_complete and len(kept_tracks) >= max_tracks:
                            break

    rows = []
    for track, items in found_by_track.items():
        if len(items) >= 2:
            rows.extend(items)
    return rows


def score_midi_rows(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    scored = []
    for item in items:
        path = Path(item["midi_path"])
        try:
            result = analyze_midi(path)
        except Exception as exc:  # noqa: BLE001 — skip unreadable MIDIs, record them
            scored.append({**item, "error": str(exc)})
            continue
        row = dict(item)
        row.update(result.metric_values())
        details = result.details or {}
        for block in ("components", "coords", "window_summary", "sequential_pitch", "canonical_pitch"):
            for key, value in (details.get(block) or {}).items():
                row[key] = value
        scored.append(row)
    return scored


def try_lmd_multimidi(
    *,
    lmd_root: Path | None,
    match_scores_path: Path | None,
    dest: Path,
    n_tracks: int = 36,
    seed: int = VALIDATION_SEED,
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    meta: dict[str, Any] = {
        "source": None,
        "n_tracks_requested": n_tracks,
        "note": "",
    }
    root = lmd_root
    if root is None:
        for candidate in (
            Path("/home/ubuntu/data/lmd"),
            Path.home() / "data" / "lmd",
            Path("/data/lmd"),
        ):
            if candidate.exists():
                root = candidate
                break
    scores_path = match_scores_path
    if scores_path is None and root is not None:
        cand = root / "match_scores.json"
        if cand.is_file():
            scores_path = cand
    if scores_path is None or not scores_path.is_file():
        meta["note"] = "match_scores.json not found; LMD multi-MIDI skipped"
        return [], meta

    match_scores = _load_match_scores(scores_path)
    picked = sample_multi_tracks(match_scores, n_tracks=n_tracks, seed=seed)
    meta["n_eligible_multi_tracks"] = len(match_scores)
    meta["n_picked"] = len(picked)

    matched = (root / "lmd_matched") if root else None
    tar = (root / "lmd_matched.tar.gz") if root else None
    items: list[dict[str, Any]] = []
    if matched and matched.is_dir():
        for track, midis in picked:
            folder = matched / msd_id_to_matched_subpath(track)
            for md5, score in midis:
                path = folder / f"{md5}.mid"
                if path.is_file():
                    items.append(
                        {
                            "msd_track_id": track,
                            "midi_md5": md5,
                            "match_score": score,
                            "midi_path": str(path),
                        }
                    )
        if items:
            meta["source"] = "lmd_matched_tree"
    if len({i["msd_track_id"] for i in items}) < 8 and tar and tar.is_file():
        items = extract_multi_from_tar(tar, picked, dest)
        meta["source"] = "lmd_matched.tar.gz"
    if dest.is_dir() and len({i["msd_track_id"] for i in items}) < 8:
        cached_items: list[dict[str, Any]] = []
        by_cached: dict[str, list[dict[str, Any]]] = defaultdict(list)
        for path in dest.rglob("*.mid"):
            track = msd_id_from_path(path)
            md5 = midi_md5_from_path(path)
            if not track or not md5:
                continue
            by_cached[track].append(
                {
                    "msd_track_id": track,
                    "midi_md5": md5,
                    "match_score": None,
                    "midi_path": str(path),
                }
            )
        for track, rows in by_cached.items():
            if len(rows) >= 2:
                cached_items.extend(rows)
        if len({r["msd_track_id"] for r in cached_items}) >= 8:
            items = cached_items
            meta["source"] = "lmd_multimidi_cache"
    if len({i["msd_track_id"] for i in items}) < 8:
        try:
            streamed = stream_multi_from_url(picked, dest, max_tracks=n_tracks)
        except Exception as exc:  # noqa: BLE001
            meta["stream_error"] = str(exc)
            streamed = []
        if streamed:
            items = streamed
            meta["source"] = "streamed_lmd_matched_tar"
    if not items:
        meta["note"] = "could not extract LMD multi-MIDI files"
        return [], meta

    items = attach_match_scores(items, match_scores)
    items = cap_midis_per_track(items, max_midis=4)
    scored = [row for row in score_midi_rows(items) if "error" not in row]
    letters = sorted({str(r["msd_track_id"])[2] for r in scored if r.get("msd_track_id")})
    meta["n_scored"] = len(scored)
    meta["n_songs"] = len({r["msd_track_id"] for r in scored})
    meta["folder_letters"] = "".join(letters)
    meta["note"] = (
        f"scored {meta['n_songs']} songs / {len(scored)} MIDIs from {meta['source']} "
        f"(tar-order slice; folder letters {meta['folder_letters'] or '?'}; ≤4 MIDIs/track)"
    )
    return scored, meta
