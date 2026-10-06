"""Analysis-only proof checks for raw versus gated T/I activation."""

from __future__ import annotations

import pytest

import midi_symmetry.symmetry_state as state_model
from midi_symmetry.thresholds import ACTIVE_MIN, CONFIDENCE_GATE


RULES = ("A", "B", "C")
GROUPS = ("transposition", "inversion")
BOUNDARY_SCORES = (0.0, 0.499, 0.5, 0.699999, 0.7, 0.700001, 1.0)
BOUNDARY_CONFIDENCES = (0.0, 0.499, 0.5, 0.500001, 1.0)


def _melodic_support(rule: str, confidence: float) -> bool:
    """Rules evaluated with all non-confidence counts high enough to pass."""
    n = 4
    pitched_onsets_each = 3
    if rule == "A":
        return n >= 2 and confidence >= CONFIDENCE_GATE
    if rule == "B":
        return n >= 3 and confidence >= CONFIDENCE_GATE and n * confidence >= 2
    if rule == "C":
        return (
            pitched_onsets_each >= 3
            and n >= 3
            and confidence >= CONFIDENCE_GATE
            and n * confidence >= 2
        )
    raise AssertionError(rule)


def _chroma_support(rule: str) -> bool:
    """Rules evaluated with positive energy and sufficient counts."""
    occupied_pitch_classes_each = 3
    pitched_onsets_each = 3
    if rule == "A":
        return occupied_pitch_classes_each >= 2
    if rule == "B":
        return occupied_pitch_classes_each >= 3
    if rule == "C":
        return pitched_onsets_each >= 3 and occupied_pitch_classes_each >= 2
    raise AssertionError(rule)


def _raw_active(raw_fit: float, supported: bool) -> bool:
    return supported and raw_fit >= ACTIVE_MIN


def _gated_active(raw_fit: float, confidence: float, supported: bool) -> bool:
    return supported and state_model._gated(raw_fit, confidence) >= ACTIVE_MIN


@pytest.mark.parametrize("group", GROUPS)
@pytest.mark.parametrize("rule", RULES)
@pytest.mark.parametrize("raw_fit", BOUNDARY_SCORES)
@pytest.mark.parametrize("confidence", BOUNDARY_CONFIDENCES)
def test_melodic_raw_and_gated_activation_are_equivalent_under_support(
    group: str,
    rule: str,
    raw_fit: float,
    confidence: float,
):
    del group  # The production gate is shared by transposition and inversion.
    supported = _melodic_support(rule, confidence)
    assert _raw_active(raw_fit, supported) == _gated_active(
        raw_fit, confidence, supported
    )


@pytest.mark.parametrize("group", GROUPS)
@pytest.mark.parametrize("rule", RULES)
@pytest.mark.parametrize("raw_fit", BOUNDARY_SCORES)
def test_chroma_raw_and_gated_activation_are_equivalent_under_support(
    group: str,
    rule: str,
    raw_fit: float,
):
    del group
    # _continuation stores the winning chroma fit itself as confidence.
    confidence = raw_fit
    supported = _chroma_support(rule)
    assert _raw_active(raw_fit, supported) == _gated_active(
        raw_fit, confidence, supported
    )


@pytest.mark.parametrize("group", GROUPS)
@pytest.mark.parametrize("rule", RULES)
def test_low_confidence_counterexample_is_removed_by_each_melodic_support_rule(
    group: str,
    rule: str,
):
    del group
    raw_fit = ACTIVE_MIN
    confidence = CONFIDENCE_GATE - 0.001

    assert raw_fit >= ACTIVE_MIN
    assert state_model._gated(raw_fit, confidence) < ACTIVE_MIN
    assert not _melodic_support(rule, confidence)
    assert not _raw_active(raw_fit, supported=False)
    assert not _gated_active(raw_fit, confidence, supported=False)


def test_continuation_records_source_specific_confidence(monkeypatch):
    """Exercise the current melodic and chroma confidence assignments."""
    payload = {"rhythm": [1.0, 0.0], "chroma": [1.0, 0.0], "notes": []}

    def low_alignment(_x, _y, *, kind, allow_identity):
        del allow_identity
        return {
            "score": 0.1,
            "parameter": 1 if kind == "transpose" else 0,
            "confidence": 1.0,
            "n": 4,
        }

    monkeypatch.setattr(state_model, "align_melodic_transform", low_alignment)
    monkeypatch.setattr(state_model, "_best_rotation", lambda _x, _y: (1, 0.8))
    monkeypatch.setattr(state_model, "_best_reflection", lambda _x, _y: (0, 0.8))
    chroma = state_model._continuation(payload, payload)

    assert chroma["source_transposition"] == "chroma"
    assert chroma["transposition_confidence"] == chroma["S_transposition"] == 0.8
    assert chroma["source_inversion"] == "chroma"
    assert chroma["inversion_confidence"] == chroma["S_inversion"] == 0.8

    def boundary_alignment(_x, _y, *, kind, allow_identity):
        del allow_identity
        return {
            "score": ACTIVE_MIN,
            "parameter": 2 if kind == "transpose" else 3,
            "confidence": CONFIDENCE_GATE,
            "n": 4,
        }

    monkeypatch.setattr(
        state_model, "align_melodic_transform", boundary_alignment
    )
    monkeypatch.setattr(state_model, "_best_rotation", lambda _x, _y: (1, 0.1))
    monkeypatch.setattr(state_model, "_best_reflection", lambda _x, _y: (0, 0.1))
    melodic = state_model._continuation(payload, payload)

    assert melodic["source_transposition"] == "melody"
    assert melodic["S_transposition"] == ACTIVE_MIN
    assert melodic["transposition_confidence"] == CONFIDENCE_GATE
    assert melodic["source_inversion"] == "melody"
    assert melodic["S_inversion"] == ACTIVE_MIN
    assert melodic["inversion_confidence"] == CONFIDENCE_GATE
