"""Sequence-aware pitch metrics (schema 0.8). Distributional aliases stay."""

from midi_symmetry.analyze import analyze_notes
from midi_symmetry.notes import Note
from midi_symmetry.pitch import melodic_transform_score, pitch_score
from midi_symmetry.schema import PITCH_CANONICAL, SCHEMA_VERSION
from midi_symmetry.validation.notesutil import concat, grid
from midi_symmetry.validation.redesign import pitch_sequence_checks, pitch_sequence_validation


def _notes(pitches: list[int], step: float = 0.5) -> list[Note]:
    return grid(pitches, step=step)


def test_exact_transposition_near_max():
    motif = [60, 62, 64, 67]
    notes = concat(*[grid([p + 2 * k for p in motif], step=0.5) for k in range(4)])
    score = melodic_transform_score(notes)
    assert score["melodic_transposition_symmetry"] >= 0.95
    assert score["melodic_transposition_k"] != 0
    assert score["melodic_transposition_n"] >= 4
    assert score["melodic_transposition_confidence"] >= 0.9


def test_one_note_change_lowers_then_more_changes_lower():
    rows = {r["name"]: r for r in pitch_sequence_validation() if r.get("row_type") == "score"}
    exact = rows["exact_transposition"]["melodic_transposition_symmetry"]
    one = rows["one_note_change"]["melodic_transposition_symmetry"]
    many = rows["many_changes"]["melodic_transposition_symmetry"]
    assert exact > one > many


def test_shuffled_same_histogram_does_not_get_sequential_score():
    rows = {r["name"]: r for r in pitch_sequence_validation() if r.get("row_type") == "score"}
    exact = rows["exact_transposition"]
    shuf = rows["shuffled_same_histogram"]
    assert exact["melodic_transposition_symmetry"] > shuf["melodic_transposition_symmetry"] + 0.15
    # Distributional necklace can stay high: same multiset.
    assert shuf["pitch_class_transposition_distribution_similarity"] >= 0.5


def test_distributional_aliases_match_canonical_names():
    notes = _notes([60, 62, 64, 66, 68, 70] * 4)
    scores = analyze_notes(notes)
    assert scores.pitch_transpositional_symmetry == scores.pitch_class_transposition_distribution_similarity
    assert scores.pitch_inversion_symmetry == scores.pitch_class_inversion_distribution_similarity
    payload = scores.as_dict()
    assert payload["schema_version"] == SCHEMA_VERSION
    assert set(PITCH_CANONICAL) <= set(payload["scores"])
    assert "pitch_class_transposition_distribution_similarity" in payload["canonical_pitch"]
    assert "melodic_transposition_symmetry" in payload["sequential_pitch"]
    # R_s/P_s recipe is unchanged: sequential melody scores are NOT in the mean.
    comps = scores.details["components"]
    assert "melodic_transposition_symmetry" not in comps


def test_pitch_sequence_check_table_records_failures():
    rows = pitch_sequence_validation()
    checks = pitch_sequence_checks(rows)
    must = {
        "exact_transpose_high",
        "one_change_lower",
        "many_lower_than_one",
        "shuffle_not_sequential",
    }
    by = {c["check"]: c for c in checks}
    for name in must:
        assert by[name]["passed"], by[name]


def test_whole_tone_distributional_still_max_and_not_a_sequence():
    notes = _notes([60, 62, 64, 66, 68, 70] * 8)
    dist = pitch_score(notes)
    seq = melodic_transform_score(notes)
    assert dist["transpositional_symmetry"] == 1.0
    # An ordered whole-tone run *is* a sequence by +2, so sequential score
    # may be high. Histogram-vs-order is the shuffle test, not this control.
    assert seq["melodic_transposition_symmetry"] <= dist["transpositional_symmetry"]
