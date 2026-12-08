"""Stratified random samples of LMD-matched tracks.

The sampling frame is unique MSD track ids that actually appear in the
LMD-matched MIDI tree (or tar), not ``match_scores.json`` alone (that
file also lists LMD-full matches that are not in the matched archive).

Default strata: folder letter (``track_id[2]``, the LMD first-level
directory) × year decade from MSD ``track_metadata.db``. Unknown year is
its own bin. Allocation is proportional with the largest-remainder method.
Within a stratum, tracks are shuffled with a documented RNG seed.

This is intentionally **not** an alphabetical tar prefix.
"""

from __future__ import annotations

import json
import math
import random
import tarfile
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any, Iterable, Iterator, Sequence

from midi_symmetry.download import _safe_member_name
from midi_symmetry.lmd import (
    is_midi_md5,
    is_msd_track_id,
    iter_midi_files,
    midi_md5_from_path,
    msd_id_from_path,
    msd_id_to_matched_subpath,
    normalize_md5,
    normalize_msd_id,
)
from midi_symmetry.msd import MatchScores

DEFAULT_SAMPLE_SEED = 20260914
DEFAULT_SAMPLE_TRACKS = 2500


def folder_letter(msd_track_id: str) -> str:
    track = normalize_msd_id(msd_track_id)
    return track[2] if len(track) > 2 else "?"


def year_bin(year: int | float | None) -> str:
    if year is None:
        return "unknown"
    try:
        value = int(year)
    except (TypeError, ValueError):
        return "unknown"
    if value <= 0:
        return "unknown"
    if value < 1970:
        return "pre-1970"
    decade = min((value // 10) * 10, 2010)
    return f"{decade}s"


def stratum_key(msd_track_id: str, year: int | float | None = None) -> str:
    return f"{folder_letter(msd_track_id)}|{year_bin(year)}"


@dataclass
class MidiCandidate:
    msd_track_id: str
    midi_md5: str
    match_score: float | None = None
    path: str | None = None
    tar_member: str | None = None
    year: int | None = None
    stratum: str = ""

    def __post_init__(self) -> None:
        self.msd_track_id = normalize_msd_id(self.msd_track_id)
        self.midi_md5 = normalize_md5(self.midi_md5)
        if not self.stratum:
            self.stratum = stratum_key(self.msd_track_id, self.year)


@dataclass
class SamplePlan:
    seed: int
    n_tracks_requested: int
    n_tracks_selected: int
    max_midis_per_track: int
    frame_tracks: int
    frame_midis: int
    method: str
    strata: str
    midi_rule: str
    items: list[MidiCandidate] = field(default_factory=list)
    allocation: dict[str, int] = field(default_factory=dict)
    frame_stratum_sizes: dict[str, int] = field(default_factory=dict)
    notes: list[str] = field(default_factory=list)

    def as_dict(self) -> dict[str, Any]:
        payload = asdict(self)
        return payload

    def wanted_md5s(self) -> set[str]:
        return {item.midi_md5 for item in self.items}

    def wanted_tracks(self) -> set[str]:
        return {item.msd_track_id for item in self.items}


def largest_remainder_allocation(counts: dict[str, int], n: int) -> dict[str, int]:
    """Proportional integer allocation; never exceeds available counts."""
    total = sum(counts.values())
    empty = {key: 0 for key in counts}
    if total <= 0 or n <= 0:
        return empty
    n = min(int(n), total)
    quotas = {key: n * counts[key] / total for key in counts}
    floors = {key: min(counts[key], math.floor(quotas[key])) for key in counts}
    assigned = sum(floors.values())
    remain = n - assigned
    order = sorted(counts, key=lambda key: (-(quotas[key] - floors[key]), key))
    for key in order:
        if remain <= 0:
            break
        if floors[key] < counts[key]:
            floors[key] += 1
            remain -= 1
    if remain:
        for key in sorted(counts):
            extra = min(remain, counts[key] - floors[key])
            floors[key] += extra
            remain -= extra
            if remain <= 0:
                break
    return floors


def _score_key(item: MidiCandidate) -> tuple[float, str]:
    score = float(item.match_score) if item.match_score is not None else float("-inf")
    return (score, item.midi_md5)


def best_midis_per_track(
    catalog: Sequence[MidiCandidate],
    *,
    max_midis_per_track: int = 1,
) -> dict[str, list[MidiCandidate]]:
    groups: dict[str, list[MidiCandidate]] = {}
    for item in catalog:
        groups.setdefault(item.msd_track_id, []).append(item)
    out: dict[str, list[MidiCandidate]] = {}
    k = max(1, int(max_midis_per_track))
    for track, items in groups.items():
        ranked = sorted(items, key=_score_key, reverse=True)
        out[track] = ranked[:k]
    return out


def attach_years(catalog: Sequence[MidiCandidate], years: dict[str, int | None]) -> list[MidiCandidate]:
    out = []
    for item in catalog:
        year = item.year if item.year is not None else years.get(item.msd_track_id)
        try:
            year_i = int(year) if year is not None and int(year) > 0 else None
        except (TypeError, ValueError):
            year_i = None
        out.append(
            MidiCandidate(
                msd_track_id=item.msd_track_id,
                midi_md5=item.midi_md5,
                match_score=item.match_score,
                path=item.path,
                tar_member=item.tar_member,
                year=year_i,
            )
        )
    return out


def stratified_sample(
    catalog: Sequence[MidiCandidate],
    n_tracks: int,
    *,
    seed: int = DEFAULT_SAMPLE_SEED,
    max_midis_per_track: int = 1,
) -> SamplePlan:
    per_track = best_midis_per_track(catalog, max_midis_per_track=max_midis_per_track)
    frame_tracks = len(per_track)
    groups: dict[str, list[str]] = {}
    for track, items in per_track.items():
        key = items[0].stratum
        groups.setdefault(key, []).append(track)
    sizes = {key: len(ids) for key, ids in groups.items()}
    allocation = largest_remainder_allocation(sizes, n_tracks)
    rng = random.Random(seed)
    chosen: list[str] = []
    for key in sorted(groups):
        ids = sorted(groups[key])
        rng.shuffle(ids)
        chosen.extend(ids[: allocation.get(key, 0)])
    items: list[MidiCandidate] = []
    for track in chosen:
        items.extend(per_track[track])
    notes = [
        "Frame is unique MSD track ids present in LMD-matched (tree or tar), not match_scores.json alone.",
        "Not an alphabetical prefix of lmd_matched.tar.gz.",
        "One (or k) MIDI per track: highest match_scores.json confidence among files in the frame; MD5 tie-break.",
    ]
    letters = {folder_letter(track) for track in chosen}
    if len(letters) <= 2 and frame_tracks > 50:
        notes.append(
            f"WARNING: selected tracks span only letters {sorted(letters)}; "
            "the frame may still be a tar prefix."
        )
    return SamplePlan(
        seed=int(seed),
        n_tracks_requested=int(n_tracks),
        n_tracks_selected=len(chosen),
        max_midis_per_track=max(1, int(max_midis_per_track)),
        frame_tracks=frame_tracks,
        frame_midis=len(catalog),
        method="stratified random, proportional allocation (largest remainder)",
        strata="MSD track-id folder letter (id[2]) × year decade from track_metadata.db (unknown year is its own bin)",
        midi_rule="highest match_score among LMD-matched files for that track; MD5 ascending tie-break via reverse sort",
        items=items,
        allocation=allocation,
        frame_stratum_sizes=sizes,
        notes=notes,
    )


def catalog_from_tree(
    root: Path,
    match_scores: MatchScores | None = None,
    *,
    years: dict[str, int | None] | None = None,
) -> list[MidiCandidate]:
    years = years or {}
    out: list[MidiCandidate] = []
    for path in iter_midi_files(root):
        track = msd_id_from_path(path)
        md5 = midi_md5_from_path(path)
        if not track or not md5:
            continue
        score = match_scores.score(md5, track) if match_scores is not None else None
        year = years.get(track)
        out.append(
            MidiCandidate(
                msd_track_id=track,
                midi_md5=md5,
                match_score=score,
                path=str(path),
                year=int(year) if isinstance(year, (int, float)) and int(year) > 0 else None,
            )
        )
    return out


def catalog_from_tar(
    archive: Path,
    match_scores: MatchScores | None = None,
    *,
    years: dict[str, int | None] | None = None,
) -> list[MidiCandidate]:
    years = years or {}
    out: list[MidiCandidate] = []
    with tarfile.open(archive, "r:gz") as tar:
        for member in tar:
            if not member.isfile():
                continue
            rel = _safe_member_name(member.name)
            if rel is None:
                continue
            if rel.suffix.lower() not in {".mid", ".midi"}:
                continue
            track = None
            for part in rel.parts:
                if is_msd_track_id(part):
                    track = normalize_msd_id(part)
                    break
            md5 = rel.stem.lower() if is_midi_md5(rel.stem) else None
            if not track or not md5:
                continue
            score = match_scores.score(md5, track) if match_scores is not None else None
            year = years.get(track)
            out.append(
                MidiCandidate(
                    msd_track_id=track,
                    midi_md5=md5,
                    match_score=score,
                    tar_member=member.name,
                    year=int(year) if isinstance(year, (int, float)) and int(year) > 0 else None,
                )
            )
    return out


def resolve_candidate_path(item: MidiCandidate, matched_root: Path) -> Path:
    if item.path:
        return Path(item.path)
    return matched_root / msd_id_to_matched_subpath(item.msd_track_id) / f"{item.midi_md5}.mid"


def extract_sample_from_tar(
    archive: Path,
    matched_root: Path,
    plan: SamplePlan,
    *,
    log=None,
) -> list[Path]:
    """Extract only the sampled MIDI members from ``lmd_matched.tar.gz``."""
    wanted = plan.wanted_md5s()
    wanted_tracks = plan.wanted_tracks()
    dest_parent = matched_root.parent if matched_root.name == "lmd_matched" else matched_root
    dest_parent.mkdir(parents=True, exist_ok=True)
    extracted: list[Path] = []
    with tarfile.open(archive, "r:gz") as tar:
        for member in tar:
            if not member.isfile():
                continue
            rel = _safe_member_name(member.name)
            if rel is None or rel.suffix.lower() not in {".mid", ".midi"}:
                continue
            md5 = rel.stem.lower() if is_midi_md5(rel.stem) else None
            track = next((normalize_msd_id(p) for p in rel.parts if is_msd_track_id(p)), None)
            if md5 not in wanted or track not in wanted_tracks:
                continue
            try:
                tar.extract(member, dest_parent, filter="data")
            except TypeError:
                tar.extract(member, dest_parent)
            extracted.append(dest_parent / rel)
            if log is not None and len(extracted) % 100 == 0:
                print(f"  extracted {len(extracted)} sampled MIDI files", file=log)
    return extracted


def years_from_popularity(popularity: dict[str, dict[str, Any]]) -> dict[str, int | None]:
    out: dict[str, int | None] = {}
    for track, row in popularity.items():
        year = row.get("year")
        try:
            out[normalize_msd_id(track)] = int(year) if year is not None and int(year) > 0 else None
        except (TypeError, ValueError):
            out[normalize_msd_id(track)] = None
    return out


def sample_jobs(
    plan: SamplePlan,
    matched_root: Path,
) -> Iterator[tuple[str, Path, Path]]:
    for item in plan.items:
        yield "matched", matched_root, resolve_candidate_path(item, matched_root)


def write_sample_plan(path: Path, plan: SamplePlan) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(plan.as_dict(), indent=2) + "\n")


def catalog_letter_diversity(catalog: Sequence[MidiCandidate]) -> int:
    return len({folder_letter(item.msd_track_id) for item in catalog})
