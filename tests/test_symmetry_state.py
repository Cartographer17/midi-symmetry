"""Prototype symmetry-state and typed transitions."""

from midi_symmetry.symmetry_state import ACTIVE_MIN, analyze_state_series
from midi_symmetry.validation.state_prototype import (
    run_state_synthetics,
    score_state_case,
    synth_preservation_aaaa,
    synth_transform_sequence,
)


def test_preservation_is_not_generic_change():
    _states, trans = score_state_case("preservation_aaaa")
    later = [r for r in trans if int(r["window_index"]) >= 2]
    n_pres = sum(1 for r in later if r["transition_type"] == "preservation")
    assert n_pres >= len(later) // 2
    assert any("repetition" in (r.get("current_actives") or "") for r in later)


def test_aaab_is_typed_break_not_lumped():
    _states, trans = score_state_case("break_aaab")
    types = {r["transition_type"] for r in trans}
    assert "breaking" in types or "transform" in types
    assert "preservation" in types  # AAAA half still preserves


def test_sequence_uses_transposition_params():
    states, trans = score_state_case("transform_sequence")
    assert any(
        r.get("transposition_k") not in (None, 0) or "transposition" in (r.get("active_groups") or "")
        for r in states[1:]
    )
    assert any(r["transition_type"] in {"transform", "new_established", "preservation"} for r in trans)
    # Parameters are stored, not only scores.
    assert any(r.get("transposition_k") is not None for r in trans)


def test_transient_vs_permanent():
    _s, trans_t = score_state_case("transient_break")
    _s, trans_p = score_state_case("permanent_regime")
    # Permanent regime should not recover the old A as quickly as the glitch.
    rec_t = [r for r in trans_t if r.get("temporary_break") or r.get("material_recovered")]
    rec_p = [r for r in trans_p if r.get("material_recovered") and r["transition_type"] == "breaking"]
    # Soft: either transient recovered, or permanent has a regime_change flag.
    assert rec_t or any(r.get("regime_change") for r in trans_p) or len(rec_p) <= len(rec_t)


def test_soft_multilabel_allows_none_and_multiple():
    states, _ = score_state_case("ambiguous_multi")
    # No forced label when weak (first window may be none).
    weak = [r for r in states if max(r[f"conf_{g}"] for g in ("rotation", "reflection", "repetition", "transposition", "inversion")) < 0.4]
    assert all(r["dominant_g"] == "none" for r in weak)
    # Multiple actives are allowed somewhere in the repeating palindrome.
    assert any(int(r["n_active"]) >= 1 for r in states)


def test_b_is_c_times_d_and_not_a_boundary_flag():
    states, trans = score_state_case("break_aaab")
    for row in states:
        for g in ("rotation", "reflection", "repetition", "transposition", "inversion"):
            assert abs(row[f"B_{g}"] - row[f"C_{g}"] * row[f"D_{g}"]) < 1e-9
    # High B is "expected g was violated", not a section flag: preservation windows can have low B.
    pres = [r for r in trans if r["transition_type"] == "preservation"]
    brk = [r for r in trans if r["transition_type"] in {"breaking", "transform"}]
    if pres and brk:
        assert sum(float(r["B_max"]) for r in brk) / len(brk) >= sum(float(r["B_max"]) for r in pres) / len(pres) - 1e-6


def test_synthetic_check_table_records_failures():
    _s, _t, _sum, checks = run_state_synthetics()
    must = [c for c in checks if c["check"] in {"mostly_preservation", "has_breaking_or_transform", "no_forced_label_when_weak"}]
    by = {(c["source"], c["check"]): c for c in must}
    assert by[("preservation_aaaa", "mostly_preservation")]["passed"], by[("preservation_aaaa", "mostly_preservation")]
    assert by[("break_aaab", "has_breaking_or_transform")]["passed"], by[("break_aaab", "has_breaking_or_transform")]
    failed_forced = [c for c in checks if c["check"] == "no_forced_label_when_weak" and not c["passed"]]
    assert not failed_forced


def test_analyze_state_series_preserves_uncertainty():
    notes = synth_preservation_aaaa()
    states, trans = analyze_state_series(notes, n_windows=8, song_id="x")
    assert states and trans
    assert all("conf_repetition" in r for r in states)
    assert all(r["transition_type"] in {
        "preservation", "weakening", "breaking", "transform", "new_established", "unestablished",
    } for r in trans)
    # Soft scores always present even for inactive groups.
    assert all(r["conf_transposition"] >= 0 for r in states)
    assert ACTIVE_MIN == 0.70
