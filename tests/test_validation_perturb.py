import random

from midi_symmetry.validation.constants import PERTURBATION_LEVELS, VALIDATION_SEED
from midi_symmetry.validation.perturb import PERTURBERS, run_perturbations
from midi_symmetry.validation.synthetic import example_perfect_aaaa


def test_zero_perturbation_preserves_note_count():
    notes = example_perfect_aaaa()
    rng = random.Random(VALIDATION_SEED)
    for name, fn in PERTURBERS.items():
        out = fn(list(notes), 0.0, rng)
        if name != "add_note":
            assert len(out) == len(notes), name
        else:
            assert len(out) == len(notes)


def test_nonzero_perturbation_changes_something():
    notes = example_perfect_aaaa()
    rng = random.Random(VALIDATION_SEED)
    moved = PERTURBERS["move_onset"](list(notes), 0.4, rng)
    assert any(a.onset != b.onset for a, b in zip(notes, moved)) or len(moved) != len(notes)
    deleted = PERTURBERS["delete_note"](list(notes), 0.4, rng)
    assert len(deleted) < len(notes)


def test_perturbation_levels_are_the_documented_set():
    assert PERTURBATION_LEVELS == (0.0, 0.05, 0.10, 0.20, 0.40)


def test_monotonicity_table_flags_misbehavior_instead_of_forcing_it():
    rows, summary = run_perturbations(seed=VALIDATION_SEED)
    assert rows
    assert {r["level"] for r in rows} == set(PERTURBATION_LEVELS)
    assert summary
    assert all("misbehaved" in s and "monotonic" in s for s in summary)
    # At least the 0% row should exist for each source × kind.
    zeros = [r for r in rows if r["level"] == 0.0]
    assert zeros
