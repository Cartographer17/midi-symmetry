from midi_symmetry.notes import Note
from midi_symmetry.pitch import pitch_score, retrograde_break, retrograde_inversion_break


def _notes(pitches: list[int], duration: float = 1.0) -> list[Note]:
    return [
        Note(pitch=p, onset=float(i) * duration, duration=duration)
        for i, p in enumerate(pitches)
    ]


def test_palindrome_melody_has_zero_retrograde_break():
    assert retrograde_break([60, 64, 67, 64, 60]) == 0.0


def test_ri_palindrome_has_zero_ri_break():
    # p[i] + p[n-1-i] is constant (ascending sequence / inversion palindrome).
    assert retrograde_inversion_break([60, 62, 64, 66, 68]) == 0.0
    assert retrograde_inversion_break([60, 67, 64, 61, 68]) == 0.0


def test_rising_line_breaks_retrograde_more_than_palindrome():
    rising = retrograde_break([60, 62, 64, 65, 67, 69, 71])
    palindrome = retrograde_break([60, 62, 64, 65, 64, 62, 60])
    assert rising > palindrome
    assert rising > 0.3


def test_diatonic_collection_has_low_pc_break():
    pitches = [60, 62, 64, 65, 67, 69, 71]
    score = pitch_score(_notes(pitches))
    assert score["pitch_class_inversion"] == 0.0


def test_lopsided_cluster_has_higher_pc_break_than_diatonic():
    cluster = pitch_score(_notes([60, 61, 64]))  # {0,1,4}
    diatonic = pitch_score(_notes([60, 62, 64, 65, 67, 69, 71]))
    assert cluster["pitch_class_inversion"] > diatonic["pitch_class_inversion"]


def test_empty_and_drum_notes_score_zero_breaking():
    assert pitch_score([])["score"] == 0.0
    assert pitch_score([])["overall_symmetry"] == 1.0
    drums = [Note(pitch=36, onset=0.0, duration=1.0, channel=9)]
    assert pitch_score(drums)["score"] == 0.0
    assert pitch_score(drums)["overall_breaking"] == 0.0


def test_single_pitch_is_inversion_not_transposition_symmetric():
    score = pitch_score(_notes([60, 60, 60, 60]))
    assert score["inversion_symmetry"] == 1.0
    assert score["transpositional_symmetry"] == 0.0


def test_whole_tone_is_transposition_symmetric():
    score = pitch_score(_notes([60, 62, 64, 66, 68, 70]))
    assert score["transpositional_break"] == 0.0
    assert score["transpositional_symmetry"] == 1.0
