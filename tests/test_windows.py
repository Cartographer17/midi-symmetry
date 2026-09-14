from midi_symmetry.contextual import (
    contextual_breaking,
    pattern_confidence,
    predicted_distance,
    series_from_windows,
)
from midi_symmetry.analyze import analyze_notes
from midi_symmetry.fixtures import asymmetric_notes, groove_then_break_notes, symmetric_notes
from midi_symmetry.summaries import summarize_windows
from midi_symmetry.weights import (
    PITCH_SYMMETRY_WEIGHTS,
    RHYTHM_SYMMETRY_WEIGHTS,
    song_coords,
    weighted_mean,
)
from midi_symmetry.windows import WINDOW_COLUMNS, build_windows


def test_confidence_zero_until_two_priors():
    a = [1.0, 0.0, 0.0]
    series = series_from_windows([a, a, a])
    assert series[0]["established_pattern_confidence"] == 0.0
    assert series[0]["contextual_breaking"] == 0.0
    assert series[1]["established_pattern_confidence"] == 0.0
    assert series[1]["contextual_breaking"] == 0.0
    assert series[2]["established_pattern_confidence"] > 0.9
    assert series[2]["contextual_breaking"] < 0.1


def test_established_then_violate_is_a_breaking_event():
    a = [1.0, 0.0, 0.0]
    b = [0.0, 0.0, 1.0]
    series = series_from_windows([a, a, a, a, b])
    assert series[-1]["established_pattern_confidence"] > 0.85
    assert series[-1]["predicted_distance"] > 0.5
    assert series[-1]["contextual_breaking"] > 0.4
    assert series[3]["contextual_breaking"] < series[-1]["contextual_breaking"]


def test_irregular_from_the_start_has_low_breaking():
    vecs = [
        [1.0, 0.0, 0.0],
        [0.0, 1.0, 0.0],
        [0.0, 0.0, 1.0],
        [1.0, 0.0, 0.0],
        [0.0, 1.0, 0.0],
    ]
    series = series_from_windows(vecs)
    mean_b = sum(row["contextual_breaking"] for row in series) / len(series)
    assert mean_b < 0.35
    # Contrast: same length, established then violate.
    established = series_from_windows([[1.0, 0.0, 0.0]] * 4 + [[0.0, 0.0, 1.0]])
    assert established[-1]["contextual_breaking"] > max(row["contextual_breaking"] for row in series)


def test_no_pattern_means_zero_distance():
    assert predicted_distance([0.0, 1.0], None) == 0.0
    assert pattern_confidence([[1.0, 0.0]]) == 0.0
    silent_after = contextual_breaking([0.0, 0.0], [[1.0, 0.0], [1.0, 0.0]])
    assert silent_after["predicted_distance"] == 1.0
    assert silent_after["contextual_breaking"] > 0.5


def test_window_table_schema_and_first_row_has_zero_confidence():
    rows = build_windows(symmetric_notes(), song_id="demo")
    assert rows
    assert rows[0]["established_pattern_confidence"] == 0.0
    assert rows[0]["contextual_breaking"] == 0.0
    assert rows[0]["window_index"] == 0
    assert rows[-1]["window_index"] == rows[-1]["n_windows"] - 1
    for col in WINDOW_COLUMNS:
        assert col in rows[0]
    times = [row["start_time"] for row in rows]
    assert times == sorted(times)
    assert rows[0]["song_id"] == "demo"


def test_window_count_matches_form_windows():
    scores = analyze_notes(symmetric_notes())
    windows = scores.details["windows"]
    assert len(windows) == scores.details["form"]["windows"]
    assert windows[0]["start_time"] == scores.details["form"]["start"]
    assert abs(windows[-1]["end_time"] - scores.details["form"]["end"]) < 1e-9


def test_groove_then_break_peaks_later_than_ostinato():
    groove = build_windows(symmetric_notes())
    changed = build_windows(groove_then_break_notes())
    irregular = build_windows(asymmetric_notes())
    assert changed
    groove_max = max(row["contextual_breaking"] for row in groove)
    changed_max = max(row["contextual_breaking"] for row in changed)
    irregular_mean = sum(row["contextual_breaking"] for row in irregular) / len(irregular)
    assert changed_max > groove_max
    # Irregular-from-the-start should not look like a strong event sequence.
    assert irregular_mean < changed_max
    peak = max(changed, key=lambda row: row["contextual_breaking"])
    assert peak["window_index"] >= peak["n_windows"] // 2


def test_song_summaries_from_windows():
    rows = build_windows(groove_then_break_notes())
    summary = summarize_windows(rows)
    assert summary["n_windows"] == len(rows)
    assert summary["contextual_breaking_max"] == max(r["contextual_breaking"] for r in rows)
    assert 0.0 <= summary["contextual_breaking_strongest_event_location"] <= 1.0
    assert "rhythm_contextual_breaking_mean" in summary
    assert "pitch_contextual_breaking_n_events" in summary


def test_overall_symmetry_is_transparent_weighted_mean():
    scores = analyze_notes(symmetric_notes())
    comps = scores.details["components"]
    assert abs(scores.overall_rhythmic_symmetry - weighted_mean(comps, RHYTHM_SYMMETRY_WEIGHTS)) < 1e-12
    assert abs(scores.overall_pitch_symmetry - weighted_mean(comps, PITCH_SYMMETRY_WEIGHTS)) < 1e-12
    z = scores.details["coords"]
    assert z == song_coords(scores.overall_rhythmic_symmetry, scores.overall_pitch_symmetry)
    assert abs(z["R_b"] - (1.0 - z["R_s"])) < 1e-12
    assert abs(z["P_b"] - (1.0 - z["P_s"])) < 1e-12
    # Components remain available; z does not replace them.
    for key in RHYTHM_SYMMETRY_WEIGHTS:
        assert key in comps
    for key in PITCH_SYMMETRY_WEIGHTS:
        assert key in comps
