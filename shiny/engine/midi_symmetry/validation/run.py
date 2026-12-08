"""Run the validation suite and write analysis/validation/*."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import Any, Sequence

from midi_symmetry.statsutil import pearson_r
from midi_symmetry.validation.boundaries import run_boundary_validation
from midi_symmetry.validation.constants import VALIDATION_SEED
from midi_symmetry.validation.io import write_csv, write_json
from midi_symmetry.validation import plots as vplots
from midi_symmetry.validation.perturb import run_perturbations
from midi_symmetry.validation.predictors import (
    evaluate_predictors,
    predictor_summaries,
    series_for_notes,
)
from midi_symmetry.validation.reliability import (
    high_vs_low_match,
    reliability_table,
    synthetic_multirealization_rows,
    try_lmd_multimidi,
)
from midi_symmetry.validation.report import write_findings
from midi_symmetry.validation.sensitivity import (
    add_drums,
    drum_polyphony_rows,
    quantization_rows,
    window_sensitivity_rows,
)
from midi_symmetry.validation.synthetic import (
    build_case,
    ordering_checks,
    score_all_cases,
)
from midi_symmetry.validation.tables import (
    aggregate_comparison,
    read_csv,
    redundancy_report,
)
from midi_symmetry.schema import SCHEMA_VERSION
from midi_symmetry.validation.redesign import (
    aggregate_diagnosis,
    context_predictor_v2_rows,
    multimidi_diagnostics,
    pitch_sequence_checks,
    pitch_sequence_validation,
    targeted_perturbations,
    transform_breaking_tables,
)
from midi_symmetry.validation.state_prototype import (
    build_state_bundle,
    write_state_artifacts,
)


def _named_fixtures() -> dict:
    names = (
        "perfect_aaaa",
        "perfect_rotation",
        "perfect_reflection",
        "exact_transposition",
        "exact_inversion",
        "exact_motif",
        "irregular",
        "regular_then_break",
        "verse_chorus",
    )
    return {name: build_case(name) for name in names}


def run_validation(
    out_dir: Path,
    *,
    songs_csv: Path | None = None,
    lmd_root: Path | None = None,
    match_scores: Path | None = None,
    seed: int = VALIDATION_SEED,
    skip_lmd: bool = False,
    n_multi_tracks: int = 36,
) -> dict[str, Any]:
    out_dir.mkdir(parents=True, exist_ok=True)
    plots_dir = out_dir / "plots"
    plots_dir.mkdir(parents=True, exist_ok=True)

    synthetic_rows = score_all_cases(include_extra=True)
    checks = ordering_checks(synthetic_rows)
    write_csv(out_dir / "synthetic_validation.csv", synthetic_rows)
    write_csv(out_dir / "synthetic_ordering.csv", checks)

    pert_rows, mono = run_perturbations(seed=seed)
    write_csv(out_dir / "perturbation_results.csv", pert_rows)
    write_csv(out_dir / "perturbation_monotonicity.csv", mono)

    fixtures = _named_fixtures()
    fixtures_with_drums = {k: add_drums(v) for k, v in fixtures.items()}

    window_rows = window_sensitivity_rows(fixtures, scales=(1, 2, 4, 8))
    write_csv(out_dir / "window_sensitivity.csv", window_rows)

    quant_rows = quantization_rows(fixtures)
    write_csv(out_dir / "quantization_sensitivity.csv", quant_rows)

    drum_rows = drum_polyphony_rows(fixtures_with_drums)
    write_csv(out_dir / "drum_polyphony_sensitivity.csv", drum_rows)

    pred_window_rows: list[dict[str, Any]] = []
    pred_summaries: list[dict[str, Any]] = []
    for name, notes in fixtures.items():
        for axis in ("pitch", "rhythm"):
            series = series_for_notes(notes, n_windows=8, axis=axis)
            evaluated = evaluate_predictors(series)
            for row in evaluated:
                row["source"] = name
                row["axis"] = axis
            pred_window_rows.extend(evaluated)
            for summary in predictor_summaries(evaluated):
                summary["source"] = name
                summary["axis"] = axis
                pred_summaries.append(summary)
    # Collapse summaries across pieces for the comparison table.
    collapsed: dict[str, list[dict[str, Any]]] = {}
    for row in pred_summaries:
        collapsed.setdefault(row["predictor"], []).append(row)

    def _avg(items: list[dict[str, Any]], key: str) -> float:
        vals = [float(i[key]) for i in items if i.get(key) is not None]
        return sum(vals) / len(vals) if vals else 0.0

    predictor_comparison = []
    for name, items in collapsed.items():
        predictor_comparison.append(
            {
                "predictor": name,
                "n_series": len(items),
                "mean_prediction_error": _avg(items, "mean_prediction_error"),
                "max_prediction_error": max(float(i["max_prediction_error"]) for i in items),
                "mean_contextual_breaking": _avg(items, "mean_contextual_breaking"),
                "max_contextual_breaking": max(float(i["max_contextual_breaking"]) for i in items),
                "mean_surprise": _avg(items, "mean_surprise"),
                "max_surprise": max(float(i["max_surprise"]) for i in items),
                "mean_breaking_magnitude": _avg(items, "mean_breaking_magnitude"),
                "mean_predictor_confidence": _avg(items, "mean_predictor_confidence"),
                "mean_predictor_breaking": _avg(items, "mean_predictor_breaking"),
                "role": items[0].get("role"),
                "pattern_type": items[0].get("pattern_type"),
            }
        )
    write_csv(out_dir / "contextual_predictor_comparison.csv", predictor_comparison)
    write_csv(out_dir / "contextual_predictor_windows.csv", pred_window_rows)

    mag = [float(r["breaking_magnitude"]) for r in pred_window_rows]
    sur = [float(r["surprise"]) for r in pred_window_rows]
    mag_r = pearson_r(mag, sur)

    boundary_rows = run_boundary_validation(n_windows=8, seed=seed)
    write_csv(out_dir / "boundary_detection.csv", boundary_rows)

    # Reliability: synthetic realizations always; LMD if reachable.
    syn_rel = synthetic_multirealization_rows(seed=seed)
    lmd_rel: list[dict[str, Any]] = []
    rel_meta: dict[str, Any] = {"note": "LMD skipped"}
    if not skip_lmd:
        lmd_rel, rel_meta = try_lmd_multimidi(
            lmd_root=lmd_root,
            match_scores_path=match_scores,
            dest=out_dir / "lmd_multimidi_cache",
            n_tracks=n_multi_tracks,
            seed=seed,
        )
    all_rel = []
    for row in syn_rel:
        row = dict(row)
        row["corpus"] = "synthetic_noise"
        all_rel.append(row)
    for row in lmd_rel:
        row = dict(row)
        row["corpus"] = "lmd_matched"
        all_rel.append(row)
    write_csv(out_dir / "multimidi_scores.csv", all_rel)

    rel_synth = reliability_table(syn_rel)
    for row in rel_synth:
        row["corpus"] = "synthetic_noise"
    rel_lmd = reliability_table(lmd_rel) if lmd_rel else []
    for row in rel_lmd:
        row["corpus"] = "lmd_matched"
    # Prefer LMD in the headline table when present; keep both.
    rel_rows = (rel_lmd or rel_synth) + ([] if not rel_lmd else rel_synth)
    write_csv(out_dir / "multimidi_reliability.csv", rel_rows)

    match_split = {}
    if lmd_rel:
        match_split = high_vs_low_match(lmd_rel, feature="overall_rhythmic_symmetry")
        write_json(out_dir / "match_score_reliability.json", match_split)

    songs_path = songs_csv or Path("analysis/features/songs.csv")
    corr_rows: list[dict[str, Any]] = []
    clusters: list[dict[str, Any]] = []
    pca: dict[str, Any] = {}
    agg_rows: list[dict[str, Any]] = []
    if songs_path.is_file():
        songs = read_csv(songs_path)
        corr_rows, clusters, pca = redundancy_report(songs)
        write_csv(out_dir / "feature_correlations.csv", corr_rows)
        write_csv(out_dir / "feature_clustering.csv", clusters)
        write_json(out_dir / "feature_pca.json", {k: v for k, v in pca.items() if k != "pc_scores"})
        icc_map = {r["feature"]: r.get("icc") for r in (rel_lmd or rel_synth)}
        agg_rows = aggregate_comparison(songs, icc_map)
        diag_rows = aggregate_diagnosis(songs, icc_map)
        write_csv(out_dir / "aggregate_comparison.csv", agg_rows + diag_rows)
    else:
        write_csv(out_dir / "feature_correlations.csv", [])
        songs = []
        icc_map = {}
        diag_rows = []

    # Reliability summary across corpora + redundancy class.
    summary = []
    headline = rel_lmd or rel_synth
    for row in headline:
        feat = row["feature"]
        partners = [
            c
            for c in corr_rows
            if feat in (c.get("a"), c.get("b")) and c.get("a") != c.get("b") and not c.get("algebraic_identity")
        ]
        classes = [c.get("class") for c in partners]
        if "nearly_redundant" in classes:
            red = "nearly_redundant"
        elif "overlapping" in classes:
            red = "overlapping"
        else:
            red = "distinct"
        icc = row.get("icc")
        stability = "unknown"
        if icc is not None:
            stability = "stable" if float(icc) >= 0.7 else "unstable" if float(icc) < 0.4 else "mixed"
        summary.append(
            {
                "feature": feat,
                "icc": icc,
                "within_var": row.get("within_var"),
                "between_var": row.get("between_var"),
                "between_over_within_absdiff": row.get("between_over_within_absdiff"),
                "rank_stability": row.get("rank_stability"),
                "median_abs_diff_same_song": row.get("median_abs_diff_same_song"),
                "redundancy_class": red,
                "stability": stability,
                "corpus": row.get("corpus"),
            }
        )
    write_csv(out_dir / "feature_reliability_summary.csv", summary)

    # --- Measurement redesign (schema 0.8) ---
    pitch_seq_rows = pitch_sequence_validation(seed=seed)
    pitch_seq_checks = pitch_sequence_checks(pitch_seq_rows)
    write_csv(out_dir / "pitch_sequence_validation.csv", pitch_seq_rows + [{"name": "__check__", **c} for c in pitch_seq_checks])

    targeted = targeted_perturbations(seed=seed)
    write_csv(out_dir / "targeted_perturbations.csv", targeted)

    tb_long, tb_sum, transitions = transform_breaking_tables(fixtures)
    write_csv(out_dir / "transformation_breaking.csv", tb_sum)
    write_csv(out_dir / "transformation_breaking_windows.csv", tb_long)
    write_csv(out_dir / "symmetry_transition_examples.csv", transitions)

    v2_ctx = context_predictor_v2_rows(fixtures)
    write_csv(out_dir / "context_predictor_v2.csv", v2_ctx)

    infl, strat, pairs = ([], [], [])
    if lmd_rel:
        infl, strat, pairs = multimidi_diagnostics(lmd_rel)
    write_csv(out_dir / "multimidi_diagnostics.csv", infl)
    write_csv(out_dir / "multimidi_strata.csv", strat)
    write_csv(out_dir / "multimidi_pairs.csv", pairs)

    # Plots
    vplots.plot_synthetic_bars(synthetic_rows, plots_dir / "synthetic_scores.png")
    vplots.plot_perturbation(pert_rows, plots_dir / "perturbation_trends.png")
    vplots.plot_window_sensitivity(window_rows, plots_dir / "window_sensitivity.png")
    vplots.plot_quantization(quant_rows, plots_dir / "quantization_sensitivity.png")
    vplots.plot_predictors(predictor_comparison, plots_dir / "predictor_errors.png")
    vplots.plot_reliability(headline, plots_dir / "reliability_icc.png")
    if corr_rows:
        vplots.plot_corr_heatmap(corr_rows, plots_dir / "feature_correlations.png")
    vplots.plot_boundaries(boundary_rows, plots_dir / "boundary_f1.png")
    # Magnitude vs surprise: one series to keep the scatter readable.
    sample_ms = [r for r in pred_window_rows if r.get("predictor") == "mean_of_priors"]
    vplots.plot_magnitude_vs_surprise(sample_ms, plots_dir / "magnitude_vs_surprise.png")
    vplots.plot_pitch_sequence(pitch_seq_rows, plots_dir / "pitch_sequence.png")
    vplots.plot_targeted_perturbations(targeted, plots_dir / "targeted_perturbations.png")
    vplots.plot_transform_breaking(tb_sum, plots_dir / "transformation_breaking.png")

    # --- Symmetry-state prototype (final viability pass) ---
    # skip_lmd: synthetics only. Do not quietly re-score the on-disk LMD cache.
    state_bundle = build_state_bundle(lmd_rows=lmd_rel, n_windows=8, n_real=3, run_conditional=bool(lmd_rel))
    write_state_artifacts(out_dir, state_bundle, plots_dir=plots_dir)

    bundle = {
        "seed": seed,
        "synthetic_rows": synthetic_rows,
        "ordering_checks": checks,
        "monotonicity": mono,
        "reliability": headline,
        "reliability_synth": rel_synth,
        "reliability_meta": rel_meta,
        "window_rows": window_rows,
        "quant_rows": quant_rows,
        "drum_rows": drum_rows,
        "predictor_summary": predictor_comparison,
        "boundary_rows": boundary_rows,
        "corr_rows": corr_rows,
        "aggregate_rows": agg_rows,
        "match_split": match_split,
        "magnitude_surprise_r": mag_r,
        "pca": pca,
        "pitch_seq_rows": pitch_seq_rows,
        "pitch_seq_checks": pitch_seq_checks,
        "targeted": targeted,
        "transform_summary": tb_sum,
        "transitions": transitions,
        "aggregate_diag": diag_rows,
        "multimidi_influence": infl,
        "multimidi_strata": strat,
        "schema_version": SCHEMA_VERSION,
        "v2_ctx": v2_ctx,
        "boundary_v2_note": "includes pitch_distribution_change and predictor_ownC:*",
        "state_checks": state_bundle["state_checks"],
        "state_summaries": state_bundle["state_summaries"],
        "periodicity_rows": state_bundle["periodicity_analysis"],
        "state_generic_rows": state_bundle["state_vs_generic_change"],
        "state_multimidi": state_bundle["conditional_multimidi_reliability"],
        "state_transitions": state_bundle["symmetry_transitions"],
        "state_n_real": state_bundle["n_real_timelines"],
        "state_n_lmd": state_bundle["n_lmd_rows"],
        "state_real_ids": [
            str(rows[0].get("song_id"))
            for rows in state_bundle.get("real_timelines") or []
            if rows and rows[0].get("song_id")
        ],
    }
    write_findings(out_dir / "VALIDATION_FINDINGS.md", bundle)
    write_json(
        out_dir / "run_meta.json",
        {
            "seed": seed,
            "ordering_passed": sum(1 for c in checks if c["passed"]),
            "ordering_total": len(checks),
            "n_perturbation_rows": len(pert_rows),
            "reliability": rel_meta,
            "magnitude_surprise_r": mag_r,
            "schema_version": SCHEMA_VERSION,
            "songs_csv": str(songs_path),
        },
    )
    return bundle


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="midi-symmetry validate",
        description=(
            "Validity suite for current symmetry / symmetry-breaking measurements. "
            "Does not change production feature definitions."
        ),
    )
    parser.add_argument("--out-dir", type=Path, default=Path("analysis/validation"))
    parser.add_argument("--songs", type=Path, default=Path("analysis/features/songs.csv"))
    parser.add_argument("--lmd-root", type=Path)
    parser.add_argument("--match-scores", type=Path)
    parser.add_argument("--seed", type=int, default=VALIDATION_SEED)
    parser.add_argument("--skip-lmd", action="store_true", help="skip LMD multi-MIDI (synthetic reliability only)")
    parser.add_argument("--n-multi-tracks", type=int, default=36)
    return parser


def run_cli(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)
    try:
        bundle = run_validation(
            args.out_dir,
            songs_csv=args.songs,
            lmd_root=args.lmd_root,
            match_scores=args.match_scores,
            seed=args.seed,
            skip_lmd=args.skip_lmd,
            n_multi_tracks=args.n_multi_tracks,
        )
    except FileNotFoundError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    checks = bundle.get("ordering_checks") or []
    passed = sum(1 for c in checks if c["passed"])
    print(f"wrote {args.out_dir}  ordering {passed}/{len(checks)}  seed={args.seed}")
    return 0
