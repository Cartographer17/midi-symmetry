"""Analyses A–I on extracted song / window tables.

Deterministic seed: ``STUDIES_SEED``. MIDI is not re-parsed; read CSV
feature tables from ``midi-symmetry extract``.
"""

from __future__ import annotations

import csv
import json
import math
import random
from pathlib import Path
from typing import Any, Sequence

from midi_symmetry.analyze import ALL_METRIC_KEYS
from midi_symmetry.statsutil import (
    benjamini_hochberg,
    fisher_z_pvalue,
    ols_slope,
    pearson_r,
    spearman_rho,
)

STUDIES_SEED = 20260914
POP_FIELDS = ("song_hotttnesss", "artist_hotttnesss", "artist_familiarity")
FEATURE_KEYS = (
    "R_s",
    "P_s",
    "R_b",
    "P_b",
    "rhythmic_rotational_symmetry",
    "rhythmic_reflection_symmetry",
    "ioi_palindrome_symmetry",
    "pitch_transpositional_symmetry",
    "pitch_inversion_symmetry",
    "sequential_contour_symmetry",
    "contextual_breaking_mean",
    "contextual_breaking_max",
    "mean_established_pattern_confidence",
    "note_density_per_beat",
    "duration_beats",
)


def _read_csv(path: Path) -> list[dict[str, Any]]:
    with path.open(newline="") as handle:
        rows = []
        for row in csv.DictReader(handle):
            cleaned = {}
            for key, value in row.items():
                if value is None or value == "":
                    cleaned[key] = None
                    continue
                try:
                    cleaned[key] = float(value) if _looks_float(value) else value
                except ValueError:
                    cleaned[key] = value
            rows.append(cleaned)
        return rows


def _looks_float(value: str) -> bool:
    try:
        float(value)
        return True
    except (TypeError, ValueError):
        return False


def _finite(rows: Sequence[dict[str, Any]], key: str) -> list[float]:
    out = []
    for row in rows:
        value = row.get(key)
        if isinstance(value, (int, float)) and math.isfinite(value):
            out.append(float(value))
    return out


def _pairs(rows: Sequence[dict[str, Any]], x_key: str, y_key: str) -> tuple[list[float], list[float]]:
    xs, ys = [], []
    for row in rows:
        x, y = row.get(x_key), row.get(y_key)
        if isinstance(x, (int, float)) and isinstance(y, (int, float)):
            if math.isfinite(x) and math.isfinite(y):
                xs.append(float(x))
                ys.append(float(y))
    return xs, ys


def _write_csv(path: Path, rows: Sequence[dict[str, Any]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if not rows:
        path.write_text("")
        return
    fields: list[str] = []
    seen: set[str] = set()
    for row in rows:
        for key in row:
            if key not in seen:
                fields.append(key)
                seen.add(key)
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            writer.writerow(row)


def _maybe_plot():
    try:
        import matplotlib

        matplotlib.use("Agg")
        import matplotlib.pyplot as plt

        return plt
    except ImportError:
        return None


def _np():
    import numpy as np

    return np


def aggregate_by_track(rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
    """Mean numeric fields per MSD track so sibling MIDIs are not independent."""
    groups: dict[str, list[dict[str, Any]]] = {}
    unmatched: list[dict[str, Any]] = []
    for row in rows:
        track = row.get("msd_track_id")
        if not track:
            unmatched.append(dict(row))
            continue
        groups.setdefault(str(track), []).append(row)
    out: list[dict[str, Any]] = []
    for track, items in groups.items():
        merged = dict(items[0])
        merged["msd_track_id"] = track
        merged["n_midis"] = len(items)
        keys = set()
        for item in items:
            keys.update(item)
        for key in keys:
            vals = []
            texts = []
            for item in items:
                value = item.get(key)
                if isinstance(value, (int, float)) and not isinstance(value, bool):
                    vals.append(float(value))
                elif isinstance(value, str) and value:
                    texts.append(value)
            if vals:
                merged[key] = sum(vals) / len(vals)
            elif texts:
                merged[key] = texts[0]
        out.append(merged)
    out.extend(unmatched)
    return out


def descriptive(rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
    keys = [k for k in FEATURE_KEYS if any(isinstance(r.get(k), (int, float)) for r in rows)]
    keys = list(dict.fromkeys(list(keys) + [k for k in ALL_METRIC_KEYS if k not in keys]))
    out = []
    for key in keys:
        vals = _finite(rows, key)
        if not vals:
            out.append({"feature": key, "n": 0})
            continue
        vals_sorted = sorted(vals)
        n = len(vals)
        mean = sum(vals) / n
        var = sum((v - mean) ** 2 for v in vals) / n
        out.append(
            {
                "feature": key,
                "n": n,
                "mean": mean,
                "std": math.sqrt(var),
                "min": vals_sorted[0],
                "p25": vals_sorted[int(0.25 * (n - 1))],
                "median": vals_sorted[n // 2],
                "p75": vals_sorted[int(0.75 * (n - 1))],
                "max": vals_sorted[-1],
            }
        )
    return out


def correlations_vs_popularity(rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
    metrics = [k for k in FEATURE_KEYS if k in (rows[0] if rows else {})] or list(FEATURE_KEYS)
    results = []
    for field in POP_FIELDS:
        for metric in metrics:
            x, y = _pairs(rows, metric, field)
            n = len(x)
            r = pearson_r(x, y) if n >= 8 else None
            rho = spearman_rho(x, y) if n >= 8 else None
            results.append(
                {
                    "popularity_field": field,
                    "metric": metric,
                    "n": n,
                    "pearson_r": r,
                    "pearson_p": fisher_z_pvalue(r, n),
                    "spearman_rho": rho,
                    "spearman_p": fisher_z_pvalue(rho, n),
                    "ols_slope": (ols_slope(x, y) or {}).get("slope") if n >= 8 else None,
                    "ols_r2": (ols_slope(x, y) or {}).get("r2") if n >= 8 else None,
                }
            )
        field_rows = [row for row in results if row["popularity_field"] == field]
        pvals = [row["pearson_p"] for row in field_rows]
        for row, fdr in zip(field_rows, benjamini_hochberg(pvals)):
            row["pearson_p_fdr"] = fdr
    return results


def nonlinear_fits(rows: Sequence[dict[str, Any]], y_key: str = "artist_hotttnesss") -> list[dict[str, Any]]:
    np = _np()
    out = []
    for x_key in ("R_s", "P_s", "contextual_breaking_mean", "overall_rhythmic_symmetry"):
        x, y = _pairs(rows, x_key, y_key)
        if len(x) < 12:
            out.append({"x": x_key, "y": y_key, "n": len(x), "note": "too few points"})
            continue
        xa = np.asarray(x, dtype=float)
        ya = np.asarray(y, dtype=float)
        coef2 = np.polyfit(xa, ya, 2)
        pred2 = np.polyval(coef2, xa)
        ss_res = float(np.sum((ya - pred2) ** 2))
        ss_tot = float(np.sum((ya - ya.mean()) ** 2)) or 1.0
        # running-mean smoother (equal-count bins) as a LOESS stand-in
        order = np.argsort(xa)
        xs, ys = xa[order], ya[order]
        bin_n = max(8, len(xs) // 10)
        smooth = []
        for i in range(len(xs)):
            lo = max(0, i - bin_n)
            hi = min(len(xs), i + bin_n + 1)
            smooth.append(float(ys[lo:hi].mean()))
        out.append(
            {
                "x": x_key,
                "y": y_key,
                "n": int(len(x)),
                "poly2_coef": [float(c) for c in coef2],
                "poly2_r2": 1.0 - ss_res / ss_tot,
                "smooth_x": [float(v) for v in xs[:: max(1, len(xs) // 40)]],
                "smooth_y": smooth[:: max(1, len(xs) // 40)],
            }
        )
    return out


def _ranks(values: Sequence[float]) -> list[float]:
    order = sorted(range(len(values)), key=lambda i: values[i])
    ranks = [0.0] * len(values)
    i = 0
    while i < len(order):
        j = i
        while j + 1 < len(order) and values[order[j + 1]] == values[order[i]]:
            j += 1
        avg = (i + j) / 2.0 + 1.0
        for k in range(i, j + 1):
            ranks[order[k]] = avg
        i = j + 1
    return ranks


def kruskal_wallis(groups: dict[str, list[float]]) -> dict[str, Any]:
    labels = [k for k, v in groups.items() if len(v) >= 2]
    if len(labels) < 2:
        return {"H": None, "n_groups": len(labels), "note": "need ≥2 groups with n≥2"}
    flat: list[float] = []
    sizes = []
    for lab in labels:
        sizes.append(len(groups[lab]))
        flat.extend(groups[lab])
    ranks = _ranks(flat)
    N = len(flat)
    acc = 0
    h = 0.0
    for n in sizes:
        group_ranks = ranks[acc : acc + n]
        acc += n
        rbar = sum(group_ranks)
        h += (rbar * rbar) / n
    H = (12.0 / (N * (N + 1))) * h - 3.0 * (N + 1)
    return {"H": H, "n_groups": len(labels), "N": N, "groups": labels, "sizes": sizes}


def genre_comparisons(rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
    out = []
    genres = {}
    for row in rows:
        g = row.get("genre")
        if not g:
            continue
        genres.setdefault(str(g), []).append(row)
    if len(genres) < 2:
        return [{"note": "not enough genre labels for group tests", "n_labeled": sum(len(v) for v in genres.values())}]
    for metric in ("R_s", "P_s", "contextual_breaking_mean", "artist_hotttnesss"):
        groups = {g: _finite(items, metric) for g, items in genres.items()}
        groups = {g: v for g, v in groups.items() if len(v) >= 3}
        test = kruskal_wallis(groups)
        test["metric"] = metric
        test["n_labeled"] = sum(len(v) for v in groups.values())
        out.append(test)
    return out


def pca_features(rows: Sequence[dict[str, Any]], keys: Sequence[str] | None = None) -> dict[str, Any]:
    np = _np()
    keys = list(keys or ("R_s", "P_s", "contextual_breaking_mean", "mean_established_pattern_confidence",
                          "rhythmic_rotational_symmetry", "pitch_inversion_symmetry"))
    matrix = []
    keep = []
    for row in rows:
        vec = []
        ok = True
        for key in keys:
            value = row.get(key)
            if not isinstance(value, (int, float)) or not math.isfinite(value):
                ok = False
                break
            vec.append(float(value))
        if ok:
            matrix.append(vec)
            keep.append(row)
    if len(matrix) < 5:
        return {"n": len(matrix), "note": "too few complete rows"}
    X = np.asarray(matrix, dtype=float)
    mu = X.mean(axis=0)
    sd = X.std(axis=0)
    sd = np.where(sd == 0, 1.0, sd)
    Z = (X - mu) / sd
    _u, s, vt = np.linalg.svd(Z, full_matrices=False)
    n = Z.shape[0]
    var = (s ** 2) / max(n - 1, 1)
    var_ratio = var / var.sum()
    scores = Z @ vt[:2].T
    return {
        "n": int(n),
        "features": list(keys),
        "mean": mu.tolist(),
        "std": sd.tolist(),
        "explained_variance_ratio": var_ratio[:4].tolist(),
        "loadings": [
            {"component": i + 1, **{keys[j]: float(vt[i, j]) for j in range(len(keys))}}
            for i in range(min(3, vt.shape[0]))
        ],
        "pc1": scores[:, 0].tolist(),
        "pc2": scores[:, 1].tolist(),
        "song_id": [row.get("song_id") for row in keep],
    }


def kmeans(X, k: int, seed: int, n_iter: int = 40):
    np = _np()
    rng = np.random.default_rng(seed)
    X = np.asarray(X, dtype=float)
    idx = rng.choice(len(X), size=min(k, len(X)), replace=False)
    centers = X[idx].copy()
    labels = np.zeros(len(X), dtype=int)
    for _ in range(n_iter):
        dist = ((X[:, None, :] - centers[None, :, :]) ** 2).sum(axis=2)
        labels = dist.argmin(axis=1)
        new = []
        for i in range(len(centers)):
            members = X[labels == i]
            new.append(members.mean(axis=0) if len(members) else centers[i])
        new_arr = np.vstack(new)
        if np.allclose(new_arr, centers):
            break
        centers = new_arr
    return labels, centers


def cluster_songs(rows: Sequence[dict[str, Any]], seed: int = STUDIES_SEED) -> dict[str, Any]:
    np = _np()
    keys = ["R_s", "P_s", "contextual_breaking_mean", "mean_established_pattern_confidence"]
    matrix, keep = [], []
    for row in rows:
        vec = []
        ok = True
        for key in keys:
            value = row.get(key)
            if not isinstance(value, (int, float)) or not math.isfinite(value):
                ok = False
                break
            vec.append(float(value))
        if ok:
            matrix.append(vec)
            keep.append(row)
    if len(matrix) < 8:
        return {"n": len(matrix), "note": "too few rows to cluster"}
    X = np.asarray(matrix, dtype=float)
    sd = X.std(axis=0)
    sd = np.where(sd == 0, 1.0, sd)
    Z = (X - X.mean(axis=0)) / sd
    k = 4 if len(Z) >= 16 else 2
    labels, centers = kmeans(Z, k, seed)
    clusters = []
    for i in range(k):
        members = [keep[j] for j in range(len(keep)) if int(labels[j]) == i]
        genres = {}
        pops = []
        for row in members:
            g = row.get("genre") or "unlabeled"
            genres[g] = genres.get(g, 0) + 1
            if isinstance(row.get("artist_hotttnesss"), (int, float)):
                pops.append(float(row["artist_hotttnesss"]))
        clusters.append(
            {
                "cluster": i,
                "n": len(members),
                "mean_R_s": float(np.mean([m["R_s"] for m in members])),
                "mean_P_s": float(np.mean([m["P_s"] for m in members])),
                "mean_artist_hotttnesss": (sum(pops) / len(pops)) if pops else None,
                "genre_counts": genres,
            }
        )
    assignment = [
        {"song_id": keep[i].get("song_id"), "cluster": int(labels[i]), "genre": keep[i].get("genre")}
        for i in range(len(keep))
    ]
    return {"k": k, "features": keys, "seed": seed, "clusters": clusters, "assignment": assignment}


def event_timing(windows: Sequence[dict[str, Any]]) -> dict[str, Any]:
    if not windows:
        return {"n_windows": 0}
    frac = []
    bvals = []
    peaks = []
    by_song: dict[str, list[dict[str, Any]]] = {}
    for row in windows:
        sid = str(row.get("midi_md5") or row.get("midi_path") or row.get("song_id") or "")
        by_song.setdefault(sid, []).append(row)
        n = row.get("n_windows") or 1
        idx = row.get("window_index") or 0
        try:
            frac.append(float(idx) / float(n))
            bvals.append(float(row.get("contextual_breaking") or 0.0))
        except (TypeError, ValueError, ZeroDivisionError):
            continue
    for sid, rows in by_song.items():
        live = [r for r in rows if isinstance(r.get("contextual_breaking"), (int, float))]
        if not live:
            continue
        peak = max(live, key=lambda r: float(r.get("contextual_breaking") or 0.0))
        n = float(peak.get("n_windows") or 1) or 1.0
        peaks.append(float(peak.get("window_index") or 0.0) / n)
    return {
        "n_windows": len(windows),
        "n_songs": len(by_song),
        "mean_breaking": sum(bvals) / len(bvals) if bvals else None,
        "mean_peak_location": sum(peaks) / len(peaks) if peaks else None,
        "peak_locations": peaks,
        "time_frac": frac[:: max(1, len(frac) // 200)],
        "breaking": bvals[:: max(1, len(bvals) // 200)],
    }


def bootstrap_corr(
    rows: Sequence[dict[str, Any]],
    x_key: str,
    y_key: str,
    *,
    n_boot: int = 400,
    seed: int = STUDIES_SEED,
) -> dict[str, Any]:
    x, y = _pairs(rows, x_key, y_key)
    n = len(x)
    if n < 12:
        return {"x": x_key, "y": y_key, "n": n, "note": "too few"}
    rng = random.Random(seed)
    obs = pearson_r(x, y)
    boots = []
    for _ in range(n_boot):
        idx = [rng.randrange(n) for _ in range(n)]
        xs = [x[i] for i in idx]
        ys = [y[i] for i in idx]
        r = pearson_r(xs, ys)
        if r is not None:
            boots.append(r)
    boots.sort()
    lo = boots[int(0.025 * (len(boots) - 1))] if boots else None
    hi = boots[int(0.975 * (len(boots) - 1))] if boots else None
    # permutation test of r = 0
    y_perm = list(y)
    null = []
    for _ in range(n_boot):
        rng.shuffle(y_perm)
        r = pearson_r(x, y_perm)
        if r is not None:
            null.append(r)
    p = None
    if obs is not None and null:
        p = sum(1 for v in null if abs(v) >= abs(obs)) / len(null)
    return {
        "x": x_key,
        "y": y_key,
        "n": n,
        "pearson_r": obs,
        "bootstrap_ci_low": lo,
        "bootstrap_ci_high": hi,
        "n_boot": n_boot,
        "permutation_p": p,
        "seed": seed,
    }


def _plot_all(out_dir: Path, songs, pca, clusters, events, nonlinear) -> list[str]:
    plt = _maybe_plot()
    if plt is None:
        return []
    fig_dir = out_dir / "figures"
    fig_dir.mkdir(parents=True, exist_ok=True)
    written = []
    rs = _finite(songs, "R_s")
    ps = _finite(songs, "P_s")
    if rs and ps:
        fig, ax = plt.subplots(figsize=(6, 5))
        ax.scatter(rs[: len(ps)], ps[: len(rs)], alpha=0.55, c="#1b4f72", s=18)
        ax.set_xlabel("R_s (rhythm symmetry)")
        ax.set_ylabel("P_s (pitch symmetry)")
        ax.set_title("E. Song coordinates (R_s, P_s)")
        fig.tight_layout()
        path = fig_dir / "E_coords_Rs_Ps.png"
        fig.savefig(path, dpi=130)
        plt.close(fig)
        written.append(str(path))
    if pca.get("pc1"):
        fig, ax = plt.subplots(figsize=(6, 5))
        ax.scatter(pca["pc1"], pca["pc2"], alpha=0.55, c="#0e7c66", s=18)
        ax.set_xlabel("PC1")
        ax.set_ylabel("PC2")
        ax.set_title("F. PCA of standardized symmetry features")
        fig.tight_layout()
        path = fig_dir / "F_pca.png"
        fig.savefig(path, dpi=130)
        plt.close(fig)
        written.append(str(path))
    if events.get("peak_locations"):
        fig, ax = plt.subplots(figsize=(6, 3.5))
        ax.hist(events["peak_locations"], bins=12, color="#6c3483", alpha=0.85)
        ax.set_xlabel("Strongest contextual event location (fraction of duration)")
        ax.set_ylabel("Songs")
        ax.set_title("H. Where the strongest B_t peak falls")
        fig.tight_layout()
        path = fig_dir / "H_event_timing.png"
        fig.savefig(path, dpi=130)
        plt.close(fig)
        written.append(str(path))
    return written


def render_findings(bundle: dict[str, Any]) -> str:
    songs_n = bundle.get("n_songs")
    windows_n = bundle.get("n_windows")
    lines = [
        "# Studies A–I (sample, not a census)",
        "",
        f"- Analysis unit: **{bundle.get('unit', 'row')}** (N={songs_n})",
        f"- MIDI transcription rows: **{bundle.get('n_midi_rows', songs_n)}**",
        f"- Windows: **{windows_n}**",
        f"- Seed: `{STUDIES_SEED}`",
        "",
        "These analyses read `analysis/features/` tables. MIDI was not re-parsed.",
        "",
        "## A. Descriptive",
        "",
        "See `A_descriptive.csv` for mean/sd/quartiles of component symmetries, z-coords, contextual breaking, and controls.",
        "",
        "## B. Correlations vs popularity",
        "",
    ]
    cors = bundle.get("B") or []
    usable = [r for r in cors if r.get("pearson_r") is not None]
    if not usable:
        lines.append("Not enough paired popularity values.")
    else:
        strongest = max(usable, key=lambda r: abs(r["pearson_r"]))
        lines.append(
            f"Strongest |Pearson r| is `{strongest['metric']}` vs `{strongest['popularity_field']}` "
            f"at r={strongest['pearson_r']:.3f} (N={strongest['n']}, FDR p={strongest.get('pearson_p_fdr')})."
        )
    lines += [
        "",
        "## C. Nonlinear (exploratory polynomial + running mean)",
        "",
        "Quadratic fits and equal-count running means are in `C_nonlinear.json`. Not a GAM; no black-box optimizer.",
        "",
        "## D. Genre comparisons",
        "",
    ]
    d = bundle.get("D") or []
    if d and d[0].get("H") is None and d[0].get("note"):
        lines.append(str(d[0]["note"]))
    else:
        for row in d:
            if row.get("H") is not None:
                lines.append(
                    f"- `{row.get('metric')}`: Kruskal–Wallis H={row['H']:.3f} "
                    f"on {row.get('n_groups')} groups, N={row.get('N')}."
                )
    lines += [
        "",
        "## E–G. Space, PCA, clusters",
        "",
        "z = (R_s, P_s, R_b, P_b) is plotted in `figures/E_coords_Rs_Ps.png`. "
        "PCA loadings: `F_pca_loadings.csv`. Clustering fits **without genre**; genre/popularity are compared after.",
        "",
        "## H. Event timing",
        "",
    ]
    h = bundle.get("H") or {}
    if h.get("mean_peak_location") is not None:
        lines.append(
            f"Mean location of the strongest contextual peak: {h['mean_peak_location']:.2f} of duration "
            f"(1 = end). N_songs={h.get('n_songs')}."
        )
    lines += [
        "",
        "## I. Uncertainty",
        "",
        "Bootstrap 95% CIs and permutation tests for selected Pearson r are in `I_uncertainty.csv`.",
        "",
        "## Caveats",
        "",
        "- Convenience sample / tar prefix unless you scored a random slice.",
        "- Genre coverage is whatever matched tagtraum/Last.fm; unmatched ids are in `exclusions.csv`.",
        "- Clustering and PCA are descriptive, not a ground-truth taxonomy.",
        "",
    ]
    return "\n".join(lines) + "\n"


def run_studies(
    songs_path: Path,
    windows_path: Path | None,
    out_dir: Path,
    *,
    seed: int = STUDIES_SEED,
) -> dict[str, Any]:
    songs = _read_csv(songs_path)
    windows = _read_csv(windows_path) if windows_path and windows_path.is_file() else []
    tracks = aggregate_by_track(songs)
    infer = tracks if len(tracks) >= 8 else songs
    out_dir.mkdir(parents=True, exist_ok=True)
    a = descriptive(infer)
    b = correlations_vs_popularity(infer)
    try:
        c = nonlinear_fits(infer)
    except ImportError:
        c = [{"note": "numpy required for polynomial fits"}]
    d = genre_comparisons(infer)
    try:
        pca = pca_features(infer)
    except ImportError:
        pca = {"note": "numpy required"}
    try:
        clusters = cluster_songs(infer, seed=seed)
    except ImportError:
        clusters = {"note": "numpy required"}
    h = event_timing(windows)
    i_rows = [
        bootstrap_corr(infer, "R_s", "artist_hotttnesss", seed=seed),
        bootstrap_corr(infer, "P_s", "artist_hotttnesss", seed=seed),
        bootstrap_corr(infer, "contextual_breaking_mean", "artist_hotttnesss", seed=seed),
        bootstrap_corr(infer, "R_s", "artist_familiarity", seed=seed),
    ]
    _write_csv(out_dir / "A_descriptive.csv", a)
    _write_csv(out_dir / "B_correlations.csv", b)
    (out_dir / "C_nonlinear.json").write_text(json.dumps(c, indent=2) + "\n")
    _write_csv(out_dir / "D_genre.csv", d)
    _write_csv(out_dir / "F_pca_loadings.csv", pca.get("loadings") or [])
    _write_csv(out_dir / "G_clusters.csv", clusters.get("clusters") or [])
    _write_csv(out_dir / "G_assignment.csv", clusters.get("assignment") or [])
    _write_csv(out_dir / "I_uncertainty.csv", i_rows)
    (out_dir / "H_events.json").write_text(json.dumps({k: v for k, v in h.items() if k not in {"time_frac", "breaking", "peak_locations"}}, indent=2) + "\n")
    figures = _plot_all(out_dir, infer, pca, clusters, h, c)
    bundle = {
        "n_songs": len(infer),
        "n_midi_rows": len(songs),
        "n_windows": len(windows),
        "unit": "msd_track" if infer is tracks else "midi",
        "seed": seed,
        "B": b,
        "D": d,
        "H": {k: h.get(k) for k in ("n_windows", "n_songs", "mean_breaking", "mean_peak_location")},
        "figures": figures,
        "pca_explained": pca.get("explained_variance_ratio"),
    }
    (out_dir / "summary.json").write_text(json.dumps(bundle, indent=2) + "\n")
    (out_dir / "FINDINGS.md").write_text(render_findings(bundle))
    e_rows = [{"song_id": r.get("msd_track_id") or r.get("song_id"), "R_s": r.get("R_s"), "P_s": r.get("P_s"), "R_b": r.get("R_b"), "P_b": r.get("P_b"), "genre": r.get("genre"), "n_midis": r.get("n_midis")} for r in infer]
    _write_csv(out_dir / "E_coords.csv", e_rows)
    _write_csv(out_dir / "tracks.csv", infer)
    return bundle


def run_cli(argv: Sequence[str] | None = None) -> int:
    import argparse
    import sys

    parser = argparse.ArgumentParser(
        prog="midi-symmetry analyze-studies",
        description="Run analyses A–I on extracted song/window CSV tables.",
    )
    parser.add_argument("--songs", type=Path, default=Path("analysis/features/songs.csv"))
    parser.add_argument("--windows", type=Path, default=Path("analysis/features/windows.csv"))
    parser.add_argument("--out-dir", type=Path, default=Path("analysis/studies"))
    parser.add_argument("--seed", type=int, default=STUDIES_SEED)
    args = parser.parse_args(list(argv) if argv is not None else None)
    if not args.songs.is_file():
        print(f"error: missing songs table {args.songs}", file=sys.stderr)
        return 2
    bundle = run_studies(args.songs, args.windows, args.out_dir, seed=args.seed)
    print(f"N_songs={bundle['n_songs']} N_windows={bundle['n_windows']} out={args.out_dir}")
    return 0
