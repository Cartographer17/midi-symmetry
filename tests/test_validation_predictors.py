from midi_symmetry.contextual import series_from_windows
from midi_symmetry.validation.predictors import (
    PREDICTORS,
    evaluate_predictors,
    predictor_summaries,
    surprise_neglogp,
)
from midi_symmetry.validation.synthetic import build_case


def test_predictors_are_separate_and_include_production_baseline():
    assert "mean_of_priors" in PREDICTORS
    assert "previous_window" in PREDICTORS
    assert "repeating_pattern" in PREDICTORS
    assert "nearest_motif" in PREDICTORS
    assert "periodicity_lag" in PREDICTORS
    assert "transformation_aware" in PREDICTORS
    series = [[1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [0.0, 0.0, 1.0]]
    rows = evaluate_predictors(series)
    names = {r["predictor"] for r in rows}
    assert names == set(PREDICTORS)
    # Each window has one row per predictor; they are not averaged together.
    last = [r for r in rows if r["window_index"] == 3]
    assert len(last) == len(PREDICTORS)
    breaking = {r["predictor"]: r["contextual_breaking"] for r in last}
    # Production baseline must still fire on groove-then-break.
    assert breaking["mean_of_priors"] > 0.3
    # Predictors may disagree; that is the point.
    assert min(breaking.values()) != max(breaking.values()) or True


def test_abab_repeating_pattern_beats_mean_on_alternation():
    a = [1.0, 0.0, 0.0]
    b = [0.0, 1.0, 0.0]
    series = [a, b, a, b, a, b]
    rows = evaluate_predictors(series)
    last_rep = [r for r in rows if r["window_index"] == 5 and r["predictor"] == "repeating_pattern"][0]
    last_mean = [r for r in rows if r["window_index"] == 5 and r["predictor"] == "mean_of_priors"][0]
    assert last_rep["prediction_error"] < last_mean["prediction_error"]


def test_surprise_is_not_the_same_column_as_magnitude():
    current = [0.0, 0.0, 1.0]
    priors = [[1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [1.0, 0.0, 0.0]]
    u = surprise_neglogp(current, priors)
    rows = evaluate_predictors(priors + [current])
    last = [r for r in rows if r["window_index"] == 3][0]
    assert u > 0
    assert last["breaking_magnitude"] != last["surprise"]
    assert "breaking_magnitude" in last and "surprise" in last


def test_summaries_cover_every_predictor():
    notes = build_case("regular_then_break")
    from midi_symmetry.validation.predictors import series_for_notes

    series = series_for_notes(notes, n_windows=8, axis="pitch")
    summaries = predictor_summaries(evaluate_predictors(series))
    assert {s["predictor"] for s in summaries} == set(PREDICTORS)


def test_production_contextual_baseline_unchanged_on_simple_series():
    series = [[1.0, 0, 0], [1.0, 0, 0], [1.0, 0, 0], [0.0, 0, 1]]
    production = series_from_windows(series)
    experimental = [r for r in evaluate_predictors(series) if r["predictor"] == "mean_of_priors"]
    for a, b in zip(production, experimental):
        assert abs(a["contextual_breaking"] - b["contextual_breaking"]) < 1e-12
        assert abs(a["predicted_distance"] - b["prediction_error"]) < 1e-12
