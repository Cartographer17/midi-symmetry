from midi_symmetry.form import form_score
from midi_symmetry.notes import Note


def _phrase(pitches: list[int], start: float, duration: float = 1.0) -> list[Note]:
    return [
        Note(pitch=p, onset=start + i * duration, duration=duration)
        for i, p in enumerate(pitches)
    ]


def test_repeated_phrase_has_low_form_break():
    a = [60, 64, 67, 64]
    notes = _phrase(a, 0.0) + _phrase(a, 4.0) + _phrase(a, 8.0) + _phrase(a, 12.0)
    score = form_score(notes, beats_per_bar=4.0)
    assert score["repetition_similarity"] > 0.95
    assert score["score"] < 0.1


def test_arch_form_has_high_palindrome_similarity():
    a = [60, 62, 64, 65]
    b = [67, 69, 71, 72]
    notes = _phrase(a, 0.0) + _phrase(b, 4.0) + _phrase(a, 8.0)
    # pad to a clearer ABA by repeating the arch
    notes += _phrase(a, 12.0) + _phrase(b, 16.0) + _phrase(a, 20.0)
    score = form_score(notes, beats_per_bar=4.0)
    assert score["palindrome_similarity"] > 0.8 or score["ternary_similarity"] > 0.8
    assert score["score"] < 0.25


def test_through_composed_has_higher_form_break_than_repetition():
    first = [60, 62, 64, 65, 67, 69, 71, 72]
    second = [41, 43, 80, 82, 45, 88, 38, 90]
    repeated = _phrase(first, 0.0) + _phrase(first, 8.0)
    through = _phrase(first, 0.0) + _phrase(second, 8.0)
    assert form_score(through)["score"] > form_score(repeated)["score"]
