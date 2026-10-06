import csv

import pytest

import midi_symmetry.symmetry_state as state_model
from midi_symmetry.threshold_sweep import DEFAULTS, PARAMETERS, main, sweep_rows
from midi_symmetry.validation.state_prototype import STATE_CASES, score_state_case


def _single_value_grid(**overrides):
    grid = {name: (value,) for name, value in DEFAULTS.items()}
    grid.update(overrides)
    return grid


def test_default_sweep_preserves_current_labels_and_constants():
    original = {
        name: getattr(state_model, name)
        for name in PARAMETERS
        if name != "CONFIDENCE_GATE"
    }
    original["AMBIGUITY_FLOOR"] = state_model.AMBIGUITY_FLOOR
    expected = {
        case: [row["transition_type"] for row in score_state_case(case)[1]]
        for case in STATE_CASES
    }
    rows = sweep_rows(_single_value_grid())

    assert rows[0]["record_type"] == "metadata"
    assert rows[0]["note"] == "BROKEN_MAX is not a parameter of the classifier."
    assert len(rows) == len(STATE_CASES) + 1
    for row in rows[1:]:
        assert row["is_default"] is True
        assert row["AMBIGUITY_FLOOR"] == pytest.approx(row["ACTIVE_MIN"] - 0.05)
        assert row["transition_types"].split("|") == expected[row["case"]]
    assert {
        name: getattr(state_model, name)
        for name in original
    } == original


def test_grid_varies_every_classifier_parameter():
    for name in PARAMETERS:
        alternate = DEFAULTS[name] + (1 if isinstance(DEFAULTS[name], int) else 0.01)
        rows = sweep_rows(_single_value_grid(**{name: (DEFAULTS[name], alternate)}))
        assert len(rows) == 2 * len(STATE_CASES) + 1
        assert {row[name] for row in rows[1:]} == {DEFAULTS[name], alternate}
        assert all(
            row["AMBIGUITY_FLOOR"] == pytest.approx(row["ACTIVE_MIN"] - 0.05)
            for row in rows[1:]
        )


def test_module_cli_requires_local_out_and_writes_csv(tmp_path):
    with pytest.raises(SystemExit):
        main([])

    out = tmp_path / "threshold_sweep.csv"
    args = ["--out", str(out)]
    for flag, value in (
        ("--active-min", DEFAULTS["ACTIVE_MIN"]),
        ("--weak-drop", DEFAULTS["WEAK_DROP"]),
        ("--confidence-gate", DEFAULTS["CONFIDENCE_GATE"]),
        ("--ambiguity-gap", DEFAULTS["AMBIGUITY_GAP"]),
        ("--recovery-horizon", DEFAULTS["RECOVERY_HORIZON"]),
        ("--persistence-min", DEFAULTS["PERSISTENCE_MIN"]),
    ):
        args.extend((flag, str(value)))
    assert main(args) == 0
    with out.open(encoding="utf-8", newline="") as handle:
        rows = list(csv.DictReader(handle))
    assert len(rows) == len(STATE_CASES) + 1
    assert rows[0]["note"] == "BROKEN_MAX is not a parameter of the classifier."
