from pathlib import Path

import pytest

from midi_symmetry.lmd import (
    LmdPaths,
    h5_path_for_track,
    is_msd_track_id,
    iter_midi_files,
    midi_md5_from_path,
    msd_id_from_path,
    msd_id_to_matched_subpath,
)
from midi_symmetry.msd import MatchScores, read_msd_h5, resolve_link


def test_msd_id_helpers():
    track = "TRAAA0000000000001"
    assert is_msd_track_id(track)
    assert msd_id_to_matched_subpath(track) == Path("A") / "A" / "A" / track
    path = Path("lmd_matched") / "A" / "A" / "A" / track / ("a" * 32 + ".mid")
    assert msd_id_from_path(path) == track
    assert midi_md5_from_path(path) == "a" * 32


def test_h5_path_follows_msd_layout():
    track = "TRBBB0000000000002"
    assert h5_path_for_track(Path("/data/h5"), track) == Path("/data/h5/B/B/B") / f"{track}.h5"


def test_match_scores_accepts_official_msd_outer_orientation():
    table = MatchScores.from_mapping(
        {
            "TRAAA0000000000001": {"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa": 0.91},
            "TRBBB0000000000002": {"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb": 0.4, "cccccccccccccccccccccccccccccccc": 0.8},
        }
    )
    assert table.best_for_md5("a" * 32) == ("TRAAA0000000000001", 0.91)
    assert table.best_for_md5("c" * 32) == ("TRBBB0000000000002", 0.8)
    assert table.score("b" * 32, "TRBBB0000000000002") == 0.4


def test_match_scores_accepts_inverted_midi_outer_orientation():
    table = MatchScores.from_mapping(
        {"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa": {"TRAAA0000000000001": 0.5}}
    )
    assert table.best_for_md5("A" * 32) == ("TRAAA0000000000001", 0.5)


def test_env_and_root_resolution(tmp_path: Path):
    matched = tmp_path / "lmd_matched"
    matched.mkdir()
    (tmp_path / "match_scores.json").write_text("{}")
    env = {
        "LMD_ROOT": str(tmp_path),
        "LMD_MATCHED": "",
    }
    paths = LmdPaths.from_env(env).resolved()
    assert paths.matched == matched
    assert paths.match_scores == tmp_path / "match_scores.json"
    assert paths.trees("auto") == [("matched", matched)]


def test_iter_midi_files_sorted(tmp_path: Path):
    (tmp_path / "b.mid").write_bytes(b"x")
    (tmp_path / "a.midi").write_bytes(b"x")
    (tmp_path / "notes.txt").write_text("nope")
    names = [p.name for p in iter_midi_files(tmp_path)]
    assert names == ["a.midi", "b.mid"]


def test_resolve_link_prefers_path_id_and_attaches_score(tmp_path: Path):
    track = "TRAAA0000000000001"
    md5 = "a" * 32
    midi = tmp_path / "A" / "A" / "A" / track / f"{md5}.mid"
    midi.parent.mkdir(parents=True)
    midi.write_bytes(b"x")
    table = MatchScores.from_mapping({track: {md5: 0.91}})
    link = resolve_link(midi, match_scores=table)
    assert link.msd_track_id == track
    assert link.midi_md5 == md5
    assert link.match_score == 0.91


def test_read_msd_h5_when_h5py_available(tmp_path: Path):
    h5py = pytest.importorskip("h5py")
    np = pytest.importorskip("numpy")
    track = "TRAAA0000000000001"
    h5_root = tmp_path / "h5"
    path = h5_path_for_track(h5_root, track)
    path.parent.mkdir(parents=True)
    meta_dtype = np.dtype([("artist_name", "S32"), ("title", "S32"), ("release", "S32")])
    year_dtype = np.dtype([("year", "i4")])
    with h5py.File(path, "w") as handle:
        meta_grp = handle.create_group("metadata")
        meta_grp.create_dataset(
            "songs",
            data=np.array([(b"Unit Artist", b"Unit Title", b"Unit Album")], dtype=meta_dtype),
        )
        mb_grp = handle.create_group("musicbrainz")
        mb_grp.create_dataset("songs", data=np.array([(1997,)], dtype=year_dtype))
    meta = read_msd_h5(path)
    assert meta["artist"] == "Unit Artist"
    assert meta["title"] == "Unit Title"
    assert meta["release"] == "Unit Album"
    assert meta["year"] == 1997
    midi = tmp_path / "A" / "A" / "A" / track / f"{'a'*32}.mid"
    midi.parent.mkdir(parents=True)
    midi.write_bytes(b"x")
    link = resolve_link(midi, h5_root=h5_root)
    assert link.artist == "Unit Artist"
    assert link.year == 1997
