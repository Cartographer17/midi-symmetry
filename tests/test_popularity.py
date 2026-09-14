import csv
import json
import sqlite3
import tarfile
from pathlib import Path

from midi_symmetry.analyze import ALL_METRIC_KEYS
from midi_symmetry.cli import main
from midi_symmetry.download import stream_extract_tar_gz
from midi_symmetry.popularity import (
    aggregate_by_track,
    analyze_popularity,
    join_scores_and_popularity,
    load_popularity_table,
    load_scores_table,
    load_summary_hotttnesss,
    merge_summary_hotttnesss,
    public_midi_path,
)


def _track(i: int) -> str:
    return f"TR{i:016d}"


def test_join_drops_errors_and_fills_popularity(tmp_path: Path):
    scores = tmp_path / "scores.jsonl"
    with scores.open("w") as handle:
        handle.write(
            json.dumps(
                {
                    "msd_track_id": _track(1),
                    "error": None,
                    "overall_pitch_symmetry": 0.2,
                    "rhythmic_rotational_symmetry": 0.1,
                }
            )
            + "\n"
        )
        handle.write(json.dumps({"msd_track_id": _track(2), "error": "boom"}) + "\n")
        handle.write(json.dumps({"msd_track_id": _track(3), "overall_pitch_symmetry": 0.9}) + "\n")
    meta = tmp_path / "pop.csv"
    with meta.open("w", newline="") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=["msd_track_id", "song_hotttnesss", "artist_hotttnesss", "artist_familiarity", "year"],
        )
        writer.writeheader()
        writer.writerow(
            {
                "msd_track_id": _track(1),
                "song_hotttnesss": "",
                "artist_hotttnesss": "0.8",
                "artist_familiarity": "0.7",
                "year": "2001",
            }
        )
        writer.writerow(
            {
                "msd_track_id": _track(3),
                "song_hotttnesss": "nan",
                "artist_hotttnesss": "-1",
                "artist_familiarity": "0.1",
                "year": "0",
            }
        )
    pop = load_popularity_table(meta)
    assert pop[_track(1)]["artist_hotttnesss"] == 0.8
    assert pop[_track(3)]["artist_hotttnesss"] is None
    joined = join_scores_and_popularity(load_scores_table(scores), pop)
    assert len(joined) == 2
    assert joined[0]["artist_hotttnesss"] == 0.8
    assert joined[0]["year"] == 2001
    assert joined[1]["artist_familiarity"] == 0.1


def test_analyze_detects_planted_correlation_and_fdr(tmp_path: Path):
    rows = []
    pop = {}
    n = 40
    for i in range(n):
        hot = i / (n - 1)
        row = {key: 0.4 + 0.001 * (i % 7) for key in ALL_METRIC_KEYS}
        row["overall_pitch_symmetry"] = hot
        row["pitch_symmetry_breaking"] = 1.0 - hot
        row["msd_track_id"] = _track(i)
        row["year"] = 1990 + (i % 10)
        rows.append(row)
        pop[_track(i)] = {
            "song_hotttnesss": hot if i % 5 else None,
            "artist_hotttnesss": hot,
            "artist_familiarity": 0.5,
            "year": 1990 + (i % 10),
        }
    joined = join_scores_and_popularity(rows, pop)
    analysis = analyze_popularity(joined, min_n=8)
    by_key = {(r["popularity_field"], r["metric"]): r for r in analysis["correlations"]}
    planted = by_key[("artist_hotttnesss", "overall_pitch_symmetry")]
    assert planted["n"] == n
    assert planted["pearson_r"] is not None and planted["pearson_r"] > 0.99
    assert planted["pearson_p_fdr"] is not None and planted["pearson_p_fdr"] < 0.05
    inverse = by_key[("artist_hotttnesss", "pitch_symmetry_breaking")]
    assert inverse["pearson_r"] is not None and inverse["pearson_r"] < -0.99
    fam = by_key[("artist_familiarity", "overall_pitch_symmetry")]
    assert fam["pearson_r"] is None or abs(fam["pearson_r"]) < 0.3
    tracks = aggregate_by_track(joined)
    assert len(tracks) == n


def test_cli_analyze_popularity(tmp_path: Path, capsys):
    scores = tmp_path / "scores.jsonl"
    n = 24
    with scores.open("w") as handle:
        for i in range(n):
            row = {key: 0.5 for key in ALL_METRIC_KEYS}
            row["msd_track_id"] = _track(i)
            row["overall_rhythmic_symmetry"] = i / (n - 1)
            handle.write(json.dumps(row) + "\n")
    meta = tmp_path / "pop.csv"
    with meta.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=["track_id", "artist_hotttnesss", "artist_familiarity", "song_hotttnesss"])
        writer.writeheader()
        for i in range(n):
            writer.writerow(
                {
                    "track_id": _track(i),
                    "artist_hotttnesss": i / (n - 1),
                    "artist_familiarity": 0.2,
                    "song_hotttnesss": "",
                }
            )
    out = tmp_path / "report"
    assert main(["analyze-popularity", "--scores", str(scores), "--metadata", str(meta), "--out-dir", str(out)]) == 0
    capsys.readouterr()
    assert (out / "correlations.csv").is_file()
    assert (out / "FINDINGS.md").is_file()
    assert (out / "joined.csv").is_file()
    text = (out / "FINDINGS.md").read_text()
    assert "artist_hotttnesss" in text
    assert "**24**" in text or "24" in text


def test_sqlite_metadata_without_song_hotttnesss(tmp_path: Path):
    db = tmp_path / "track_metadata.db"
    conn = sqlite3.connect(db)
    conn.execute(
        "CREATE TABLE songs (track_id TEXT, artist_hotttnesss REAL, artist_familiarity REAL, year INT, artist_name TEXT, title TEXT)"
    )
    conn.execute(
        "INSERT INTO songs VALUES (?, ?, ?, ?, ?, ?)",
        (_track(1), 0.42, 0.55, 1999, "Ada", "Song"),
    )
    conn.commit()
    conn.close()
    table = load_popularity_table(db)
    row = table[_track(1)]
    assert row["artist_hotttnesss"] == 0.42
    assert row["song_hotttnesss"] is None
    assert row["artist"] == "Ada"
    assert row["year"] == 1999


def test_aggregate_by_track_means_scores():
    rows = [
        {"msd_track_id": _track(1), "overall_pitch_symmetry": 0.2, "artist_hotttnesss": 0.5},
        {"msd_track_id": _track(1), "overall_pitch_symmetry": 0.4, "artist_hotttnesss": 0.5},
        {"msd_track_id": _track(2), "overall_pitch_symmetry": 1.0, "artist_hotttnesss": 0.1},
    ]
    agg = {row["msd_track_id"]: row for row in aggregate_by_track(rows)}
    assert agg[_track(1)]["n_midis"] == 2
    assert abs(agg[_track(1)]["overall_pitch_symmetry"] - 0.3) < 1e-12
    assert agg[_track(2)]["n_midis"] == 1


def test_load_summary_hotttnesss_row_aligned(tmp_path: Path):
    h5py = __import__("h5py")
    np = __import__("numpy")
    path = tmp_path / "msd_summary_file.h5"
    track_dtype = np.dtype([("track_id", "S18")])
    meta_dtype = np.dtype(
        [("song_hotttnesss", "f8"), ("artist_hotttnesss", "f8"), ("artist_familiarity", "f8")]
    )
    with h5py.File(path, "w") as handle:
        handle.create_group("analysis").create_dataset(
            "songs",
            data=np.array([(b"TRAAA0000000000001",), (b"TRBBB0000000000002",)], dtype=track_dtype),
        )
        handle.create_group("metadata").create_dataset(
            "songs",
            data=np.array([(0.55, 0.2, 0.3), (np.nan, 0.4, 0.1)], dtype=meta_dtype),
        )
    table = load_summary_hotttnesss(path, ["TRAAA0000000000001", "TRBBB0000000000002"])
    assert table["TRAAA0000000000001"]["song_hotttnesss"] == 0.55
    assert table["TRBBB0000000000002"]["song_hotttnesss"] is None
    pop = {"TRAAA0000000000001": {"artist_hotttnesss": 0.9}}
    filled = merge_summary_hotttnesss(pop, table)
    assert filled == 1
    assert pop["TRAAA0000000000001"]["song_hotttnesss"] == 0.55
    assert pop["TRAAA0000000000001"]["artist_hotttnesss"] == 0.9


def test_public_midi_path_strips_local_roots():
    assert (
        public_midi_path("/workspace/data/lmd/lmd_matched/L/C/A/TRLCACK128F147394B/abc.mid")
        == "lmd_matched/L/C/A/TRLCACK128F147394B/abc.mid"
    )
    assert public_midi_path("/tmp/lmd_full/a/ffffffffffffffffffffffffffffffff.mid") == (
        "lmd_full/a/ffffffffffffffffffffffffffffffff.mid"
    )
    assert public_midi_path("already.mid") == "already.mid"


def test_stream_extract_tar_gz_file_url(tmp_path: Path):
    payload = tmp_path / "payload"
    (payload / "lmd_matched" / "A" / "A" / "A" / "TRAAA0000000000001").mkdir(parents=True)
    midi = payload / "lmd_matched" / "A" / "A" / "A" / "TRAAA0000000000001" / ("a" * 32 + ".mid")
    midi.write_bytes(b"MThd fake")
    (payload / "ignore.txt").write_text("nope")
    archive = tmp_path / "slice.tar.gz"
    with tarfile.open(archive, "w:gz") as tar:
        tar.add(midi, arcname=str(midi.relative_to(payload)))
        tar.add(payload / "ignore.txt", arcname="ignore.txt")
    dest = tmp_path / "out"
    extracted = stream_extract_tar_gz(
        archive.as_uri(),
        dest,
        suffixes=(".mid", ".midi"),
        max_files=5,
    )
    assert len(extracted) == 1
    assert extracted[0].is_file()
