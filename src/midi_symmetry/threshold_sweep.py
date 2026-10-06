"""Standalone sensitivity sweep for the ten symmetry-state synthetics.

This module does not change classifier defaults or validation findings.
``AMBIGUITY_FLOOR`` remains the classifier rule ``ACTIVE_MIN - 0.05`` for each
grid point. Run explicitly with
``python -m midi_symmetry.threshold_sweep --out PATH``.
"""

from __future__ import annotations

import argparse
import csv
import itertools
from contextlib import contextmanager
from pathlib import Path
from typing import Iterator, Sequence

import midi_symmetry.symmetry_state as state_model
from midi_symmetry.validation.state_prototype import STATE_CASES, score_state_case


PARAMETERS = (
    "ACTIVE_MIN",
    "WEAK_DROP",
    "CONFIDENCE_GATE",
    "AMBIGUITY_GAP",
    "RECOVERY_HORIZON",
    "PERSISTENCE_MIN",
)

DEFAULT_GRID: dict[str, tuple[float | int, ...]] = {
    "ACTIVE_MIN": (0.65, 0.70),
    "WEAK_DROP": (0.10, 0.12),
    "CONFIDENCE_GATE": (0.40, 0.50),
    "AMBIGUITY_GAP": (0.08, 0.10),
    "RECOVERY_HORIZON": (1, 2),
    "PERSISTENCE_MIN": (2, 3),
}

DEFAULTS: dict[str, float | int] = {
    "ACTIVE_MIN": 0.70,
    "WEAK_DROP": 0.12,
    "CONFIDENCE_GATE": 0.50,
    "AMBIGUITY_GAP": 0.10,
    "RECOVERY_HORIZON": 2,
    "PERSISTENCE_MIN": 3,
}

FIELDNAMES = (
    "record_type",
    "case",
    *PARAMETERS,
    "AMBIGUITY_FLOOR",
    "is_default",
    "active_groups_by_window",
    "transition_types",
    "n_preservation",
    "n_weakening",
    "n_breaking",
    "n_transform",
    "n_new_established",
    "n_unestablished",
    "note",
)


def _ambiguity_floor(active_min: float | int) -> float:
    """Preserve the decimal classifier rule without binary-float drift."""
    return round(float(active_min) - 0.05, 12)


@contextmanager
def _temporary_thresholds(values: dict[str, float | int]) -> Iterator[None]:
    original = {
        "ACTIVE_MIN": state_model.ACTIVE_MIN,
        "AMBIGUITY_FLOOR": state_model.AMBIGUITY_FLOOR,
        "WEAK_DROP": state_model.WEAK_DROP,
        "AMBIGUITY_GAP": state_model.AMBIGUITY_GAP,
        "RECOVERY_HORIZON": state_model.RECOVERY_HORIZON,
        "PERSISTENCE_MIN": state_model.PERSISTENCE_MIN,
        "_gated": state_model._gated,
    }
    for name in (
        "ACTIVE_MIN",
        "WEAK_DROP",
        "AMBIGUITY_GAP",
        "RECOVERY_HORIZON",
        "PERSISTENCE_MIN",
    ):
        setattr(state_model, name, values[name])
    state_model.AMBIGUITY_FLOOR = _ambiguity_floor(values["ACTIVE_MIN"])

    confidence_gate = float(values["CONFIDENCE_GATE"])

    def gated(score: float, confidence: float | None) -> float:
        s = float(score or 0.0)
        if confidence is None:
            return s
        c = float(confidence)
        return s if c >= confidence_gate else s * c

    state_model._gated = gated
    try:
        yield
    finally:
        for name, value in original.items():
            setattr(state_model, name, value)


def _parameter_sets(
    grid: dict[str, Sequence[float | int]],
) -> Iterator[dict[str, float | int]]:
    for combination in itertools.product(*(grid[name] for name in PARAMETERS)):
        yield dict(zip(PARAMETERS, combination))


def sweep_rows(
    grid: dict[str, Sequence[float | int]] | None = None,
) -> list[dict[str, object]]:
    """Return metadata plus one row per parameter set and synthetic case."""
    selected = DEFAULT_GRID if grid is None else grid
    rows: list[dict[str, object]] = [
        {
            "record_type": "metadata",
            "note": "BROKEN_MAX is not a parameter of the classifier.",
        }
    ]
    for values in _parameter_sets(selected):
        with _temporary_thresholds(values):
            for case in STATE_CASES:
                states, transitions = score_state_case(case)
                types = [str(row["transition_type"]) for row in transitions]
                row: dict[str, object] = {
                    "record_type": "result",
                    "case": case,
                    **values,
                    "AMBIGUITY_FLOOR": _ambiguity_floor(values["ACTIVE_MIN"]),
                    "is_default": values == DEFAULTS,
                    "active_groups_by_window": "|".join(
                        str(item["active_groups"]) for item in states
                    ),
                    "transition_types": "|".join(types),
                    "note": "",
                }
                for kind in state_model.TRANSITION_TYPES:
                    row[f"n_{kind}"] = types.count(kind)
                rows.append(row)
    return rows


def write_threshold_sweep(
    out: str | Path,
    grid: dict[str, Sequence[float | int]] | None = None,
) -> Path:
    """Write a local CSV selected by ``out``; no findings are updated."""
    path = Path(out)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=FIELDNAMES)
        writer.writeheader()
        writer.writerows(sweep_rows(grid))
    return path


def _float_values(raw: str) -> tuple[float, ...]:
    return tuple(float(value) for value in raw.split(","))


def _int_values(raw: str) -> tuple[int, ...]:
    return tuple(int(value) for value in raw.split(","))


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, help="Local output CSV path.")
    parser.add_argument("--active-min", type=_float_values, default=DEFAULT_GRID["ACTIVE_MIN"])
    parser.add_argument("--weak-drop", type=_float_values, default=DEFAULT_GRID["WEAK_DROP"])
    parser.add_argument(
        "--confidence-gate",
        type=_float_values,
        default=DEFAULT_GRID["CONFIDENCE_GATE"],
    )
    parser.add_argument(
        "--ambiguity-gap",
        type=_float_values,
        default=DEFAULT_GRID["AMBIGUITY_GAP"],
    )
    parser.add_argument(
        "--recovery-horizon",
        type=_int_values,
        default=DEFAULT_GRID["RECOVERY_HORIZON"],
    )
    parser.add_argument(
        "--persistence-min",
        type=_int_values,
        default=DEFAULT_GRID["PERSISTENCE_MIN"],
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    grid = {
        "ACTIVE_MIN": args.active_min,
        "WEAK_DROP": args.weak_drop,
        "CONFIDENCE_GATE": args.confidence_gate,
        "AMBIGUITY_GAP": args.ambiguity_gap,
        "RECOVERY_HORIZON": args.recovery_horizon,
        "PERSISTENCE_MIN": args.persistence_min,
    }
    path = write_threshold_sweep(args.out, grid)
    print(f"wrote {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
