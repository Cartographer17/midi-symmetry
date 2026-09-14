from midi_symmetry.notes import Note
from midi_symmetry.rhythm import ioi_palindrome_break, rhythm_score


def _from_onsets(onsets: list[float], duration: float = 0.25) -> list[Note]:
    return [Note(pitch=60, onset=t, duration=duration) for t in onsets]


def test_even_grid_has_zero_ioi_palindrome_break():
    notes = _from_onsets([0.0, 1.0, 2.0, 3.0, 4.0])
    assert ioi_palindrome_break(notes) == 0.0


def test_palindromic_iois_score_zero():
    # IOIs: 1, 2, 3, 2, 1
    notes = _from_onsets([0.0, 1.0, 3.0, 6.0, 8.0, 9.0])
    assert ioi_palindrome_break(notes) == 0.0


def test_accelerating_iois_break_palindrome():
    notes = _from_onsets([0.0, 1.0, 2.0, 3.5, 6.0, 10.0])
    assert ioi_palindrome_break(notes) > 0.2


def test_even_quarters_have_low_rhythm_score():
    notes = [Note(pitch=60, onset=float(i), duration=1.0) for i in range(16)]
    score = rhythm_score(notes, beats_per_bar=4.0)
    assert score["score"] < 0.15
    assert score["ioi_palindrome"] == 0.0
    assert score["rotational_symmetry"] == 1.0
    assert score["reflection_symmetry"] == 1.0


def test_half_bar_repeat_is_rotational_not_just_a_grid():
    # Onsets at 0, 0.25 and 2.0, 2.25 of every 4/4 bar: 180° rotation, bins 0,1,8,9.
    notes = []
    for bar in range(4):
        start = 4.0 * bar
        notes.extend(
            [
                Note(pitch=60, onset=start + 0.0, duration=0.2),
                Note(pitch=60, onset=start + 0.25, duration=0.2),
                Note(pitch=60, onset=start + 2.0, duration=0.2),
                Note(pitch=60, onset=start + 2.25, duration=0.2),
            ]
        )
    score = rhythm_score(notes, beats_per_bar=4.0)
    assert score["rotational_symmetry"] == 1.0
    assert score["beat_class_rotation"] == 0.0


def test_asymmetric_beat_class_beats_grid():
    grid = [Note(pitch=60, onset=float(i), duration=0.5) for i in range(16)]
    # {0, 1, 4} in 16-bin bar space, analogous to the {0,1,4} pitch-class trichord.
    swung = []
    for bar in range(8):
        start = 4.0 * bar
        swung.extend(
            [
                Note(pitch=60, onset=start + 0.0, duration=0.2),
                Note(pitch=60, onset=start + 0.25, duration=0.2),
                Note(pitch=60, onset=start + 1.0, duration=0.2),
            ]
        )
    assert rhythm_score(swung)["beat_class_reflection"] > rhythm_score(grid)["beat_class_reflection"]
    assert rhythm_score(swung)["beat_class_reflection"] > 0.2
