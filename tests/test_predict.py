"""Equality and dependency locks for shared periodicity prediction."""

import ast
import hashlib
import json
from pathlib import Path

from midi_symmetry.predict import periodicity_lag_detail, predict_periodicity_lag
from midi_symmetry.validation import predictors
from midi_symmetry.validation.state_prototype import STATE_CASES, score_state_case


def test_validation_reexports_periodicity_helpers():
    assert predictors.periodicity_lag_detail is periodicity_lag_detail
    assert predictors.predict_periodicity_lag is predict_periodicity_lag


def test_symmetry_state_does_not_import_validation():
    source = Path(__file__).parents[1] / "src" / "midi_symmetry" / "symmetry_state.py"
    tree = ast.parse(source.read_text(encoding="utf-8"))
    imports = [
        alias.name
        for node in ast.walk(tree)
        if isinstance(node, (ast.Import, ast.ImportFrom))
        for alias in node.names
    ]
    modules = [
        node.module or ""
        for node in ast.walk(tree)
        if isinstance(node, ast.ImportFrom)
    ]
    assert not any(name.startswith("midi_symmetry.validation") for name in imports + modules)


def test_lag_columns_and_transition_types_match_pre_move_snapshots():
    snapshots = {
        "preservation_aaaa": "ee2c54c1222321bf275679f7d4e20c2813a5f05efdea9eb83f53292d421e1885",
        "break_aaab": "2b870614791e0c9ae6411f3175c7c46622e715000467f2e04d2da1256030afb9",
        "new_irregular_then_aaaa": "fdaf59cd5ac1c8ab17c0db0af2e4e64e71ec1bc231b7f719a016f8b5cc8fe1f1",
        "transform_sequence": "2ab1d5463fe19fe8b89dc788e602d32cab5354e4ee28cb7c8bf842d1b6eb159e",
        "transform_then_repeat": "63f5299d8a150494a7833af6b10d3eab40bad3f096460f277766fd8f8bb605dd",
        "invert_sequence": "5906224ecbc85019e0abc220dc0dcf6c63348e3f973b1381125e48e704140439",
        "rotation_to_reflection": "86a8dfbc115cca08c58bf780fd6db8769a21208aad74b0643c5a489f3fc6a17e",
        "transient_break": "bca792efcac28dd07bc3d96e81abe53250ba1e0d5b9fbc6e4c5929583dcf65f0",
        "permanent_regime": "8248f74d5dc929dff89061385fef917ecf2d90362a090b9d7cdc0d519aad69b9",
        "ambiguous_multi": "ee2c54c1222321bf275679f7d4e20c2813a5f05efdea9eb83f53292d421e1885",
    }
    keys = (
        "periodicity_lag",
        "periodicity_lag_confidence",
        "periodicity_lag_error",
        "periodicity_lag_is_one",
        "periodicity_beats_previous",
        "periodicity_lag_margin",
    )
    assert set(snapshots) == set(STATE_CASES)
    for name in STATE_CASES:
        states, transitions = score_state_case(name)
        lag_rows = [{key: row[key] for key in keys} for row in states]
        labels = [row["transition_type"] for row in transitions]
        payload = json.dumps([lag_rows, labels], sort_keys=True, separators=(",", ":"))
        assert hashlib.sha256(payload.encode()).hexdigest() == snapshots[name]
