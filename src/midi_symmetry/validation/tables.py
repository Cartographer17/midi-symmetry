"""Feature redundancy and aggregate-score validity on committed song tables."""

from __future__ import annotations

import csv
import math
from pathlib import Path
from typing import Any, Sequence

from midi_symmetry.statsutil import pearson_r, spearman_rho
from midi_symmetry.validation.constants import COMPONENT_KEYS, MAJOR_FEATURES


def read_csv(path: Path) -> list[dict[str, Any]]:
    rows = []
    with path.open(newline="") as handle:
        for raw in csv.DictReader(handle):
            row = {}
            for key, value in raw.items():
                if value is None or value == "":
                    row[key] = None
                    continue
                try:
                    row[key] = float(value)
                except ValueError:
                    row[key] = value
            rows.append(row)
    return rows


def _col(rows: Sequence[dict[str, Any]], key: str) -> list[float]:
    out = []
    for row in rows:
        value = row.get(key)
        if isinstance(value, (int, float)) and math.isfinite(float(value)):
            out.append(float(value))
    return out


def _pairs(rows: Sequence[dict[str, Any]], a: str, b: str) -> tuple[list[float], list[float]]:
    xs, ys = [], []
    for row in rows:
        x, y = row.get(a), row.get(b)
        if isinstance(x, (int, float)) and isinstance(y, (int, float)):
            if math.isfinite(float(x)) and math.isfinite(float(y)):
                xs.append(float(x))
                ys.append(float(y))
    return xs, ys


def correlation_matrix(rows: Sequence[dict[str, Any]], keys: Sequence[str]) -> list[dict[str, Any]]:
    out = []
    present = [k for k in keys if any(isinstance(r.get(k), (int, float)) for r in rows)]
    for i, a in enumerate(present):
        for b in present[i:]:
            xs, ys = _pairs(rows, a, b)
            out.append(
                {
                    "a": a,
                    "b": b,
                    "n": len(xs),
                    "pearson": pearson_r(xs, ys),
                    "spearman": spearman_rho(xs, ys),
                }
            )
    return out


def classify_pair(r: float | None) -> str:
    if r is None:
        return "unstable"
    ar = abs(r)
    if ar >= 0.85:
        return "nearly_redundant"
    if ar >= 0.40:
        return "overlapping"
    return "distinct"


def pca_loadings(rows: Sequence[dict[str, Any]], keys: Sequence[str]) -> dict[str, Any]:
    import numpy as np

    present = [k for k in keys if any(isinstance(r.get(k), (int, float)) for r in rows)]
    matrix = []
    for row in rows:
        vec = []
        ok = True
        for key in present:
            value = row.get(key)
            if not isinstance(value, (int, float)) or not math.isfinite(float(value)):
                ok = False
                break
            vec.append(float(value))
        if ok:
            matrix.append(vec)
    if len(matrix) < 8:
        return {"n": len(matrix), "note": "too few complete rows"}
    X = np.asarray(matrix, dtype=float)
    mu = X.mean(axis=0)
    sd = X.std(axis=0)
    sd = np.where(sd == 0, 1.0, sd)
    Z = (X - mu) / sd
    _u, s, vt = np.linalg.svd(Z, full_matrices=False)
    n = Z.shape[0]
    var = (s ** 2) / max(n - 1, 1)
    ratio = var / var.sum()
    return {
        "n": int(n),
        "features": present,
        "explained_variance_ratio": ratio.tolist(),
        "loadings": [
            {"component": i + 1, **{present[j]: float(vt[i, j]) for j in range(len(present))}}
            for i in range(min(4, vt.shape[0]))
        ],
        "pc_scores": (Z @ vt[:2].T).tolist(),
    }


def hierarchical_clusters(corr_rows: list[dict[str, Any]], keys: Sequence[str]) -> list[dict[str, Any]]:
    """Average-linkage on distance = 1 - |Spearman|. Descriptive only."""
    keys = list(keys)
    dist = {k: {k: 0.0} for k in keys}
    for row in corr_rows:
        a, b = row["a"], row["b"]
        rho = row.get("spearman")
        d = 1.0 - abs(float(rho)) if rho is not None else 1.0
        dist.setdefault(a, {})[b] = d
        dist.setdefault(b, {})[a] = d
        dist[a][a] = 0.0
        dist[b][b] = 0.0

    clusters = {k: [k] for k in keys}
    active = set(keys)
    history = []
    step = 0
    while len(active) > 1:
        best = None
        pair = None
        for a in active:
            for b in active:
                if a >= b:
                    continue
                # average linkage
                ds = [dist[x][y] for x in clusters[a] for y in clusters[b]]
                d = sum(ds) / len(ds)
                if best is None or d < best:
                    best = d
                    pair = (a, b)
        if pair is None:
            break
        a, b = pair
        step += 1
        name = f"merge_{step}"
        clusters[name] = clusters[a] + clusters[b]
        history.append(
            {
                "step": step,
                "left": a,
                "right": b,
                "distance": best,
                "size": len(clusters[name]),
                "members": ",".join(clusters[name]),
            }
        )
        active.remove(a)
        active.remove(b)
        active.add(name)
        dist[name] = {}
        for other in list(active):
            if other == name:
                dist[name][name] = 0.0
                continue
            ds = [dist[x][y] for x in clusters[name] for y in clusters[other]]
            d = sum(ds) / len(ds)
            dist[name][other] = d
            dist.setdefault(other, {})[name] = d
    return history


def redundancy_report(rows: Sequence[dict[str, Any]]) -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, Any]]:
    keys = [k for k in MAJOR_FEATURES if any(isinstance(r.get(k), (int, float)) for r in rows)]
    # Drop exact complements that are algebraically redundant by definition.
    skip_pairs = {
        frozenset({"overall_rhythmic_symmetry", "rhythmic_symmetry_breaking"}),
        frozenset({"overall_pitch_symmetry", "pitch_symmetry_breaking"}),
        frozenset({"R_s", "overall_rhythmic_symmetry"}),
        frozenset({"P_s", "overall_pitch_symmetry"}),
        frozenset({"R_s", "R_b"}),
        frozenset({"P_s", "P_b"}),
        frozenset({"R_b", "rhythmic_symmetry_breaking"}),
        frozenset({"P_b", "pitch_symmetry_breaking"}),
        frozenset({"R_s", "rhythmic_symmetry_breaking"}),
        frozenset({"P_s", "pitch_symmetry_breaking"}),
        frozenset({"overall_rhythmic_symmetry", "R_b"}),
        frozenset({"overall_pitch_symmetry", "P_b"}),
    }
    corr = correlation_matrix(rows, keys)
    classified = []
    for row in corr:
        pair = frozenset({row["a"], row["b"]})
        algebraic = pair in skip_pairs or row["a"] == row["b"]
        classified.append(
            {
                **row,
                "class": "algebraic_identity" if algebraic else classify_pair(row["pearson"]),
                "algebraic_identity": algebraic,
            }
        )
    pca = pca_loadings(rows, [k for k in keys if k not in {"n_major_breaking_events", "R_s", "P_s"}])
    return classified, hierarchical_clusters(corr, keys), pca


def reliability_weighted_mean(components: dict[str, float], icc: dict[str, float | None]) -> float | None:
    acc = 0.0
    wsum = 0.0
    for key, value in components.items():
        weight = icc.get(key)
        if weight is None:
            continue
        weight = max(0.0, float(weight))
        acc += value * weight
        wsum += weight
    if wsum <= 0:
        return None
    return acc / wsum


def aggregate_comparison(
    rows: Sequence[dict[str, Any]],
    icc_by_feature: dict[str, float | None] | None = None,
) -> list[dict[str, Any]]:
    """Compare equal-weight R_s/P_s vs components vs PCA vs reliability weights.

    Does not replace the production aggregates.
    """
    import numpy as np

    icc_by_feature = icc_by_feature or {}
    rhythm_keys = [
        "rhythmic_rotational_symmetry",
        "rhythmic_reflection_symmetry",
        "ioi_palindrome_symmetry",
    ]
    pitch_keys = [
        "pitch_transpositional_symmetry",
        "pitch_inversion_symmetry",
        "sequential_contour_symmetry",
    ]
    complete = []
    for row in rows:
        needed = rhythm_keys + pitch_keys + ["R_s", "P_s"]
        if all(isinstance(row.get(k), (int, float)) for k in needed):
            complete.append(row)
    if len(complete) < 8:
        return [{"note": "too few rows for aggregate comparison", "n": len(complete)}]

    def col(key: str) -> list[float]:
        return [float(r[key]) for r in complete]

    r_s = col("R_s")
    p_s = col("P_s")
    r_eq = [
        (
            float(r["rhythmic_rotational_symmetry"])
            + float(r["rhythmic_reflection_symmetry"])
            + float(r["ioi_palindrome_symmetry"])
        )
        / 3.0
        for r in complete
    ]
    # Confirm production R_s == equal-weight mean
    r_match = sum(abs(a - b) for a, b in zip(r_s, r_eq)) / len(r_s)

    r_rel = []
    p_rel = []
    for row in complete:
        r_rel.append(
            reliability_weighted_mean(
                {k: float(row[k]) for k in rhythm_keys},
                icc_by_feature,
            )
        )
        p_rel.append(
            reliability_weighted_mean(
                {k: float(row[k]) for k in pitch_keys},
                icc_by_feature,
            )
        )

    Xr = np.asarray([[float(r[k]) for k in rhythm_keys] for r in complete])
    Zr = (Xr - Xr.mean(0)) / np.where(Xr.std(0) == 0, 1.0, Xr.std(0))
    _u, _s, vt = np.linalg.svd(Zr, full_matrices=False)
    pc1_r = (Zr @ vt[0]).tolist()
    # Flip PC1 so it correlates positively with R_s (sign is arbitrary).
    if pearson_r(pc1_r, r_s) is not None and pearson_r(pc1_r, r_s) < 0:
        pc1_r = [-x for x in pc1_r]
        vt = vt.copy()
        vt[0] *= -1

    Xp = np.asarray([[float(r[k]) for k in pitch_keys] for r in complete])
    Zp = (Xp - Xp.mean(0)) / np.where(Xp.std(0) == 0, 1.0, Xp.std(0))
    _u, _s, vtp = np.linalg.svd(Zp, full_matrices=False)
    pc1_p = (Zp @ vtp[0]).tolist()
    if pearson_r(pc1_p, p_s) is not None and pearson_r(pc1_p, p_s) < 0:
        pc1_p = [-x for x in pc1_p]

    def pack(name: str, xs: list[float] | list[float | None], ys: list[float]) -> dict[str, Any]:
        clean_x, clean_y = [], []
        for a, b in zip(xs, ys):
            if a is None:
                continue
            clean_x.append(float(a))
            clean_y.append(float(b))
        return {
            "comparison": name,
            "n": len(clean_x),
            "pearson": pearson_r(clean_x, clean_y),
            "spearman": spearman_rho(clean_x, clean_y),
        }

    out = [
        {
            "comparison": "production_Rs_equals_equal_weight_components",
            "n": len(r_s),
            "mean_abs_diff": r_match,
            "note": "R_s is already the equal-weight mean; this is a sanity check, not a replacement.",
        },
        pack("Rs_vs_rotational", col("rhythmic_rotational_symmetry"), r_s),
        pack("Rs_vs_reflection", col("rhythmic_reflection_symmetry"), r_s),
        pack("Rs_vs_ioi", col("ioi_palindrome_symmetry"), r_s),
        pack("Ps_vs_transposition", col("pitch_transpositional_symmetry"), p_s),
        pack("Ps_vs_inversion", col("pitch_inversion_symmetry"), p_s),
        pack("Ps_vs_contour", col("sequential_contour_symmetry"), p_s),
        pack("Rs_vs_reliability_weighted", r_rel, r_s),
        pack("Ps_vs_reliability_weighted", p_rel, p_s),
        pack("Rs_vs_PC1_rhythm_components", pc1_r, r_s),
        pack("Ps_vs_PC1_pitch_components", pc1_p, p_s),
        pack("Rs_vs_rotation_reflection_mean", [
            (float(r["rhythmic_rotational_symmetry"]) + float(r["rhythmic_reflection_symmetry"])) / 2.0
            for r in complete
        ], r_s),
    ]
    return out
