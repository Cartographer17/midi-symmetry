"""S_t / B_t component vectors and heuristic transition labels.

z = (R_s, P_s, R_b, P_b) stays for compatibility and plots. The deeper
representation is the named component vector plus per-group B_g,t.
"""

from __future__ import annotations

from typing import Any, Sequence

from midi_symmetry.schema import COMPONENT_VECTOR_KEYS, TRANSFORM_GROUPS


def component_vector(row: dict[str, Any]) -> dict[str, float]:
    out = {}
    aliases = {
        "pitch_class_transposition_distribution_similarity": "pitch_transpositional_symmetry",
        "pitch_class_inversion_distribution_similarity": "pitch_inversion_symmetry",
    }
    for key in COMPONENT_VECTOR_KEYS:
        value = row.get(key)
        if value is None and key in aliases:
            value = row.get(aliases[key])
        if isinstance(value, (int, float)):
            out[key] = float(value)
    return out


def label_step(confidence: float, deviation: float, *, other_low_d: bool = False) -> str:
    """Heuristic: preserved / weakened / broken / transformed / new established.

    Thresholds are documented defaults, not fitted to a labeled set.
    """
    if confidence < 0.25 and deviation < 0.25:
        return "new_established" if confidence > 0.05 else "unestablished"
    if confidence >= 0.55 and deviation < 0.20:
        return "preserved"
    if confidence >= 0.55 and deviation < 0.45:
        return "weakened"
    if confidence >= 0.55 and deviation >= 0.45:
        return "transformed" if other_low_d else "broken"
    if confidence < 0.55 and deviation >= 0.45:
        return "broken"
    return "weakened"


def label_windows(transform_rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
    by_t: dict[int, list[dict[str, Any]]] = {}
    for row in transform_rows:
        by_t.setdefault(int(row["window_index"]), []).append(row)
    out = []
    for t, items in sorted(by_t.items()):
        low_d = [r["group"] for r in items if r["deviation"] < 0.20 and r["confidence"] >= 0.4]
        labels = {}
        for row in items:
            other = any(g != row["group"] and g in low_d for g in TRANSFORM_GROUPS)
            labels[row["group"]] = label_step(row["confidence"], row["deviation"], other_low_d=other)
        # Dominant story for the window.
        if any(v == "transformed" for v in labels.values()):
            dominant = "transformed"
        elif any(v == "broken" for v in labels.values()) and any(v == "preserved" for v in labels.values()):
            dominant = "transformed"
        elif all(v in {"preserved", "unestablished", "new_established"} for v in labels.values()):
            dominant = "preserved"
        elif any(v == "broken" for v in labels.values()):
            dominant = "broken"
        else:
            dominant = "weakened"
        out.append(
            {
                "window_index": t,
                "dominant": dominant,
                **{f"label_{g}": labels.get(g) for g in TRANSFORM_GROUPS},
                **{f"C_{r['group']}": r["confidence"] for r in items},
                **{f"D_{r['group']}": r["deviation"] for r in items},
                **{f"B_{r['group']}": r["breaking"] for r in items},
            }
        )
    return out
