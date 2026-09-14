import csv
from pathlib import Path

from midi_symmetry.cli import main
from midi_symmetry.extract import extract_tree, flatten_song
from midi_symmetry.analyze import analyze_notes
from midi_symmetry.fixtures import FAKE_MSD_A, asymmetric_notes, write_lmd_matched_fixture
from midi_symmetry.lmd import LmdPaths
from midi_symmetry.metadata import join_metadata, load_tagtraum_cls
from midi_symmetry.studies import STUDIES_SEED, descriptive, run_studies


def test_extract_writes_songs_windows_exclusions(tmp_path: Path):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    genre = tmp_path / "genre.cls"
    genre.write_text(f"# tagtraum\n{FAKE_MSD_A}\tRock\n")
    out = tmp_path / "features"
    summary = extract_tree(
        LmdPaths(
            root=Path(fixture["root"]),
            matched=Path(fixture["matched"]),
            match_scores=Path(fixture["match_scores"]),
        ),
        out,
        subset="matched",
        genre=genre,
    )
    assert summary.scored == 2
    assert summary.errors == 1
    assert (out / "songs.csv").is_file()
    assert (out / "windows.csv").is_file()
    assert (out / "exclusions.csv").is_file()
    with (out / "songs.csv").open(newline="") as handle:
        songs = list(csv.DictReader(handle))
    assert len(songs) == 2
    assert "R_s" in songs[0]
    assert "contextual_breaking_mean" in songs[0]
    assert "ioi_palindrome_symmetry" in songs[0]
    assert "tempo_bpm" in songs[0]
    by_id = {row["msd_track_id"]: row for row in songs}
    assert by_id[FAKE_MSD_A]["genre"] == "Rock"
    with (out / "windows.csv").open(newline="") as handle:
        windows = list(csv.DictReader(handle))
    assert windows
    assert windows[0]["window_index"] == "0"
    assert "contextual_breaking" in windows[0]
    assert "established_pattern_confidence" in windows[0]
    with (out / "exclusions.csv").open(newline="") as handle:
        excl = list(csv.DictReader(handle))
    reasons = {row["reason"] for row in excl}
    assert "unreadable_midi" in reasons
    # The unmatched genre track is recorded, not dropped from songs.
    assert "genre_unmatched" in reasons
    assert any(row["msd_track_id"] != FAKE_MSD_A and row["genre"] in ("", None) for row in songs)


def test_cli_extract(tmp_path: Path, capsys):
    fixture = write_lmd_matched_fixture(tmp_path / "lmd")
    out = tmp_path / "feat"
    assert (
        main(
            [
                "extract",
                "--lmd-matched",
                str(fixture["matched"]),
                "--match-scores",
                str(fixture["match_scores"]),
                "--out-dir",
                str(out),
            ]
        )
        == 0
    )
    capsys.readouterr()
    assert (out / "songs.csv").is_file()
    assert (out / "manifest.json").is_file()


def test_flatten_keeps_components_and_coords():
    scores = analyze_notes(asymmetric_notes())
    row = flatten_song(scores, {"song_id": "x", "msd_track_id": None})
    assert row["R_s"] == scores.overall_rhythmic_symmetry
    assert row["P_b"] == scores.pitch_symmetry_breaking
    assert "sequential_contour_symmetry" in row
    assert row["n_windows"] == len(scores.details["windows"])


def test_tagtraum_and_join_notes_mismatches(tmp_path: Path):
    path = tmp_path / "g.cls"
    path.write_text("TRAAA0000000000001\tJazz\nnot-an-id\tNope\n")
    table = load_tagtraum_cls(path)
    assert table["TRAAA0000000000001"]["genre"] == "Jazz"
    row, notes = join_metadata({"msd_track_id": "TRBBB0000000000002"}, genre=table)
    assert "genre_unmatched" in notes
    assert row["genre"] is None
    row2, notes2 = join_metadata({"msd_track_id": None}, genre=table)
    assert "no_msd_track_id" in notes2


def test_studies_on_synthetic_tables(tmp_path: Path):
    songs = tmp_path / "songs.csv"
    windows = tmp_path / "windows.csv"
    with songs.open("w", newline="") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=[
                "song_id",
                "R_s",
                "P_s",
                "R_b",
                "P_b",
                "artist_hotttnesss",
                "artist_familiarity",
                "song_hotttnesss",
                "genre",
                "contextual_breaking_mean",
                "contextual_breaking_max",
                "mean_established_pattern_confidence",
                "rhythmic_rotational_symmetry",
                "rhythmic_reflection_symmetry",
                "ioi_palindrome_symmetry",
                "pitch_transpositional_symmetry",
                "pitch_inversion_symmetry",
                "sequential_contour_symmetry",
                "overall_rhythmic_symmetry",
                "note_density_per_beat",
                "duration_beats",
            ],
        )
        writer.writeheader()
        for i in range(40):
            r = i / 39
            writer.writerow(
                {
                    "song_id": f"s{i}",
                    "R_s": r,
                    "P_s": 1 - r,
                    "R_b": 1 - r,
                    "P_b": r,
                    "artist_hotttnesss": r,
                    "artist_familiarity": 0.4,
                    "song_hotttnesss": "",
                    "genre": "Rock" if i < 20 else "Jazz",
                    "contextual_breaking_mean": 0.1 + 0.01 * (i % 5),
                    "contextual_breaking_max": 0.2,
                    "mean_established_pattern_confidence": 0.6,
                    "rhythmic_rotational_symmetry": r,
                    "rhythmic_reflection_symmetry": r,
                    "ioi_palindrome_symmetry": r,
                    "pitch_transpositional_symmetry": 1 - r,
                    "pitch_inversion_symmetry": 1 - r,
                    "sequential_contour_symmetry": 1 - r,
                    "overall_rhythmic_symmetry": r,
                    "note_density_per_beat": 2.0,
                    "duration_beats": 32,
                }
            )
    with windows.open("w", newline="") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=["song_id", "window_index", "n_windows", "start_time", "end_time", "contextual_breaking"],
        )
        writer.writeheader()
        for i in range(40):
            for w in range(4):
                writer.writerow(
                    {
                        "song_id": f"s{i}",
                        "window_index": w,
                        "n_windows": 4,
                        "start_time": w,
                        "end_time": w + 1,
                        "contextual_breaking": 0.05 if w < 3 else 0.4,
                    }
                )
    out = tmp_path / "studies"
    bundle = run_studies(songs, windows, out, seed=STUDIES_SEED)
    assert bundle["n_songs"] == 40
    assert bundle["n_windows"] == 160
    assert (out / "A_descriptive.csv").is_file()
    assert (out / "B_correlations.csv").is_file()
    assert (out / "FINDINGS.md").is_file()
    assert (out / "I_uncertainty.csv").is_file()
    desc = descriptive(_read_helper(songs))
    assert any(row["feature"] == "R_s" and row["n"] == 40 for row in desc)


def _read_helper(path: Path):
    from midi_symmetry.studies import _read_csv

    return _read_csv(path)
