from pathlib import Path

from midi_symmetry.analyze import ALL_METRIC_KEYS, SYMMETRY_METRICS, analyze_midi, analyze_notes
from midi_symmetry.fixtures import asymmetric_notes, symmetric_notes, write_midi
from midi_symmetry.notes import parse_midi

SYMMETRY_KEYS = [key for key, _ in SYMMETRY_METRICS]


def test_all_fifteen_metrics_are_present():
    scores = analyze_notes(symmetric_notes())
    values = scores.metric_values()
    assert tuple(values) == ALL_METRIC_KEYS
    assert len(ALL_METRIC_KEYS) == 15
    payload = scores.as_dict()
    assert set(payload["scores"]) == set(ALL_METRIC_KEYS)
    assert set(payload["symmetry"]) == set(SYMMETRY_KEYS)
    assert payload["schema_version"] == "0.8.0"


def test_symmetric_fixture_is_more_symmetric_on_core_axes():
    sym = analyze_notes(symmetric_notes())
    asym = analyze_notes(asymmetric_notes())

    for key in (
        "rhythmic_rotational_symmetry",
        "rhythmic_reflection_symmetry",
        "pitch_inversion_symmetry",
        "temporal_phrase_reflection_symmetry",
        "repetition_self_similarity",
        "overall_rhythmic_symmetry",
        "overall_pitch_symmetry",
    ):
        assert getattr(sym, key) > getattr(asym, key), key

    for key in (
        "rhythmic_symmetry_breaking",
        "pitch_symmetry_breaking",
        "combined_rhythm_pitch_breaking",
        "average_breaking_strength",
        "maximum_breaking_strength",
    ):
        assert getattr(sym, key) < getattr(asym, key), key

    assert sym.n_major_breaking_events <= asym.n_major_breaking_events
    assert sym.overall_rhythmic_symmetry > 0.8
    assert asym.combined_rhythm_pitch_breaking > 0.25


def test_deprecated_aliases_match_breaking_scores():
    scores = analyze_notes(asymmetric_notes())
    assert scores.pitch == scores.pitch_symmetry_breaking
    assert scores.rhythm == scores.rhythmic_symmetry_breaking
    assert scores.form == 1.0 - max(
        scores.temporal_phrase_reflection_symmetry,
        scores.repetition_self_similarity,
    )


def test_roundtrip_midi_parse_preserves_pitches_and_counts(tmp_path: Path):
    notes = symmetric_notes()
    path = write_midi(tmp_path / "roundtrip.mid", notes)
    parsed = parse_midi(path)
    assert len(parsed.notes) == len(notes)
    assert [n.pitch for n in parsed.notes] == [n.pitch for n in notes]
    assert parsed.beats_per_bar == 4.0


def test_analyze_midi_matches_analyze_notes(tmp_path: Path):
    path = write_midi(tmp_path / "sym.mid", symmetric_notes())
    from_file = analyze_midi(path)
    from_notes = analyze_notes(symmetric_notes())
    for key in ALL_METRIC_KEYS:
        left = getattr(from_file, key)
        right = getattr(from_notes, key)
        if key == "n_major_breaking_events":
            assert left == right
        else:
            assert abs(float(left) - float(right)) < 0.05, key
