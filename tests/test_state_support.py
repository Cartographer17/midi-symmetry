"""Step 10 support eligibility, kept separate from raw symmetry fits."""

from midi_symmetry.notes import DRUM_CHANNEL, Note
from midi_symmetry.symmetry_state import (
    _repetition_support,
    _soft_actives,
    _transform_support,
    _window_occupy,
    analyze_state_series,
)


def note(
    pitch: int,
    onset: float,
    *,
    channel: int = 0,
    duration: float = 0.2,
) -> Note:
    return Note(pitch=pitch, onset=onset, duration=duration, channel=channel)


def pitch_payload(*, energy: float, attacks: int, pitch_classes: int) -> dict:
    return {
        "pitched_chroma_energy": energy,
        "n_pitched_attacks": attacks,
        "n_occupied_pitch_classes": pitch_classes,
    }


def test_occupy_rule_b_rejects_silence_one_note_and_sparse_two_onsets():
    cases = (
        [],
        [note(60, 0.0)],
        [note(60, 0.0), note(62, 1.0)],
    )
    for notes in cases:
        row = _window_occupy(notes, 4.0)
        assert not row["rotation_support_eligible"]
        assert not row["reflection_support_eligible"]
        assert row["S_rotation"] >= 0
        assert row["S_reflection"] >= 0


def test_occupy_rule_b_accepts_three_distinct_onsets_and_beat_classes():
    row = _window_occupy(
        [note(60, 0.0), note(62, 1.0), note(64, 2.0)],
        4.0,
    )
    assert row["rhythm_energy"] > 0
    assert row["n_distinct_onsets"] == 3
    assert row["n_occupied_beat_classes"] == 3
    assert row["rotation_support_eligible"]
    assert row["reflection_support_eligible"]


def test_one_onset_chord_is_not_occupy_support():
    row = _window_occupy(
        [note(60, 0.0), note(64, 0.0), note(67, 0.0)],
        4.0,
    )
    assert row["n_distinct_onsets"] == 1
    assert row["n_occupied_beat_classes"] == 1
    assert not row["rotation_support_eligible"]
    assert not row["reflection_support_eligible"]


def test_repetition_rule_b_counts_pitched_attacks_not_distinct_onsets():
    single = pitch_payload(energy=1.0, attacks=1, pitch_classes=1)
    dyad = pitch_payload(energy=1.0, attacks=2, pitch_classes=2)
    ostinato = pitch_payload(energy=1.0, attacks=2, pitch_classes=1)

    assert not _repetition_support(single, single)[0]
    assert _repetition_support(dyad, dyad)[0]
    assert _repetition_support(ostinato, ostinato)[0]


def test_drums_only_never_activate_repetition_but_keep_rhythm_repeat():
    drums = [
        note(36, 0.0, channel=DRUM_CHANNEL),
        note(38, 1.0, channel=DRUM_CHANNEL),
        note(42, 2.0, channel=DRUM_CHANNEL),
        note(36, 4.0, channel=DRUM_CHANNEL),
        note(38, 5.0, channel=DRUM_CHANNEL),
        note(42, 6.0, channel=DRUM_CHANNEL),
    ]
    states, _ = analyze_state_series(drums, n_windows=2)
    assert states[1]["S_repetition"] > 0
    assert states[1]["S_rhythm_repeat"] > 0
    assert not states[1]["repetition_support_eligible"]
    assert "repetition" not in states[1]["transform_actives"].split(",")


def test_melodic_transform_support_confidence_boundary():
    payload = pitch_payload(energy=1.0, attacks=4, pitch_classes=4)
    below = {"n": 4, "confidence": 0.499}
    at = {"n": 4, "confidence": 0.500}

    assert not _transform_support("melody", below, payload, payload)[0]
    assert _transform_support("melody", at, payload, payload)[0]


def test_chroma_transform_support_requires_three_pitch_classes_in_both_windows():
    alignment_is_irrelevant = {"n": 99, "confidence": 1.0}
    two_pcs = pitch_payload(energy=1.0, attacks=3, pitch_classes=2)
    three_pcs = pitch_payload(energy=1.0, attacks=3, pitch_classes=3)

    assert not _transform_support(
        "chroma",
        alignment_is_irrelevant,
        two_pcs,
        three_pcs,
    )[0]
    assert _transform_support(
        "chroma",
        {"n": 0, "confidence": 0.0},
        three_pcs,
        three_pcs,
    )[0]


def test_support_filters_activation_without_overwriting_raw_fit():
    scores = {"transposition": 0.95}
    actives, dominant, _ambiguous, _competitor = _soft_actives(
        scores,
        {"transposition": False},
    )
    assert scores["transposition"] == 0.95
    assert actives == []
    assert dominant == "none"


def test_state_rows_expose_auditable_support_fields():
    notes = [
        note(60, 0.0),
        note(64, 0.5),
        note(67, 1.0),
        note(62, 2.0),
        note(66, 2.5),
        note(69, 3.0),
    ]
    states, _ = analyze_state_series(notes, n_windows=2)
    required = {
        "rhythm_energy",
        "n_distinct_onsets",
        "n_occupied_beat_classes",
        "pitched_chroma_energy",
        "n_pitched_attacks",
        "n_occupied_pitch_classes",
        "rotation_support_eligible",
        "rotation_support_reason",
        "reflection_support_eligible",
        "repetition_support_eligible",
        "repetition_support_reason",
        "transposition_support_eligible",
        "transposition_support_source",
        "transposition_support_reason",
        "transposition_melodic_support_eligible",
        "transposition_chroma_support_eligible",
        "transposition_activation_fit",
        "transposition_activation_source",
        "inversion_support_eligible",
        "inversion_support_source",
        "inversion_support_reason",
        "inversion_melodic_support_eligible",
        "inversion_chroma_support_eligible",
        "inversion_activation_fit",
        "inversion_activation_source",
    }
    assert required <= states[1].keys()
    for group in ("transposition", "inversion"):
        assert states[1][f"{group}_support_eligible"] == (
            states[1][f"{group}_melodic_support_eligible"]
            or states[1][f"{group}_chroma_support_eligible"]
        )
        activation_source = states[1][f"{group}_activation_source"]
        if activation_source != "none":
            support_source = "melodic" if activation_source == "melody" else "chroma"
            assert states[1][f"{group}_{support_source}_support_eligible"]
