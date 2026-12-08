"""Controlled progressive perturbations of a MIDI note list.

Levels are fractions of events touched (0, 0.05, 0.10, 0.20, 0.40).
The suite records whether each metric moves monotonically; it does
not force that behavior.
"""

from __future__ import annotations

import random
from typing import Callable

from midi_symmetry.notes import Note
from midi_symmetry.validation.constants import PERTURBATION_LEVELS, VALIDATION_SEED
from midi_symmetry.validation.notesutil import clone
from midi_symmetry.validation.scoring import score_notes
from midi_symmetry.validation.synthetic import (
    example_exact_inversion,
    example_exact_motif,
    example_exact_transposition,
    example_perfect_aaaa,
    example_perfect_reflection,
    example_perfect_rotation,
)


def _pick_indices(n: int, level: float, rng: random.Random) -> list[int]:
    k = int(round(n * level))
    if k <= 0:
        return []
    k = min(k, n)
    return rng.sample(range(n), k)


def move_onsets(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    """Shift selected onsets by ±1/16 or ±1/8 beat."""
    out = list(notes)
    for i in _pick_indices(len(out), level, rng):
        delta = rng.choice([-0.25, -0.125, 0.125, 0.25])
        out[i] = clone(out[i], onset=max(0.0, out[i].onset + delta))
    return sorted(out, key=lambda n: (n.onset, n.pitch))


def delete_notes(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    drop = set(_pick_indices(len(notes), level, rng))
    kept = [n for i, n in enumerate(notes) if i not in drop]
    return kept if kept else list(notes[:1])


def add_notes(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    if not notes:
        return notes
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    k = max(0, int(round(len(notes) * level)))
    extra = []
    for _ in range(k):
        extra.append(
            Note(
                pitch=rng.randint(48, 84),
                onset=rng.uniform(start, end),
                duration=rng.choice([0.15, 0.25, 0.5]),
                velocity=80,
            )
        )
    return sorted(notes + extra, key=lambda n: (n.onset, n.pitch))


def change_pitches(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    out = list(notes)
    for i in _pick_indices(len(out), level, rng):
        if out[i].is_drum:
            continue
        out[i] = clone(out[i], pitch=out[i].pitch + rng.choice([-7, -5, -2, 1, 3, 6, 8]))
    return out


def transpose_or_replace_phrase(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    """Transpose a trailing fraction of the piece, or replace it with noise."""
    if not notes:
        return notes
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    cut = end - (end - start) * level
    out = []
    for note in notes:
        if note.onset >= cut and level > 0:
            if rng.random() < 0.5:
                out.append(clone(note, pitch=note.pitch + rng.choice([2, 5, 7, -3])))
            else:
                out.append(
                    clone(
                        note,
                        pitch=rng.randint(48, 84),
                        onset=note.onset + rng.uniform(-0.1, 0.1),
                        duration=max(0.05, note.duration * rng.uniform(0.4, 1.3)),
                    )
                )
        else:
            out.append(note)
    return out


def alter_durations(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    out = list(notes)
    for i in _pick_indices(len(out), level, rng):
        factor = rng.choice([0.4, 0.6, 1.5, 2.0])
        out[i] = clone(out[i], duration=max(0.05, out[i].duration * factor))
    return out


def break_reflection_or_rotation(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    """Nudge a fraction of onsets off the beat-class necklace."""
    out = list(notes)
    for i in _pick_indices(len(out), level, rng):
        out[i] = clone(out[i], onset=out[i].onset + rng.choice([0.0625, 0.1875, 0.3125]))
    return out


def alter_one_repetition(notes: list[Note], level: float, rng: random.Random) -> list[Note]:
    """Change notes in the last quarter (one 'repetition') with intensity ``level``."""
    if not notes:
        return notes
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    cut = start + 0.75 * (end - start)
    tail = [n for n in notes if n.onset >= cut]
    head = [n for n in notes if n.onset < cut]
    return head + change_pitches(move_onsets(tail, min(1.0, level * 2.0), rng), min(1.0, level * 2.0), rng)


PERTURBERS: dict[str, Callable[[list[Note], float, random.Random], list[Note]]] = {
    "move_onset": move_onsets,
    "delete_note": delete_notes,
    "add_note": add_notes,
    "change_pitch": change_pitches,
    "replace_phrase": transpose_or_replace_phrase,
    "alter_duration": alter_durations,
    "break_necklace": break_reflection_or_rotation,
    "alter_repetition": alter_one_repetition,
}

SOURCES: dict[str, Callable[[], list[Note]]] = {
    "perfect_aaaa": example_perfect_aaaa,
    "perfect_rotation": example_perfect_rotation,
    "perfect_reflection": example_perfect_reflection,
    "exact_transposition": example_exact_transposition,
    "exact_inversion": example_exact_inversion,
    "exact_motif": example_exact_motif,
}


TRACKED = (
    "overall_rhythmic_symmetry",
    "overall_pitch_symmetry",
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "pitch_transpositional_symmetry",
    "pitch_inversion_symmetry",
    "repetition_self_similarity",
    "temporal_phrase_reflection_symmetry",
    "rhythmic_symmetry_breaking",
    "pitch_symmetry_breaking",
    "combined_rhythm_pitch_breaking",
    "average_breaking_strength",
    "contextual_breaking_mean",
    "contextual_breaking_max",
)


def run_perturbations(
    *,
    seed: int = VALIDATION_SEED,
    levels: tuple[float, ...] = PERTURBATION_LEVELS,
) -> tuple[list[dict], list[dict]]:
    """Return (raw rows, monotonicity summary)."""
    rng = random.Random(seed)
    rows: list[dict] = []
    for source_name, builder in SOURCES.items():
        base = builder()
        for kind, fn in PERTURBERS.items():
            previous: dict[str, float] = {}
            for level in levels:
                notes = fn(list(base), level, rng) if level > 0 else list(base)
                scored = score_notes(notes)
                row = {
                    "source": source_name,
                    "perturbation": kind,
                    "level": level,
                    "n_notes": len(notes),
                    "seed": seed,
                }
                for key in TRACKED:
                    row[key] = scored.get(key)
                rows.append(row)
                previous = {k: float(scored[k]) for k in TRACKED if scored.get(k) is not None}

    summary = summarize_monotonicity(rows)
    return rows, summary


def summarize_monotonicity(rows: list[dict]) -> list[dict]:
    """For each source×perturbation×metric, check generally monotonic trend.

    Symmetry metrics are expected to *fall* as level rises; breaking
    metrics are expected to *rise*. Failures are reported, not corrected.
    """
    symmetry = {
        "overall_rhythmic_symmetry",
        "overall_pitch_symmetry",
        "rhythmic_rotational_symmetry",
        "rhythmic_reflection_symmetry",
        "pitch_transpositional_symmetry",
        "pitch_inversion_symmetry",
        "repetition_self_similarity",
        "temporal_phrase_reflection_symmetry",
    }
    breaking = {
        "rhythmic_symmetry_breaking",
        "pitch_symmetry_breaking",
        "combined_rhythm_pitch_breaking",
        "average_breaking_strength",
        "contextual_breaking_mean",
        "contextual_breaking_max",
    }
    groups: dict[tuple[str, str], list[dict]] = {}
    for row in rows:
        groups.setdefault((row["source"], row["perturbation"]), []).append(row)

    out: list[dict] = []
    for (source, pert), items in sorted(groups.items()):
        items = sorted(items, key=lambda r: r["level"])
        levels = [r["level"] for r in items]
        for metric in TRACKED:
            values = [float(r[metric]) for r in items if r.get(metric) is not None]
            if len(values) < 3:
                continue
            deltas = [values[i + 1] - values[i] for i in range(len(values) - 1)]
            if metric in symmetry:
                expected = "nonincreasing"
                violations = sum(1 for d in deltas if d > 1e-9)
                mono = all(d <= 1e-9 for d in deltas)
            else:
                expected = "nondecreasing"
                violations = sum(1 for d in deltas if d < -1e-9)
                mono = all(d >= -1e-9 for d in deltas)
            # Spearman-like trend vs level (sign of sum of ranks).
            trend = values[-1] - values[0]
            out.append(
                {
                    "source": source,
                    "perturbation": pert,
                    "metric": metric,
                    "family": "symmetry" if metric in symmetry else "breaking",
                    "expected_trend": expected,
                    "levels": ",".join(str(x) for x in levels),
                    "values": ",".join(f"{v:.6f}" for v in values),
                    "start": values[0],
                    "end": values[-1],
                    "net_change": trend,
                    "n_violations": violations,
                    "monotonic": mono,
                    "behaved": mono or (metric in symmetry and trend < 0) or (metric in breaking and trend > 0),
                    "misbehaved": (metric in symmetry and trend > 0.02) or (metric in breaking and trend < -0.02),
                }
            )
    return out
