"""Validation plots (matplotlib Agg). Failures are skipped, not faked."""

from __future__ import annotations

from pathlib import Path
from typing import Any, Sequence


def _plt():
    try:
        import matplotlib

        matplotlib.use("Agg")
        import matplotlib.pyplot as plt

        return plt
    except ImportError:
        return None


def _save(fig, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fig.tight_layout()
    fig.savefig(path, dpi=140)
    fig.clf()


def plot_synthetic_bars(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    core = [r for r in rows if not r.get("extra")]
    names = [r["name"] for r in core]
    fig, axes = plt.subplots(2, 1, figsize=(11, 8), sharex=True)
    for ax, key, title in (
        (axes[0], "overall_rhythmic_symmetry", "Overall rhythmic symmetry"),
        (axes[1], "overall_pitch_symmetry", "Overall pitch symmetry"),
    ):
        ax.bar(range(len(core)), [float(r[key]) for r in core], color="#3c6e71")
        ax.set_ylabel(title)
        ax.set_ylim(0, 1)
        ax.set_xticks(range(len(names)))
        ax.set_xticklabels(names, rotation=40, ha="right", fontsize=8)
    axes[0].set_title("Synthetic cases (production scores)")
    _save(fig, path)
    plt.close(fig)


def plot_perturbation(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    fig, axes = plt.subplots(1, 2, figsize=(11, 4.5))
    metrics = (
        (axes[0], "overall_rhythmic_symmetry", "Symmetry vs perturbation"),
        (axes[1], "rhythmic_symmetry_breaking", "Breaking vs perturbation"),
    )
    sources = sorted({r["source"] for r in rows})
    perts = sorted({r["perturbation"] for r in rows})
    for ax, metric, title in metrics:
        for source in sources[:3]:
            for pert in perts[:3]:
                pts = [r for r in rows if r["source"] == source and r["perturbation"] == pert]
                pts = sorted(pts, key=lambda r: r["level"])
                if not pts:
                    continue
                ax.plot(
                    [r["level"] for r in pts],
                    [r[metric] for r in pts],
                    marker="o",
                    linewidth=1,
                    label=f"{source}/{pert}" if source == sources[0] else None,
                )
        ax.set_xlabel("perturbation level")
        ax.set_ylabel(metric)
        ax.set_title(title)
        ax.set_xlim(-0.02, 0.45)
    axes[0].legend(fontsize=7, loc="best")
    _save(fig, path)
    plt.close(fig)


def plot_window_sensitivity(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    fig, ax = plt.subplots(figsize=(8, 4.5))
    for source in sorted({r["source"] for r in rows}):
        pts = sorted([r for r in rows if r["source"] == source], key=lambda r: r["bars_per_window"])
        ax.plot(
            [r["bars_per_window"] for r in pts],
            [r["repetition_self_similarity"] for r in pts],
            marker="o",
            label=source,
        )
    ax.set_xlabel("bars per window")
    ax.set_ylabel("repetition_self_similarity")
    ax.set_title("Window-scale sensitivity")
    ax.legend(fontsize=8)
    _save(fig, path)
    plt.close(fig)


def plot_quantization(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    beat = [r for r in rows if r.get("kind") == "beat_class_bins"]
    fig, ax = plt.subplots(figsize=(8, 4.5))
    for source in sorted({r["source"] for r in beat}):
        pts = sorted([r for r in beat if r["source"] == source], key=lambda r: r["resolution"])
        ax.plot(
            [r["resolution"] for r in pts],
            [r["rhythmic_reflection_symmetry"] for r in pts],
            marker="o",
            label=source,
        )
    ax.set_xlabel("beat-class bins")
    ax.set_ylabel("rhythmic_reflection_symmetry")
    ax.set_title("Quantization sensitivity (not chosen for cleanliness)")
    ax.legend(fontsize=8)
    _save(fig, path)
    plt.close(fig)


def plot_predictors(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    fig, ax = plt.subplots(figsize=(9, 4.5))
    names = [r["predictor"] for r in rows]
    ax.bar(range(len(names)), [float(r["mean_prediction_error"]) for r in rows], color="#8b2942")
    ax.set_xticks(range(len(names)))
    ax.set_xticklabels(names, rotation=30, ha="right", fontsize=8)
    ax.set_ylabel("mean prediction error D_t")
    ax.set_title("Contextual predictors (compared separately)")
    _save(fig, path)
    plt.close(fig)


def plot_reliability(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    usable = [r for r in rows if r.get("icc") is not None]
    if not usable:
        return
    fig, ax = plt.subplots(figsize=(10, 5))
    names = [r["feature"] for r in usable]
    iccs = [float(r["icc"]) for r in usable]
    ax.barh(range(len(names)), iccs, color="#2a6f97")
    ax.set_yticks(range(len(names)))
    ax.set_yticklabels(names, fontsize=7)
    ax.axvline(0.0, color="black", linewidth=0.8)
    ax.set_xlabel("ICC(1)")
    ax.set_title("Same-song reliability (poor values are shown)")
    _save(fig, path)
    plt.close(fig)


def plot_corr_heatmap(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    keys = []
    for row in rows:
        if row["a"] not in keys:
            keys.append(row["a"])
        if row["b"] not in keys:
            keys.append(row["b"])
    # Keep the plot readable: first 12 unique keys.
    keys = keys[:12]
    idx = {k: i for i, k in enumerate(keys)}
    import numpy as np

    mat = np.full((len(keys), len(keys)), np.nan)
    for row in rows:
        if row["a"] in idx and row["b"] in idx:
            r = row.get("pearson")
            if r is None:
                continue
            i, j = idx[row["a"]], idx[row["b"]]
            mat[i, j] = mat[j, i] = float(r)
    fig, ax = plt.subplots(figsize=(8, 7))
    im = ax.imshow(mat, vmin=-1, vmax=1, cmap="coolwarm")
    ax.set_xticks(range(len(keys)))
    ax.set_yticks(range(len(keys)))
    ax.set_xticklabels(keys, rotation=55, ha="right", fontsize=7)
    ax.set_yticklabels(keys, fontsize=7)
    fig.colorbar(im, ax=ax, fraction=0.046)
    ax.set_title("Feature Pearson correlations (subset)")
    _save(fig, path)
    plt.close(fig)


def plot_boundaries(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    methods = sorted({r["method"] for r in rows if not str(r["method"]).startswith("predictor:")})
    pieces = sorted({r["piece"] for r in rows})
    fig, ax = plt.subplots(figsize=(9, 4.5))
    x = range(len(pieces))
    width = 0.18
    for i, method in enumerate(methods):
        ys = []
        for piece in pieces:
            hit = [r for r in rows if r["piece"] == piece and r["method"] == method]
            ys.append(float(hit[0]["f1"]) if hit and hit[0].get("f1") is not None else 0.0)
        ax.bar([xi + i * width for xi in x], ys, width=width, label=method)
    ax.set_xticks([xi + width * 1.5 for xi in x])
    ax.set_xticklabels(pieces, rotation=25, ha="right", fontsize=8)
    ax.set_ylabel("F1")
    ax.set_ylim(0, 1)
    ax.set_title("Boundary detection (synthetic labels)")
    ax.legend(fontsize=7)
    _save(fig, path)
    plt.close(fig)


def plot_magnitude_vs_surprise(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    fig, ax = plt.subplots(figsize=(6, 5))
    ax.scatter(
        [float(r["breaking_magnitude"]) for r in rows],
        [float(r["surprise"]) for r in rows],
        s=12,
        alpha=0.45,
    )
    ax.set_xlabel("breaking magnitude D_t")
    ax.set_ylabel("surprise U_t = -log P(obs|context)")
    ax.set_title("Magnitude vs surprise stay separate")
    _save(fig, path)
    plt.close(fig)
