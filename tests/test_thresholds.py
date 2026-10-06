"""Numerical equality locks for named classifier and legacy-label cuts."""

from midi_symmetry import symmetry_state
from midi_symmetry import thresholds


def test_state_threshold_values_are_unchanged():
    assert thresholds.ACTIVE_MIN == 0.70
    assert thresholds.WEAK_DROP == 0.12
    assert thresholds.BROKEN_MAX == 0.45
    assert thresholds.AMBIGUITY_GAP == 0.10
    assert thresholds.RECOVERY_HORIZON == 2
    assert thresholds.PERSISTENCE_MIN == 3
    assert thresholds.CONFIDENCE_GATE == 0.50
    assert thresholds.AMBIGUITY_FLOOR == 0.65


def test_legacy_label_cuts_are_unchanged():
    assert thresholds.LABEL_NEW_CONFIDENCE_MIN == 0.05
    assert thresholds.LABEL_LOW_MAX == 0.25
    assert thresholds.LABEL_PRESERVED_DEVIATION_MAX == 0.20
    assert thresholds.LABEL_OTHER_CONFIDENCE_MIN == 0.40
    assert thresholds.LABEL_BROKEN_DEVIATION_MIN == 0.45
    assert thresholds.LABEL_ESTABLISHED_CONFIDENCE_MIN == 0.55


def test_symmetry_state_reexports_existing_threshold_names():
    assert symmetry_state.ACTIVE_MIN is thresholds.ACTIVE_MIN
    assert symmetry_state.WEAK_DROP is thresholds.WEAK_DROP
    assert symmetry_state.BROKEN_MAX is thresholds.BROKEN_MAX
    assert symmetry_state.AMBIGUITY_GAP is thresholds.AMBIGUITY_GAP
    assert symmetry_state.RECOVERY_HORIZON is thresholds.RECOVERY_HORIZON
    assert symmetry_state.PERSISTENCE_MIN is thresholds.PERSISTENCE_MIN
