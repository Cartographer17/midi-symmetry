"""Analysis-only checks for proposed repetition support alternatives."""

from __future__ import annotations

from dataclasses import dataclass

import pytest

from midi_symmetry.form import chroma_windows
from midi_symmetry.notes import Note
from midi_symmetry.symmetry_state import _continuation


@dataclass(frozen=True)
class WindowSupport:
    pitched_energy: bool
    n_pitched_attacks: int
    n_distinct_pitched_onsets: int


def _supported(rule: str, prior: WindowSupport, current: WindowSupport) -> bool:
    if not prior.pitched_energy or not current.pitched_energy:
        return False
    if rule == "A":
        return True
    if rule == "B":
        return prior.n_pitched_attacks >= 2 and current.n_pitched_attacks >= 2
    if rule == "C":
        return (
            prior.n_distinct_pitched_onsets >= 3
            and current.n_distinct_pitched_onsets >= 3
        )
    raise AssertionError(rule)


CASES = {
    "one_onset_single_pitch": (
        WindowSupport(True, 1, 1),
        WindowSupport(True, 1, 1),
        {"A"},
    ),
    "one_onset_chord": (
        WindowSupport(True, 3, 1),
        WindowSupport(True, 3, 1),
        {"A", "B"},
    ),
    "single_pitch_three_onset_ostinato": (
        WindowSupport(True, 3, 3),
        WindowSupport(True, 3, 3),
        {"A", "B", "C"},
    ),
    "normal_motif": (
        WindowSupport(True, 6, 3),
        WindowSupport(True, 6, 3),
        {"A", "B", "C"},
    ),
    "sustained_overlap_without_current_attack": (
        WindowSupport(True, 1, 1),
        WindowSupport(True, 0, 0),
        {"A"},
    ),
    "drums_only": (
        WindowSupport(False, 0, 0),
        WindowSupport(False, 0, 0),
        set(),
    ),
    "pitched_then_drums": (
        WindowSupport(True, 3, 3),
        WindowSupport(False, 0, 0),
        set(),
    ),
}


@pytest.mark.parametrize("name", CASES)
def test_candidate_repetition_support_edge_cases(name: str):
    prior, current, expected = CASES[name]
    actual = {
        rule for rule in ("A", "B", "C") if _supported(rule, prior, current)
    }
    assert actual == expected


def test_rule_b_does_not_require_multiple_pitch_classes():
    # The support record deliberately has no distinct-pitch-class field.
    single_pitch_ostinato = WindowSupport(
        pitched_energy=True,
        n_pitched_attacks=3,
        n_distinct_pitched_onsets=3,
    )
    assert _supported("B", single_pitch_ostinato, single_pitch_ostinato)


def test_drums_only_fallback_can_score_as_chroma_repetition_today():
    drums = [
        Note(pitch=36, onset=0.25, duration=0.1, velocity=80, channel=9),
        Note(pitch=36, onset=1.25, duration=0.1, velocity=80, channel=9),
    ]
    chroma = chroma_windows(drums, start=0.0, end=2.0, k=2)

    assert len(chroma[0]) == len(chroma[1]) == 1
    assert chroma[0][0] > 0 and chroma[1][0] > 0

    previous = {"rhythm": [1.0, 0.0], "chroma": chroma[0], "notes": []}
    current = {"rhythm": [0.0, 1.0], "chroma": chroma[1], "notes": []}
    result = _continuation(previous, current)

    assert result["S_repetition"] == pytest.approx(1.0)
    assert result["S_rhythm_repeat"] == pytest.approx(0.0)

    no_pitched_support = WindowSupport(False, 0, 0)
    assert all(
        not _supported(rule, no_pitched_support, no_pitched_support)
        for rule in ("A", "B", "C")
    )


def test_repetition_state_uses_chroma_not_rhythm_similarity():
    previous = {"rhythm": [1.0, 0.0], "chroma": [1.0, 0.0], "notes": []}
    current = {"rhythm": [0.0, 1.0], "chroma": [1.0, 0.0], "notes": []}
    result = _continuation(previous, current)

    assert result["S_repetition"] == pytest.approx(1.0)
    assert result["S_rhythm_repeat"] == pytest.approx(0.0)
