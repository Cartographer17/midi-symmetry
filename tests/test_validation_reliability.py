from midi_symmetry.validation.reliability import (
    attach_match_scores,
    cap_midis_per_track,
    icc1,
    reliability_table,
    synthetic_multirealization_rows,
)


def test_icc_perfect_agreement():
    groups = [[1.0, 1.0], [0.0, 0.0], [0.5, 0.5]]
    stats = icc1(groups)
    assert stats["icc"] is not None
    assert stats["icc"] > 0.99


def test_icc_no_agreement():
    groups = [[0.0, 1.0], [0.2, 0.8], [0.4, 0.6]]
    stats = icc1(groups)
    assert stats["icc"] is not None
    assert stats["icc"] < 0.2


def test_synthetic_multirealization_has_higher_between_than_within_on_pitch():
    rows = synthetic_multirealization_rows(n_realizations=4)
    table = {r["feature"]: r for r in reliability_table(rows)}
    # Constructed songs differ; jitter is small. Pitch necklace should separate songs.
    pitch = table["pitch_transpositional_symmetry"]
    assert pitch["icc"] is not None
    assert pitch["icc"] > 0.8
    # Do not hide a weak rhythm result if it appears.
    rhythm = table["rhythmic_rotational_symmetry"]
    assert "icc" in rhythm


def test_attach_and_cap_midis():
    items = [
        {"msd_track_id": "TRA", "midi_md5": "a", "match_score": None},
        {"msd_track_id": "TRA", "midi_md5": "b", "match_score": None},
        {"msd_track_id": "TRA", "midi_md5": "c", "match_score": None},
    ]
    scores = {"TRA": {"a": 0.2, "b": 0.9, "c": 0.5}}
    filled = attach_match_scores(items, scores)
    assert [r["match_score"] for r in filled] == [0.2, 0.9, 0.5]
    capped = cap_midis_per_track(filled, max_midis=2)
    assert [r["midi_md5"] for r in capped] == ["b", "c"]
