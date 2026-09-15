"""Controlled synthetic MIDI examples with known expected structure.

The 14 cases in the adviser brief are musical *concepts*. Production
metrics sometimes measure a related but different object (e.g.
distributional pitch-class necklace vs sequential transposition).
Both the concept-aligned examples and a few metric-aligned controls
are scored so VALIDATION_FINDINGS can say which correspondence holds.
"""

from __future__ import annotations

import random
from dataclasses import dataclass
from typing import Callable

from midi_symmetry.notes import Note
from midi_symmetry.validation.constants import VALIDATION_SEED
from midi_symmetry.validation.notesutil import concat, grid, onsets_to_notes, repeat_phrase, shift
from midi_symmetry.validation.scoring import score_notes

BARS = 4.0


def _bar_onsets(pattern: list[float], n_bars: int, *, bar: float = BARS) -> list[float]:
    out: list[float] = []
    for i in range(n_bars):
        base = i * bar
        out.extend(base + p for p in pattern)
    return out


def _phrase_aaaa_rhythm() -> list[Note]:
    """One 4-bar phrase: onsets on beats 1 and 3 of every bar (half notes)."""
    return onsets_to_notes(_bar_onsets([0.0, 2.0], 4), pitch=60, duration=0.9)


def example_perfect_aaaa() -> list[Note]:
    """1. Perfect rhythmic repetition A A A A."""
    return repeat_phrase(_phrase_aaaa_rhythm(), 4)


def example_slight_aaaa() -> list[Note]:
    """2. Slightly altered A A A A' (last onset nudged by a sixteenth)."""
    a = _phrase_aaaa_rhythm()
    body = repeat_phrase(a, 3)
    tail = list(a)
    last = tail[-1]
    tail[-1] = Note(
        pitch=last.pitch,
        onset=last.onset + 0.25,
        duration=last.duration,
        velocity=last.velocity,
        channel=last.channel,
    )
    return concat(body, tail)


def example_strong_aaab() -> list[Note]:
    """3. Strongly broken A A A B (last phrase is irregular in time and pitch)."""
    a = _phrase_aaaa_rhythm()
    body = repeat_phrase(a, 3)
    # Completely different 4-bar rhythm *and* a different pitch set so form
    # windows can see B. Rhythm-only B (same C4) is invisible to chroma form.
    b_onsets = [0.1, 0.85, 1.4, 2.55, 3.1, 4.7, 5.05, 6.8, 7.3, 9.2, 10.15, 11.9, 13.4, 14.05, 15.7]
    b_pitches = [61, 70, 48, 79, 54, 82, 45, 88, 50, 75, 90, 40, 81, 43, 76]
    b = [
        Note(pitch=p, onset=t, duration=0.2, velocity=80)
        for t, p in zip(b_onsets, b_pitches)
    ]
    return concat(body, b)


def example_perfect_rotation() -> list[Note]:
    """4. Perfect rhythmic rotational structure (half-bar copy)."""
    # Onsets at 0, 0.25 and 2.0, 2.25 of every 4/4 bar: 180° rotation.
    pattern = [0.0, 0.25, 2.0, 2.25]
    return onsets_to_notes(_bar_onsets(pattern, 16), pitch=64, duration=0.2)


def example_perfect_reflection() -> list[Note]:
    """5. Rhythmic reflection symmetry (16-bin palindrome {0,3,8,13})."""
    # bins 0,3,8,13 → beats 0, 0.75, 2.0, 3.25
    pattern = [0.0, 0.75, 2.0, 3.25]
    return onsets_to_notes(_bar_onsets(pattern, 16), pitch=67, duration=0.2)


def example_broken_reflection() -> list[Note]:
    """6. Deliberately broken rhythmic reflection (extra off-axis hit)."""
    pattern = [0.0, 0.25, 0.75, 2.0, 3.25]  # extra bin 1
    return onsets_to_notes(_bar_onsets(pattern, 16), pitch=67, duration=0.2)


def example_exact_transposition() -> list[Note]:
    """7. Pitch sequence + exact transposition (musical sequence, not PC necklace)."""
    motif = [60, 62, 64, 67]
    phrases = []
    for k in range(4):
        phrases.append(grid([p + 2 * k for p in motif], step=0.5, duration=0.45))
    # Repeat the four-step sequence so form windows see AA structure.
    return concat(*(phrases * 2))


def example_altered_transposition() -> list[Note]:
    """8. Pitch + slightly altered transposition (last pitch of last phrase wrong)."""
    motif = [60, 62, 64, 67]
    phrases = []
    for k in range(4):
        pitches = [p + 2 * k for p in motif]
        if k == 3:
            pitches[-1] = pitches[-1] + 6
        phrases.append(grid(pitches, step=0.5, duration=0.45))
    return concat(*(phrases * 2))


def example_exact_inversion() -> list[Note]:
    """9. Exact pitch inversion (sequential inversion around the last pitch)."""
    prime = [60, 62, 64, 67, 65, 64, 62, 60]
    axis = prime[0]
    inv = [2 * axis - p for p in prime]
    # Prime then inversion, twice, so form also has return.
    return concat(grid(prime, step=0.5), grid(inv, step=0.5), grid(prime, step=0.5), grid(inv, step=0.5))


def example_broken_inversion() -> list[Note]:
    """10. Broken pitch inversion (same contour, two inversion tones displaced)."""
    prime = [60, 62, 64, 67, 65, 64, 62, 60]
    axis = prime[0]
    inv = [2 * axis - p for p in prime]
    inv[1] += 5
    inv[4] -= 4
    return concat(grid(prime, step=0.5), grid(inv, step=0.5), grid(prime, step=0.5), grid(inv, step=0.5))


def example_exact_motif() -> list[Note]:
    """11. Exact repeated melodic motif."""
    motif = [60, 62, 64, 67, 64, 62, 60, 62]
    return concat(*[grid(motif, step=0.5) for _ in range(8)])


def example_near_motif() -> list[Note]:
    """12. Near-repeat motif (one pitch changed on the last two statements)."""
    motif = [60, 62, 64, 67, 64, 62, 60, 62]
    near = [60, 62, 64, 72, 64, 62, 60, 62]
    phrases = [grid(motif, step=0.5) for _ in range(6)]
    phrases.extend([grid(near, step=0.5), grid(near, step=0.5)])
    return concat(*phrases)


def example_irregular(seed: int = VALIDATION_SEED) -> list[Note]:
    """13. Completely irregular / randomized pitches and IOIs."""
    rng = random.Random(seed)
    notes: list[Note] = []
    t = 0.0
    for _ in range(48):
        pitch = rng.randint(40, 90)
        ioi = rng.choice([0.11, 0.19, 0.31, 0.47, 0.73, 1.09, 1.61, 2.03])
        dur = max(0.05, ioi * rng.uniform(0.4, 0.95))
        vel = rng.randint(40, 110)
        notes.append(Note(pitch=pitch, onset=t, duration=dur, velocity=vel))
        t += ioi
    return notes


def example_regular_then_break() -> list[Note]:
    """14. Regular structure then one intentional breaking event."""
    motif = [60, 62, 64, 67, 64, 62, 60, 62]
    groove = concat(*[grid(motif, step=0.5) for _ in range(8)])
    # A long, pitch-distinct smash so the event is not a small chroma wobble.
    smash = [48, 80, 43, 91, 52, 86, 40, 95, 55, 77, 36, 99]
    smash_ioi = [0.17, 0.91, 0.29, 1.4, 0.22, 0.73, 1.1, 0.31, 0.55, 1.8, 0.19]
    tail: list[Note] = []
    t = 0.0
    for pitch, ioi in zip(smash, smash_ioi + [0.4]):
        tail.append(Note(pitch=pitch, onset=t, duration=max(0.08, ioi * 0.7), velocity=100))
        t += ioi
    return concat(groove, tail)


def example_whole_tone_necklace() -> list[Note]:
    """Metric-aligned control: duration-equal whole-tone collection (PC rotation)."""
    pitches = [60, 62, 64, 66, 68, 70] * 8
    return grid(pitches, step=0.5)


def example_diatonic_inversion_necklace() -> list[Note]:
    """Metric-aligned control: C major collection (PC inversion around D)."""
    pitches = [60, 62, 64, 65, 67, 69, 71] * 8
    return grid(pitches, step=0.5)


def example_single_pc() -> list[Note]:
    """Metric-aligned control: one pitch class (transposition should be ~0)."""
    return grid([60] * 48, step=0.5)


def example_asymmetric_trichord() -> list[Note]:
    """Metric-aligned control: {0,1,4} cluster (weak PC inversion)."""
    return grid([60, 61, 64] * 16, step=0.5)


def example_verse_chorus() -> list[Note]:
    """ABAB form used for boundary annotation (verse = A, chorus = B)."""
    verse = grid([60, 62, 64, 65, 64, 62, 60, 62], step=0.5)
    chorus = grid([67, 69, 71, 72, 71, 69, 67, 64], step=0.5)
    return concat(verse, verse, chorus, chorus, verse, verse, chorus, chorus)


def example_arch_form() -> list[Note]:
    """ABCBA arch for phrase-reflection / boundary checks."""
    a = grid([60, 62, 64, 65], step=0.5)
    b = grid([67, 69, 71, 69], step=0.5)
    c = grid([72, 74, 76, 74], step=0.5)
    return concat(a, b, c, b, a)


@dataclass(frozen=True)
class SyntheticCase:
    case_id: int
    name: str
    title: str
    builder: Callable[[], list[Note]]
    family: str
    expected: str
    extra: bool = False


CASES: tuple[SyntheticCase, ...] = (
    SyntheticCase(1, "perfect_aaaa", "Perfect rhythmic repetition A A A A", example_perfect_aaaa, "rhythm_repeat", "high rhythm symmetry / repetition; low breaking"),
    SyntheticCase(2, "slight_aaaa", "Slightly altered A A A A'", example_slight_aaaa, "rhythm_repeat", "slightly lower rhythm symmetry than #1"),
    SyntheticCase(3, "strong_aaab", "Strongly broken A A A B", example_strong_aaab, "rhythm_repeat", "lower rhythm symmetry / higher breaking than #2"),
    SyntheticCase(4, "perfect_rotation", "Perfect rhythmic rotational structure", example_perfect_rotation, "rhythm_rotation", "rhythmic_rotational_symmetry ≈ 1"),
    SyntheticCase(5, "perfect_reflection", "Rhythmic reflection symmetry", example_perfect_reflection, "rhythm_reflection", "rhythmic_reflection_symmetry ≈ 1"),
    SyntheticCase(6, "broken_reflection", "Deliberately broken rhythmic reflection", example_broken_reflection, "rhythm_reflection", "reflection < #5"),
    SyntheticCase(7, "exact_transposition", "Pitch sequence + exact transposition", example_exact_transposition, "pitch_transpose", "musical sequence; PC-necklace may not follow"),
    SyntheticCase(8, "altered_transposition", "Pitch + slightly altered transposition", example_altered_transposition, "pitch_transpose", "weaker sequential match than #7"),
    SyntheticCase(9, "exact_inversion", "Exact pitch inversion", example_exact_inversion, "pitch_invert", "sequential inversion; PC inversion may already be high"),
    SyntheticCase(10, "broken_inversion", "Broken pitch inversion", example_broken_inversion, "pitch_invert", "weaker sequential inversion than #9"),
    SyntheticCase(11, "exact_motif", "Exact repeated melodic motif", example_exact_motif, "motif", "high repetition_self_similarity"),
    SyntheticCase(12, "near_motif", "Near-repeat motif (one pitch changed)", example_near_motif, "motif", "repetition ≤ #11"),
    SyntheticCase(13, "irregular", "Completely irregular / randomized", example_irregular, "irregular", "low form/repetition; contextual B_t may stay small"),
    SyntheticCase(14, "regular_then_break", "Regular structure then one breaking event", example_regular_then_break, "event", "contextual breaking peaks in the tail"),
    SyntheticCase(101, "whole_tone_necklace", "Metric-aligned whole-tone PC necklace", example_whole_tone_necklace, "metric_control", "pitch_transpositional_symmetry ≈ 1", extra=True),
    SyntheticCase(102, "diatonic_inversion_necklace", "Metric-aligned C-major inversion necklace", example_diatonic_inversion_necklace, "metric_control", "pitch_inversion_symmetry high", extra=True),
    SyntheticCase(103, "single_pc", "Metric-aligned single pitch class", example_single_pc, "metric_control", "pitch_transpositional_symmetry ≈ 0", extra=True),
    SyntheticCase(106, "asymmetric_trichord", "Metric-aligned {0,1,4} trichord", example_asymmetric_trichord, "metric_control", "pitch_inversion_symmetry low", extra=True),
    SyntheticCase(104, "verse_chorus", "ABAB verse/chorus (boundary labels)", example_verse_chorus, "form", "section returns; boundaries at A↔B", extra=True),
    SyntheticCase(105, "arch_form", "ABCBA arch (boundary labels)", example_arch_form, "form", "high phrase reflection", extra=True),
)


def case_by_name(name: str) -> SyntheticCase:
    for case in CASES:
        if case.name == name:
            return case
    raise KeyError(name)


def build_case(name: str) -> list[Note]:
    return case_by_name(name).builder()


def score_case(case: SyntheticCase) -> dict:
    notes = case.builder()
    row = score_notes(notes)
    row.update(
        {
            "case_id": case.case_id,
            "name": case.name,
            "title": case.title,
            "family": case.family,
            "expected": case.expected,
            "extra": case.extra,
        }
    )
    return row


def score_all_cases(*, include_extra: bool = True) -> list[dict]:
    rows = []
    for case in CASES:
        if case.extra and not include_extra:
            continue
        rows.append(score_case(case))
    return rows


def _val(row: dict, key: str) -> float:
    value = row[key]
    return float(value)


def ordering_checks(rows: list[dict] | None = None) -> list[dict]:
    """Compare known pairs. A failed check is a validity finding, not a crash."""
    table = {row["name"]: row for row in (rows if rows is not None else score_all_cases())}

    def check(name: str, family: str, metric: str, left: str, op: str, right: str) -> dict:
        a = _val(table[left], metric)
        b = _val(table[right], metric)
        if op == ">":
            passed = a > b
        elif op == ">=":
            passed = a >= b
        elif op == "<":
            passed = a < b
        elif op == "<=":
            passed = a <= b
        else:
            raise ValueError(op)
        return {
            "check": name,
            "family": family,
            "metric": metric,
            "left": left,
            "op": op,
            "right": right,
            "left_value": a,
            "right_value": b,
            "delta": a - b,
            "passed": passed,
        }

    checks = [
        check("aaaa_rhythm_sym", "rhythm_repeat", "overall_rhythmic_symmetry", "perfect_aaaa", ">", "slight_aaaa"),
        check("aaaa_vs_aaab_rhythm_sym", "rhythm_repeat", "overall_rhythmic_symmetry", "slight_aaaa", ">", "strong_aaab"),
        check("aaaa_breaking", "rhythm_repeat", "rhythmic_symmetry_breaking", "perfect_aaaa", "<", "slight_aaaa"),
        check("aaab_breaking", "rhythm_repeat", "rhythmic_symmetry_breaking", "slight_aaaa", "<", "strong_aaab"),
        check("aaaa_repetition", "rhythm_repeat", "repetition_self_similarity", "perfect_aaaa", ">", "strong_aaab"),
        check("rotation_near_one", "rhythm_rotation", "rhythmic_rotational_symmetry", "perfect_rotation", ">=", "broken_reflection"),
        check("reflection_perfect_gt_broken", "rhythm_reflection", "rhythmic_reflection_symmetry", "perfect_reflection", ">", "broken_reflection"),
        check("transpose_pc_exact_gt_altered", "pitch_transpose", "pitch_transpositional_symmetry", "exact_transposition", ">=", "altered_transposition"),
        check("invert_pc_exact_gt_broken", "pitch_invert", "pitch_inversion_symmetry", "exact_inversion", ">=", "broken_inversion"),
        check("invert_seq_exact_gt_broken", "pitch_invert", "sequential_contour_symmetry", "exact_inversion", ">", "broken_inversion"),
        check("motif_repetition", "motif", "repetition_self_similarity", "exact_motif", ">=", "near_motif"),
        check("motif_phrase_reflection", "motif", "temporal_phrase_reflection_symmetry", "exact_motif", ">=", "near_motif"),
        check("irregular_vs_exact_motif_rep", "irregular", "repetition_self_similarity", "exact_motif", ">", "irregular"),
        check("irregular_vs_aaaa_rhythm", "irregular", "overall_rhythmic_symmetry", "perfect_aaaa", ">", "irregular"),
        check("whole_tone_gt_single_pc", "metric_control", "pitch_transpositional_symmetry", "whole_tone_necklace", ">", "single_pc"),
        check("diatonic_gt_trichord_inv", "metric_control", "pitch_inversion_symmetry", "diatonic_inversion_necklace", ">", "asymmetric_trichord"),
        check("event_max_gt_perfect_ctx", "event", "contextual_breaking_max", "regular_then_break", ">", "perfect_aaaa"),
        check("event_max_gt_irregular_ctx", "event", "contextual_breaking_max", "regular_then_break", ">", "irregular"),
    ]
    return checks
