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
    methods = sorted(
        {
            r["method"]
            for r in rows
            if not str(r["method"]).startswith("predictor")
        }
    )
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


def plot_pitch_sequence(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    scores = [r for r in rows if r.get("row_type") == "score" or r.get("name") not in (None, "__check__")]
    scores = [r for r in scores if r.get("melodic_transposition_symmetry") is not None and r.get("name") != "__check__"]
    if not scores:
        return
    names = [r["name"] for r in scores]
    fig, ax = plt.subplots(figsize=(9, 4.5))
    x = range(len(names))
    w = 0.35
    ax.bar(
        [i - w / 2 for i in x],
        [float(r["melodic_transposition_symmetry"]) for r in scores],
        width=w,
        label="melodic transposition (sequential)",
        color="#1d3557",
    )
    ax.bar(
        [i + w / 2 for i in x],
        [float(r.get("pitch_class_transposition_distribution_similarity") or 0) for r in scores],
        width=w,
        label="PC transposition (distributional)",
        color="#e07a5f",
    )
    ax.set_xticks(list(x))
    ax.set_xticklabels(names, rotation=30, ha="right", fontsize=8)
    ax.set_ylim(0, 1.05)
    ax.set_ylabel("score")
    ax.set_title("Sequential vs distributional pitch (order matters)")
    ax.legend(fontsize=8)
    _save(fig, path)
    plt.close(fig)


def plot_targeted_perturbations(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    if not rows:
        return
    fig, ax = plt.subplots(figsize=(8, 4.5))
    names = [r["target_g"] for r in rows]
    deltas = [float(r.get("target_delta") or 0) for r in rows]
    colors = ["#2a9d8f" if d >= 0 else "#c1121f" for d in deltas]
    ax.bar(range(len(names)), deltas, color=colors)
    ax.axhline(0.0, color="black", linewidth=0.8)
    ax.set_xticks(range(len(names)))
    ax.set_xticklabels(names)
    ax.set_ylabel("Δ target S_g")
    ax.set_title("Targeted perturbations (negative = target destroyed)")
    _save(fig, path)
    plt.close(fig)


def plot_transform_breaking(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None:
        return
    if not rows:
        return
    groups = []
    for row in rows:
        if row.get("group") not in groups:
            groups.append(row["group"])
    fig, ax = plt.subplots(figsize=(8, 4.5))
    x = range(len(groups))
    w = 0.25
    mean_c = []
    mean_d = []
    mean_b = []
    for g in groups:
        items = [r for r in rows if r.get("group") == g]
        n = max(len(items), 1)
        mean_c.append(sum(float(r.get("mean_C") or 0) for r in items) / n)
        mean_d.append(sum(float(r.get("mean_D") or 0) for r in items) / n)
        mean_b.append(sum(float(r.get("mean_B") or 0) for r in items) / n)
    ax.bar([i - w for i in x], mean_c, width=w, label="mean C_g", color="#457b9d")
    ax.bar(list(x), mean_d, width=w, label="mean D_g", color="#e9c46a")
    ax.bar([i + w for i in x], mean_b, width=w, label="mean B_g=C·D", color="#e76f51")
    ax.set_xticks(list(x))
    ax.set_xticklabels(groups)
    ax.set_ylim(0, 1.05)
    ax.set_title("Transformation-specific breaking (C and D stay separate)")
    ax.legend(fontsize=8)
    _save(fig, path)
    plt.close(fig)


def plot_state_components(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None or not rows:
        return
    by_src: dict[str, list[dict[str, Any]]] = {}
    for row in rows:
        by_src.setdefault(str(row.get("source") or row.get("song_id") or ""), []).append(row)
    names = [n for n in by_src if n and not str(n).startswith("TR")][:6]
    if not names:
        names = list(by_src)[:6]
    fig, axes = plt.subplots(len(names), 1, figsize=(10, 2.2 * max(len(names), 1)), sharex=False)
    if len(names) == 1:
        axes = [axes]
    keys = (
        ("S_repetition", "#1d3557"),
        ("S_transposition", "#e07a5f"),
        ("S_inversion", "#2a9d8f"),
        ("S_rotation", "#457b9d"),
        ("S_reflection", "#e9c46a"),
    )
    for ax, name in zip(axes, names):
        items = sorted(by_src[name], key=lambda r: int(r.get("window_index") or 0))
        xs = [int(r["window_index"]) for r in items]
        for key, color in keys:
            ax.plot(xs, [float(r.get(key) or 0) for r in items], marker="o", linewidth=1.2, label=key[2:], color=color)
        ax.set_ylim(-0.05, 1.05)
        ax.set_ylabel(name[:22])
        ax.set_yticks([0, 0.7, 1])
        ax.axhline(0.70, color="gray", linewidth=0.6, linestyle="--")
    axes[0].set_title("Local S_t components (dashed = ACTIVE_MIN)")
    axes[0].legend(fontsize=7, ncol=5, loc="upper right")
    axes[-1].set_xlabel("window")
    _save(fig, path)
    plt.close(fig)


def plot_transition_types(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None or not rows:
        return
    order = ["preservation", "weakening", "breaking", "transform", "new_established", "unestablished"]
    counts = {k: 0 for k in order}
    for row in rows:
        key = str(row.get("transition_type") or "")
        if key in counts:
            counts[key] += 1
        else:
            counts[key] = 1
    labels = [k for k in order if counts.get(k)]
    fig, ax = plt.subplots(figsize=(8, 4))
    ax.bar(range(len(labels)), [counts[k] for k in labels], color="#3c6e71")
    ax.set_xticks(range(len(labels)))
    ax.set_xticklabels(labels, rotation=20, ha="right")
    ax.set_ylabel("n windows")
    ax.set_title("Typed transitions (not lumped as generic change)")
    _save(fig, path)
    plt.close(fig)


def plot_periodicity(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None or not rows:
        return
    pitch = [r for r in rows if r.get("axis") == "pitch" and r.get("n_windows") == 8]
    if not pitch:
        pitch = list(rows)
    fig, ax = plt.subplots(figsize=(8, 4.5))
    names = [str(r.get("source")) for r in pitch]
    extras = [float(r.get("mean_extra_vs_previous") or 0) for r in pitch]
    colors = ["#2a9d8f" if x > 0.02 else "#c1121f" for x in extras]
    ax.bar(range(len(names)), extras, color=colors)
    ax.axhline(0.0, color="black", linewidth=0.8)
    ax.set_xticks(range(len(names)))
    ax.set_xticklabels(names, rotation=30, ha="right", fontsize=8)
    ax.set_ylabel("mean extra vs previous-window")
    ax.set_title("periodicity_lag extra information (K=8, pitch)")
    _save(fig, path)
    plt.close(fig)


def plot_example_timeline(rows: Sequence[dict[str, Any]], path: Path) -> None:
    plt = _plt()
    if plt is None or not rows:
        return
    xs = [int(r["window_index"]) for r in rows]
    fig, axes = plt.subplots(2, 1, figsize=(9, 5.5), sharex=True)
    for key, color in (
        ("S_repetition", "#1d3557"),
        ("S_transposition", "#e07a5f"),
        ("S_inversion", "#2a9d8f"),
        ("S_rotation", "#457b9d"),
        ("S_reflection", "#e9c46a"),
    ):
        axes[0].plot(xs, [float(r.get(key) or 0) for r in rows], marker="o", linewidth=1.2, label=key[2:], color=color)
    axes[0].axhline(0.70, color="gray", linewidth=0.6, linestyle="--")
    axes[0].set_ylim(-0.05, 1.05)
    axes[0].set_ylabel("S_g")
    axes[0].legend(fontsize=7, ncol=5, loc="upper right")
    axes[0].set_title(str(rows[0].get("song_id") or "timeline"))
    bvals = [float(r.get("B_max") or 0) for r in rows]
    axes[1].bar(xs, bvals, color="#e76f51")
    axes[1].set_ylabel("B_max")
    axes[1].set_xlabel("window")
    axes[1].set_ylim(0, 1.05)
    for r in rows:
        lab = str(r.get("transition") or "")
        if lab and lab not in {"preservation", "unestablished"}:
            axes[1].text(
                int(r["window_index"]),
                min(0.98, float(r.get("B_max") or 0) + 0.04),
                lab[:3],
                ha="center",
                fontsize=7,
            )
    _save(fig, path)
    plt.close(fig)

