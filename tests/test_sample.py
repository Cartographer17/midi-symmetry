import json
import math
import zipfile
from pathlib import Path

from midi_symmetry.extract import extract_tree
from midi_symmetry.fixtures import FAKE_MSD_A, FAKE_MSD_B, write_lmd_matched_fixture
from midi_symmetry.lmd import LmdPaths
from midi_symmetry.metadata import aggregate_taste_profile, attach_listening, join_metadata, load_tagtraum_cls
from midi_symmetry.sample import (
    DEFAULT_SAMPLE_SEED,
    MidiCandidate,
    catalog_from_tree,
    largest_remainder_allocation,
    stratified_sample,
    year_bin,
)


def _tid(letter: str, i: int) -> str:
    return f"TR{letter}A{i:014d}"


def _catalog(letters: str = "ABCDEFGH", per_letter: int = 20) -> list[MidiCandidate]:
    out = []
    for letter in letters:
        for i in range(per_letter):
            track = _tid(letter, i)
            year = 1970 + (i % 5) * 10 if i % 7 else None
            out.append(
                MidiCandidate(
                    msd_track_id=track,
                    midi_md5=f"{letter.lower()}{i:031d}"[:32],
                    match_score=0.5 + (i % 10) / 20,
                    year=year,
                )
            )
            out.append(
                MidiCandidate(
                    msd_track_id=track,
                    midi_md5=f"{letter.lower()}z{i:030d}"[:32],
                    match_score=0.1,
                    year=year,
                )
            )
    return out


def test_largest_remainder_sums_to_n():
    counts = {"A": 10, "B": 20, "C": 5}
    alloc = largest_remainder_allocation(counts, 12)
    assert sum(alloc.values()) == 12
    assert alloc["B"] >= alloc["A"] >= alloc["C"]
    assert all(alloc[k] <= counts[k] for k in counts)


def test_year_bin():
    assert year_bin(None) == "unknown"
    assert year_bin(0) == "unknown"
    assert year_bin(1965) == "pre-1970"
    assert year_bin(1994) == "1990s"
    assert year_bin(2013) == "2010s"


def test_stratified_sample_is_deterministic_and_not_a_prefix():
    catalog = _catalog()
    a = stratified_sample(catalog, 40, seed=DEFAULT_SAMPLE_SEED, max_midis_per_track=1)
    b = stratified_sample(catalog, 40, seed=DEFAULT_SAMPLE_SEED, max_midis_per_track=1)
    assert [i.msd_track_id for i in a.items] == [i.msd_track_id for i in b.items]
    assert a.n_tracks_selected == 40
    assert len(a.items) == 40
    letters = {item.msd_track_id[2] for item in a.items}
    assert letters == set("ABCDEFGH")
    sorted_ids = sorted({item.msd_track_id for item in catalog})
    selected = [item.msd_track_id for item in a.items]
    assert selected != sorted_ids[:40]
    # highest match_score MIDI is kept
    by_track = {item.msd_track_id: item for item in a.items}
    for item in by_track.values():
        assert item.match_score is not None and item.match_score >= 0.5


def test_extract_sample_tracks_one_midi_per_track(tmp_path: Path):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    out = tmp_path / "features"
    summary = extract_tree(
        LmdPaths(
            root=Path(fixture["root"]),
            matched=Path(fixture["matched"]),
            match_scores=Path(fixture["match_scores"]),
        ),
        out,
        subset="matched",
        sample_tracks=2,
        seed=DEFAULT_SAMPLE_SEED,
        max_midis_per_track=1,
    )
    assert summary.scored == 2
    assert summary.errors == 0
    plan = json.loads((out / "sample.json").read_text())
    assert plan["n_tracks_selected"] == 2
    assert plan["max_midis_per_track"] == 1
    manifest = json.loads((out / "manifest.json").read_text())
    assert manifest["sampling"]["n_tracks_selected"] == 2


def test_taste_profile_join(tmp_path: Path):
    txt = tmp_path / "train_triplets.txt"
    txt.write_text(
        "user1\tSOAAA\t2\n"
        "user2\tSOAAA\t3\n"
        "user1\tSOBBB\t1\n"
    )
    zpath = tmp_path / "train_triplets.txt.zip"
    with zipfile.ZipFile(zpath, "w") as zf:
        zf.write(txt, arcname="train_triplets.txt")
    table = aggregate_taste_profile(zpath, {"SOAAA", "SOBBB"})
    assert table["SOAAA"]["play_count"] == 5
    assert table["SOAAA"]["n_listeners"] == 2
    assert table["SOAAA"]["log_play_count"] == math.log1p(5)
    pop = {
        FAKE_MSD_A: {"song_id": "SOAAA", "artist_hotttnesss": 0.2},
        FAKE_MSD_B: {"song_id": "SOBBB"},
    }
    assert attach_listening(pop, table) == 2
    row, notes = join_metadata({"msd_track_id": FAKE_MSD_A}, popularity=pop)
    assert row["play_count"] == 5
    assert "genre_unmatched" not in notes


def test_tagtraum_source_from_filename(tmp_path: Path):
    path = tmp_path / "msd_tagtraum_cd2.cls"
    path.write_text(f"{FAKE_MSD_A}\tRock\n")
    table = load_tagtraum_cls(path)
    assert table[FAKE_MSD_A]["genre_source"] == "tagtraum_cd2"


def test_catalog_from_fixture_tree(tmp_path: Path):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    catalog = catalog_from_tree(Path(fixture["matched"]))
    tracks = {item.msd_track_id for item in catalog}
    assert FAKE_MSD_A in tracks
    assert FAKE_MSD_B in tracks
