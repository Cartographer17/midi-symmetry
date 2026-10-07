"""Step 11 factorized transition semantics."""

import pytest

from midi_symmetry.symmetry_state import _factorized_transition
from midi_symmetry.validation.state_prototype import score_state_case


GROUPS = ("a", "b", "c")


@pytest.mark.parametrize(
    ("prior", "current", "establishment", "membership"),
    [
        ([], [], "unestablished", "none"),
        ([], ["a"], "newly_established", "expanded"),
        (["a"], [], "lost", "contracted"),
        (["a"], ["a"], "remains_established", "none"),
        (["a"], ["a", "b"], "remains_established", "expanded"),
        (["a", "b"], ["a"], "remains_established", "contracted"),
        (
            ["a", "b"],
            ["b", "c"],
            "remains_established",
            "partial_reconfiguration",
        ),
        (
            ["a"],
            ["b"],
            "remains_established",
            "total_reconfiguration",
        ),
    ],
)
def test_factorized_transition_truth_table(
    prior,
    current,
    establishment,
    membership,
):
    values = {"a": 0.1, "b": 0.2, "c": 0.3}
    result = _factorized_transition(
        "block",
        GROUPS,
        prior,
        current,
        values,
        values,
    )
    assert result["block_establishment_change"] == establishment
    assert result["block_membership_change"] == membership
    assert result["block_kept_groups"] == ",".join(g for g in GROUPS if g in set(prior) & set(current))
    assert result["block_lost_groups"] == ",".join(g for g in GROUPS if g in set(prior) - set(current))
    assert result["block_gained_groups"] == ",".join(g for g in GROUPS if g in set(current) - set(prior))


def test_first_window_is_initial_with_null_deltas():
    result = _factorized_transition(
        "block",
        GROUPS,
        [],
        ["b"],
        None,
        {"a": 0.1, "b": 0.2, "c": 0.3},
    )
    assert result["block_establishment_change"] == "initial"
    assert result["block_membership_change"] == "initial"
    assert result["block_observed"] is True
    assert result["block_kept_groups"] == ""
    assert result["block_lost_groups"] == ""
    assert result["block_gained_groups"] == ""
    assert all(result[f"block_{group}_score_delta"] is None for group in GROUPS)


def test_unobserved_block_is_not_an_observed_empty_set():
    result = _factorized_transition(
        "block",
        GROUPS,
        [],
        [],
        None,
        {"a": 0.0, "b": 0.0, "c": 0.0},
        observed=False,
    )
    assert result["block_observed"] is False
    assert result["block_establishment_change"] == "unobserved"
    assert result["block_membership_change"] == "unobserved"
    assert result["block_kept_groups"] == ""
    assert result["block_lost_groups"] == ""
    assert result["block_gained_groups"] == ""
    assert all(result[f"block_{group}_score_delta"] is None for group in GROUPS)


def test_transition_rows_use_full_raw_fit_deltas():
    states, transitions = score_state_case("rotation_to_reflection")
    assert len(states) == len(transitions)
    first = transitions[0]
    assert first["occupy_observed"] is True
    assert first["occupy_establishment_change"] == "initial"
    assert first["occupy_membership_change"] == "initial"
    assert first["continuation_observed"] is False
    assert first["continuation_establishment_change"] == "unobserved"
    assert first["continuation_membership_change"] == "unobserved"
    for group in ("rotation", "reflection"):
        assert first[f"occupy_{group}_score_delta"] is None
    for group in ("repetition", "transposition", "inversion"):
        assert first[f"continuation_{group}_score_delta"] is None

    continuation_first = transitions[1]
    assert continuation_first["continuation_observed"] is True
    assert continuation_first["continuation_establishment_change"] == "initial"
    assert continuation_first["continuation_membership_change"] == "initial"
    for set_name in ("kept", "lost", "gained"):
        assert first[f"occupy_{set_name}_groups"] == ""
        assert continuation_first[f"continuation_{set_name}_groups"] == ""
    for group in ("repetition", "transposition", "inversion"):
        assert continuation_first[f"continuation_{group}_score_delta"] is None

    for index in range(1, len(states)):
        transition = transitions[index]
        for group in ("rotation", "reflection"):
            assert transition[f"occupy_{group}_score_delta"] == pytest.approx(
                states[index][f"S_{group}"] - states[index - 1][f"S_{group}"]
            )
    for index in range(2, len(states)):
        transition = transitions[index]
        for group in ("repetition", "transposition", "inversion"):
            assert transition[f"continuation_{group}_score_delta"] == pytest.approx(
                states[index][f"S_{group}"] - states[index - 1][f"S_{group}"]
            )


def test_observed_empty_to_nonempty_is_newly_established():
    values = {"a": 0.1, "b": 0.2, "c": 0.3}
    result = _factorized_transition(
        "block",
        GROUPS,
        [],
        ["b"],
        values,
        values,
    )
    assert result["block_establishment_change"] == "newly_established"
    assert result["block_membership_change"] == "expanded"
    assert result["block_gained_groups"] == "b"


def test_occupy_and_continuation_remain_separate():
    _states, transitions = score_state_case("rotation_to_reflection")

    replacement = transitions[3]
    assert replacement["occupy_establishment_change"] == "lost"
    assert replacement["occupy_membership_change"] == "contracted"
    assert replacement["continuation_establishment_change"] == "remains_established"
    assert replacement["continuation_membership_change"] == "partial_reconfiguration"

    final = transitions[7]
    assert final["occupy_establishment_change"] == "lost"
    assert final["occupy_membership_change"] == "contracted"
    assert final["continuation_establishment_change"] == "remains_established"
    assert final["continuation_membership_change"] == "none"


def test_aaab_contraction_does_not_become_establishment_loss():
    _states, transitions = score_state_case("break_aaab")
    boundary = transitions[6]
    assert boundary["continuation_establishment_change"] == "remains_established"
    assert boundary["continuation_membership_change"] == "contracted"
    assert boundary["continuation_lost_groups"] == "repetition"
    assert boundary["occupy_membership_change"] == "none"
    assert boundary["transition_type"] == "breaking"  # Legacy compatibility.
