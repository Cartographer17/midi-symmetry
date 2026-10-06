"""Step 10 comparison of winner-first and support-first T/I source policies."""

import pytest

from midi_symmetry.symmetry_state import (
    ACTIVE_MIN,
    _raw_cont_map,
    _support_first_candidate,
    _support_map,
)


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
