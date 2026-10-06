"""Step 10 comparison of winner-first and support-first T/I source policies."""

from copy import deepcopy

import pytest

from midi_symmetry.symmetry_state import (
    ACTIVE_MIN,
    _build_transitions,
    _occupy_map,
    _raw_cont_map,
    _soft_actives,
    _support_first_candidate,
    _support_map,
)
from midi_symmetry.validation.state_prototype import STATE_CASES, score_state_case


def winner_first(
    melodic_fit: float,
    chroma_fit: float,
    melodic_supported: bool,
    chroma_supported: bool,
) -> tuple[float, str]:
    """Mirror policy A without changing the production implementation."""
    if melodic_fit >= chroma_fit:
        return (melodic_fit if melodic_supported else 0.0), "melody"
    return (chroma_fit if chroma_supported else 0.0), "chroma"


@pytest.mark.parametrize("group", ("transposition", "inversion"))
@pytest.mark.parametrize(
    (
        "melodic_fit",
        "chroma_fit",
        "melodic_supported",
        "chroma_supported",
        "expected_a",
        "expected_b",
    ),
    (
        # Unsupported higher melodic fit suppresses a supported chroma fit in A.
        (0.90, 0.80, False, True, (0.0, "melody"), (0.80, "chroma")),
        # Unsupported higher chroma fit suppresses a supported melodic fit in A.
        (0.80, 0.90, True, False, (0.0, "chroma"), (0.80, "melody")),
        # Both supported: both policies choose the same higher raw candidate.
        (0.90, 0.80, True, True, (0.90, "melody"), (0.90, "melody")),
        # Neither supported: neither policy supplies an activation fit.
        (0.90, 0.80, False, False, (0.0, "melody"), (0.0, "none")),
    ),
)
def test_winner_first_vs_support_first_counterexamples(
    group: str,
    melodic_fit: float,
    chroma_fit: float,
    melodic_supported: bool,
    chroma_supported: bool,
    expected_a: tuple[float, str],
    expected_b: tuple[float, str],
):
    del group  # Source selection is intentionally identical for T and I.
    assert winner_first(
        melodic_fit,
        chroma_fit,
        melodic_supported,
        chroma_supported,
    ) == expected_a
    assert _support_first_candidate(
        melodic_fit,
        chroma_fit,
        melodic_supported,
        chroma_supported,
    ) == expected_b


@pytest.mark.parametrize("group", ("transposition", "inversion"))
def test_policy_b_can_recover_an_active_supported_runner_up(group: str):
    fit, source = _support_first_candidate(0.90, 0.80, False, True)
    assert fit >= ACTIVE_MIN
    assert source == "chroma"


def test_policy_b_diagnostics_do_not_change_policy_a_activation_inputs():
    row = {
        "S_repetition": 0.0,
        "S_transposition": 0.90,
        "S_inversion": 0.90,
        "rotation_support_eligible": False,
        "reflection_support_eligible": False,
        "repetition_support_eligible": False,
        "transposition_support_eligible": False,
        "inversion_support_eligible": False,
        "transposition_activation_fit": 0.80,
        "transposition_activation_source": "chroma",
        "inversion_activation_fit": 0.80,
        "inversion_activation_source": "chroma",
    }
    assert _raw_cont_map(row)["transposition"] == 0.90
    assert _raw_cont_map(row)["inversion"] == 0.90
    assert not _support_map(row)["transposition"]
    assert not _support_map(row)["inversion"]


def policy_b_rows(states: list[dict]) -> tuple[list[dict], list[dict]]:
    """Recompute activation only; retain the current legacy transition logic."""
    states = deepcopy(states)
    for row in states:
        support = _support_map(row)
        occupy = _occupy_map(row)
        continuation = {
            "repetition": float(row.get("S_repetition") or 0),
            "transposition": float(row.get("transposition_activation_fit") or 0),
            "inversion": float(row.get("inversion_activation_fit") or 0),
        }
        policy_b_support = {
            "repetition": support["repetition"],
            "transposition": row["transposition_activation_source"] != "none",
            "inversion": row["inversion_activation_source"] != "none",
        }
        occ_act, occ_dom, occ_amb, occ_rival = _soft_actives(occupy, support)
        tr_act, tr_dom, tr_amb, tr_rival = _soft_actives(
            continuation,
            policy_b_support,
        )
        actives = list(dict.fromkeys(tr_act + occ_act))
        if tr_dom != "none":
            dominant, ambiguous, rival = tr_dom, tr_amb, tr_rival
        else:
            dominant, ambiguous, rival = occ_dom, occ_amb, occ_rival
        row["active_groups"] = ",".join(actives) if actives else ""
        row["occupy_actives"] = ",".join(occ_act)
        row["transform_actives"] = ",".join(tr_act)
        row["n_active"] = len(actives)
        row["dominant_g"] = dominant
        row["ambiguous"] = bool(ambiguous or len(tr_act) > 1)
        row["competitor_g"] = rival
    return states, _build_transitions(states)


def test_policy_a_vs_b_state_case_differences_are_explicit():
    expected = {
        name: {"state_windows": [], "legacy_label_windows": []}
        for name in STATE_CASES
    }
    expected["new_irregular_then_aaaa"] = {
        "state_windows": [4],
        "legacy_label_windows": [4, 5],
    }
    expected["rotation_to_reflection"] = {
        "state_windows": [3, 4],
        "legacy_label_windows": [3, 4],
    }

    actual = {}
    for name in STATE_CASES:
        policy_a_states, policy_a_transitions = score_state_case(name)
        policy_b_states, policy_b_transitions = policy_b_rows(policy_a_states)
        actual[name] = {
            "state_windows": [
                index
                for index, (policy_a, policy_b) in enumerate(
                    zip(policy_a_states, policy_b_states)
                )
                if (
                    policy_a["active_groups"],
                    policy_a["dominant_g"],
                )
                != (
                    policy_b["active_groups"],
                    policy_b["dominant_g"],
                )
            ],
            "legacy_label_windows": [
                index
                for index, (policy_a, policy_b) in enumerate(
                    zip(policy_a_transitions, policy_b_transitions)
                )
                if policy_a["transition_type"] != policy_b["transition_type"]
            ],
        }

    assert actual == expected
