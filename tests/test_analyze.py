from pathlib import Path

from midi_symmetry.analyze import analyze_midi, analyze_notes
from midi_symmetry.fixtures import asymmetric_notes, symmetric_notes, write_midi
from midi_symmetry.notes import parse_midi


def test_symmetric_fixture_scores_lower_than_asymmetric():
    sym = analyze_notes(symmetric_notes())
    asym = analyze_notes(asymmetric_notes())
    assert sym.pitch < asym.pitch
    assert sym.rhythm < asym.rhythm
    assert sym.form < asym.form
    assert sym.pitch < 0.25
    assert sym.rhythm < 0.25
    assert sym.form < 0.25
    assert asym.pitch > 0.25
    assert asym.rhythm > 0.25
    assert asym.form > 0.35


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
    assert abs(from_file.pitch - from_notes.pitch) < 0.05
    assert abs(from_file.rhythm - from_notes.rhythm) < 0.05
    assert abs(from_file.form - from_notes.form) < 0.05
