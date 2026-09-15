from midi_symmetry.states import label_step, label_windows
from midi_symmetry.transform_breaking import evaluate_transform_breaking
from midi_symmetry.validation.redesign import targeted_perturbations, transform_breaking_tables
from midi_symmetry.validation.synthetic import build_case


def test_breaking_is_c_times_d_and_not_collapsed():
    notes = build_case("regular_then_break")
    rows = evaluate_transform_breaking(notes, n_windows=8)
    groups = {r["group"] for r in rows}
    assert {"rotation", "reflection", "repetition", "transposition", "inversion"} <= groups
    for row in rows:
        expected = min(1.0, max(0.0, row["confidence"] * row["deviation"]))
        assert abs(row["breaking"] - expected) < 1e-9
        assert "confidence" in row and "deviation" in row and "breaking" in row


def test_labels_cover_documented_states():
    assert label_step(0.8, 0.05) == "preserved"
    assert label_step(0.8, 0.30) == "weakened"
    assert label_step(0.8, 0.60) == "broken"
    assert label_step(0.8, 0.60, other_low_d=True) == "transformed"
    assert label_step(0.1, 0.1) in {"new_established", "unestablished"}


def test_targeted_perturbation_records_accidental_symmetry():
    rows = targeted_perturbations()
    assert {r["target_g"] for r in rows} == {
        "rotation",
        "reflection",
        "repetition",
        "transposition",
        "inversion",
    }
    for row in rows:
        assert "target_destroyed" in row
        assert "accidental_symmetry" in row
        assert "n_accidental_rises" in row
        assert "target_delta" in row


def test_similar_stratum_groups_by_track():
    from midi_symmetry.validation.redesign import _similar

    rows = [
        {"msd_track_id": "TRAAAAA1234567890", "duration_beats": 100.0},
        {"msd_track_id": "TRAAAAA1234567890", "duration_beats": 105.0},
        {"msd_track_id": "TRBBBBB1234567890", "duration_beats": 50.0},
        {"msd_track_id": "TRBBBBB1234567890", "duration_beats": 200.0},
    ]
    kept = _similar(rows, "duration_beats", 0.15)
    ids = {r["msd_track_id"] for r in kept}
    assert "TRAAAAA1234567890" in ids
    assert "TRBBBBB1234567890" not in ids
    notes = {"regular_then_break": build_case("regular_then_break")}
    long_rows, summaries, transitions = transform_breaking_tables(notes)
    assert long_rows and summaries and transitions
    assert "dominant" in transitions[0]
    assert any(k.startswith("label_") for k in transitions[0])
    labeled = label_windows(long_rows)
    assert labeled[0]["window_index"] == 0
