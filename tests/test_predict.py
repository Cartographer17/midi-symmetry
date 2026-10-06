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
        "new_irregular_then_aaaa": "5f2ed2190c3684ba079b88b90284a82b51c91eb6f46cdb047cad79d7697e5055",
        "transform_sequence": "2ab1d5463fe19fe8b89dc788e602d32cab5354e4ee28cb7c8bf842d1b6eb159e",
        "transform_then_repeat": "63f5299d8a150494a7833af6b10d3eab40bad3f096460f277766fd8f8bb605dd",
        "invert_sequence": "5906224ecbc85019e0abc220dc0dcf6c63348e3f973b1381125e48e704140439",
        "rotation_to_reflection": "4b37cec48247eb095a5496c033eb98c48e59bbc45f6074fdfa70020bf0c01a4e",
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
