import csv
import json
from pathlib import Path

from midi_symmetry.analyze import ALL_METRIC_KEYS
from midi_symmetry.batch import run_batch
from midi_symmetry.cli import main
from midi_symmetry.fixtures import (
    FAKE_MD5_A,
    FAKE_MSD_A,
    FAKE_MSD_B,
    write_lmd_matched_fixture,
)
from midi_symmetry.lmd import LmdPaths


def test_batch_jsonl_on_lmd_matched_fixture(tmp_path: Path):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    output = tmp_path / "out.jsonl"
    summary = run_batch(
        LmdPaths(
            root=Path(fixture["root"]),
            matched=Path(fixture["matched"]),
            match_scores=Path(fixture["match_scores"]),
        ),
        output,
        subset="matched",
        fmt="jsonl",
        progress_every=0,
    )
    assert summary.scored == 2
    assert summary.errors == 1
    rows = [json.loads(line) for line in output.read_text().splitlines()]
    assert len(rows) == 3
    by_md5 = {row["midi_md5"]: row for row in rows}
    assert by_md5[FAKE_MD5_A]["msd_track_id"] == FAKE_MSD_A
    assert by_md5[FAKE_MD5_A]["match_score"] == 0.91
    assert by_md5[FAKE_MD5_A]["error"] is None
    assert set(ALL_METRIC_KEYS) <= set(by_md5[FAKE_MD5_A])
    assert by_md5[FAKE_MD5_A]["overall_rhythmic_symmetry"] == 1.0
    corrupt = by_md5["c" * 32]
    assert corrupt["error"]
    assert corrupt["overall_pitch_symmetry"] is None
    assert by_md5["b" * 32]["msd_track_id"] == FAKE_MSD_B


def test_batch_csv_resume_and_limit(tmp_path: Path):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    output = tmp_path / "out.csv"
    paths = LmdPaths(matched=Path(fixture["matched"]), match_scores=Path(fixture["match_scores"]))
    first = run_batch(paths, output, subset="matched", fmt="csv", limit=1, progress_every=0)
    assert first.scored + first.errors == 1
    second = run_batch(paths, output, subset="matched", fmt="csv", resume=True, progress_every=0)
    assert second.skipped == 1
    with output.open(newline="") as handle:
        rows = list(csv.DictReader(handle))
    assert len(rows) == 1 + second.scored + second.errors
    assert "msd_track_id" in rows[0]
    assert "rhythmic_rotational_symmetry" in rows[0]


def test_batch_full_uses_match_scores_without_path_id(tmp_path: Path):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    output = tmp_path / "full.jsonl"
    summary = run_batch(
        LmdPaths(full=Path(fixture["full"]), match_scores=Path(fixture["match_scores"])),
        output,
        subset="full",
        fmt="jsonl",
        progress_every=0,
    )
    assert summary.scored == 1
    row = json.loads(output.read_text().splitlines()[0])
    assert row["subset"] == "full"
    assert row["msd_track_id"] == FAKE_MSD_A
    assert row["midi_md5"] == FAKE_MD5_A


def test_cli_lmd_batch_and_urls(tmp_path: Path, capsys):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    assert main(["--lmd-urls"]) == 0
    listed = capsys.readouterr().out
    assert "lmd_matched.tar.gz" in listed
    assert "match_scores.json" in listed

    out = tmp_path / "scores.jsonl"
    code = main(
        [
            "--lmd-matched",
            str(fixture["matched"]),
            "--match-scores",
            str(fixture["match_scores"]),
            "--subset",
            "matched",
            "-o",
            str(out),
        ]
    )
    capsys.readouterr()
    assert code == 0
    lines = [json.loads(line) for line in out.read_text().splitlines()]
    assert len(lines) == 3
    assert any(row["msd_track_id"] == FAKE_MSD_A and row["error"] is None for row in lines)


def test_cli_fetch_lmd_list(capsys):
    assert main(["fetch-lmd", "--list"]) == 0
    out = capsys.readouterr().out
    assert "http://hog.ee.columbia.edu/craffel/lmd" in out
    assert "match_scores" in out
