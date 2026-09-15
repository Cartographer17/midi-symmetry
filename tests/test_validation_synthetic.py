"""Ordering tests for the synthetic validity set.

These assert the correspondences that the *production metrics actually
measure*. Concept-mismatched pairs (sequential transposition vs PC
necklace) are recorded by the suite and discussed in VALIDATION_FINDINGS;
they are not forced here.
"""

from midi_symmetry.analyze import ALL_METRIC_KEYS
from midi_symmetry.rhythm import rhythm_score
from midi_symmetry.validation.scoring import in_unit_interval
from midi_symmetry.validation.synthetic import (
    build_case,
    ordering_checks,
    score_all_cases,
    score_case,
    case_by_name,
)


def test_all_fourteen_primary_cases_exist():
    rows = score_all_cases(include_extra=False)
    names = {r["name"] for r in rows}
    assert names == {
        "perfect_aaaa",
        "slight_aaaa",
        "strong_aaab",
        "perfect_rotation",
        "perfect_reflection",
        "broken_reflection",
        "exact_transposition",
        "altered_transposition",
        "exact_inversion",
        "broken_inversion",
        "exact_motif",
        "near_motif",
        "irregular",
        "regular_then_break",
    }
    for row in rows:
        for key in ALL_METRIC_KEYS:
            if key == "n_major_breaking_events":
                assert in_unit_interval(row[key], allow_count=True)
            elif key == "variance_breaking_strength":
                assert 0.0 <= float(row[key]) <= 0.25
            else:
                assert in_unit_interval(row[key]), (key, row[key], row["name"])


def test_rhythm_repetition_ordering():
    table = {r["name"]: r for r in score_all_cases()}
    assert table["perfect_aaaa"]["overall_rhythmic_symmetry"] > table["slight_aaaa"]["overall_rhythmic_symmetry"]
    assert table["slight_aaaa"]["overall_rhythmic_symmetry"] > table["strong_aaab"]["overall_rhythmic_symmetry"]
    assert table["perfect_aaaa"]["rhythmic_symmetry_breaking"] < table["slight_aaaa"]["rhythmic_symmetry_breaking"]
    assert table["slight_aaaa"]["rhythmic_symmetry_breaking"] < table["strong_aaab"]["rhythmic_symmetry_breaking"]


def test_rotation_and_reflection_examples_match_necklace_metrics():
    rot = rhythm_score(build_case("perfect_rotation"))
    ref = rhythm_score(build_case("perfect_reflection"))
    broken = rhythm_score(build_case("broken_reflection"))
    assert rot["rotational_symmetry"] == 1.0
    assert ref["reflection_symmetry"] == 1.0
    assert ref["reflection_symmetry"] > broken["reflection_symmetry"]


def test_motif_and_event_orderings():
    table = {r["name"]: r for r in score_all_cases()}
    assert table["exact_motif"]["repetition_self_similarity"] >= table["near_motif"]["repetition_self_similarity"]
    assert table["exact_motif"]["repetition_self_similarity"] > table["irregular"]["repetition_self_similarity"]
    assert table["regular_then_break"]["contextual_breaking_max"] > table["perfect_aaaa"]["contextual_breaking_max"]
    # Irregular-from-the-start can still post a high max B_t (chroma mush looks
    # "established"). That failure is recorded in ordering_checks, not forced.


def test_metric_aligned_pitch_necklace_controls():
    table = {r["name"]: r for r in score_all_cases()}
    assert table["whole_tone_necklace"]["pitch_transpositional_symmetry"] > table["single_pc"]["pitch_transpositional_symmetry"]
    assert table["whole_tone_necklace"]["pitch_transpositional_symmetry"] > 0.95
    assert table["single_pc"]["pitch_transpositional_symmetry"] < 0.05


def test_ordering_check_table_records_failures_instead_of_hiding_them():
    checks = ordering_checks()
    assert checks
    assert all("passed" in c and "delta" in c for c in checks)
    # Definitional subset must pass; the rest may fail and must stay visible.
    must = {
        "aaaa_rhythm_sym",
        "aaaa_vs_aaab_rhythm_sym",
        "aaaa_breaking",
        "aaab_breaking",
        "aaaa_repetition",
        "reflection_perfect_gt_broken",
        "whole_tone_gt_single_pc",
        "motif_repetition",
        "event_max_gt_perfect_ctx",
        "diatonic_gt_trichord_inv",
    }
    by_name = {c["check"]: c for c in checks}
    for name in must:
        assert by_name[name]["passed"], (name, by_name[name])


def test_score_case_includes_identity():
    row = score_case(case_by_name("perfect_aaaa"))
    assert row["case_id"] == 1
    assert row["family"] == "rhythm_repeat"
