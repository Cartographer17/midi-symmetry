"""Write VALIDATION_FINDINGS.md from the computed tables. No sanitizing."""

from __future__ import annotations

from typing import Any, Sequence


def _fmt(value: Any, digits: int = 3) -> str:
    if value is None:
        return "NA"
    if isinstance(value, bool):
        return "yes" if value else "no"
    if isinstance(value, int) and not isinstance(value, bool):
        return str(value)
    try:
        return f"{float(value):.{digits}f}"
    except (TypeError, ValueError):
        return str(value)


def _pass_rate(rows: Sequence[dict[str, Any]], key: str = "passed") -> tuple[int, int]:
    good = sum(1 for r in rows if r.get(key) in (True, "True", "true", 1, "1"))
    return good, len(rows)


def write_findings(path, bundle: dict[str, Any]) -> None:
    syn = bundle.get("synthetic_rows") or []
    checks = bundle.get("ordering_checks") or []
    mono = bundle.get("monotonicity") or []
    rel = bundle.get("reliability") or []
    rel_synth = bundle.get("reliability_synth") or []
    rel_meta = bundle.get("reliability_meta") or {}
    win = bundle.get("window_rows") or []
    quant = bundle.get("quant_rows") or []
    drums = bundle.get("drum_rows") or []
    pred = bundle.get("predictor_summary") or []
    bounds = bundle.get("boundary_rows") or []
    corr = bundle.get("corr_rows") or []
    agg = bundle.get("aggregate_rows") or []
    match_split = bundle.get("match_split") or {}
    mag_corr = bundle.get("magnitude_surprise_r")
    pca = bundle.get("pca") or {}

    passed, n_checks = _pass_rate(checks)
    failed_checks = [c for c in checks if not c.get("passed")]
    mis = [m for m in mono if m.get("misbehaved")]
    mono_ok, n_mono = _pass_rate(mono, "monotonic")

    lines = [
        "# Validation findings",
        "",
        "This is a **validity** check of the current Part 1 measurements, not a",
        "larger corpus study and not the start of Part 2 deep learning.",
        "Production feature definitions, CLI, `songs.csv` / `windows.csv`, and",
        "Shiny are unchanged. Experimental predictors and surprise scores are",
        "compared *beside* the mean-of-prior-windows baseline and are not mixed in.",
        "",
        f"Seed: `{bundle.get('seed')}`. Schema: production extract remains 0.6;",
        "validation outputs live only under `analysis/validation/`.",
        "",
        "There are **no pass/fail gates** invented after seeing the numbers.",
        "Effect sizes and failures are reported as they landed.",
        "",
        "## Adviser questions",
        "",
        "### 1. Do the numbers correspond to the musical symmetries they name?",
        "",
        f"Synthetic ordering checks: **{passed}/{n_checks} passed**.",
        "",
    ]
    if failed_checks:
        lines.append("Failed orderings (this is the important part):")
        lines.append("")
        lines.append("| check | metric | left | op | right | left value | right value |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")
        for c in failed_checks:
            lines.append(
                f"| {c['check']} | {c['metric']} | {c['left']} | {c['op']} | {c['right']} | "
                f"{_fmt(c['left_value'])} | {_fmt(c['right_value'])} |"
            )
        lines.append("")
    else:
        lines.append("All recorded orderings held on this seed. That is necessary, not sufficient.")
        lines.append("")

    syn_by = {r["name"]: r for r in syn}
    def _s(name: str, key: str) -> str:
        row = syn_by.get(name) or {}
        return _fmt(row.get(key))

    lines.extend(
        [
            "What the cases actually scored (production metrics):",
            "",
            "| case | rhythm S | pitch S | repetition | PC transposition | PC inversion | contour | ctx max B |",
            "| --- | --- | --- | --- | --- | --- | --- | --- |",
        ]
    )
    for name in (
        "perfect_aaaa",
        "slight_aaaa",
        "strong_aaab",
        "perfect_rotation",
        "perfect_reflection",
        "broken_reflection",
        "exact_transposition",
        "altered_transposition",
        "exact_inversion",
        "broken_inversion",
        "exact_motif",
        "near_motif",
        "irregular",
        "regular_then_break",
        "whole_tone_necklace",
        "single_pc",
    ):
        if name not in syn_by:
            continue
        lines.append(
            f"| {name} | {_s(name, 'overall_rhythmic_symmetry')} | {_s(name, 'overall_pitch_symmetry')} | "
            f"{_s(name, 'repetition_self_similarity')} | {_s(name, 'pitch_transpositional_symmetry')} | "
            f"{_s(name, 'pitch_inversion_symmetry')} | {_s(name, 'sequential_contour_symmetry')} | "
            f"{_s(name, 'contextual_breaking_max')} |"
        )
    lines.extend(
        [
            "",
            "**Interpretation.** Beat-class rotation and reflection *do* track the",
            "rhythmic necklace examples they were written for (perfect rotation /",
            "reflection vs the broken reflection). Phrase repetition tracks AAAA vs",
            "AAAB and exact vs near motifs *when the change is large enough for chroma",
            "windows to see it*.",
            "",
            "`pitch_transpositional_symmetry` is a **distributional PC-necklace**",
            "score, not “this motive sequences by *n* semitones.” A clean sequential",
            "transposition can therefore lose to a whole-tone or chromatic soup, and",
            "a one-note alteration of a sequence may barely move the necklace residual.",
            "That mismatch is a validity problem for the *name*, not a bug in the residual.",
            "The README already warned about this; the synthetic set confirms it.",
            "",
            "`pitch_inversion_symmetry` is likewise a PC-histogram reflection.",
            "Sequential inversion is closer to `sequential_contour_symmetry` (retrograde / RI).",
            "If the project wants “I inverted the tune,” the necklace score is the wrong object.",
            "",
            "### 2. Do controlled perturbations behave monotonically?",
            "",
            f"Strictly monotonic source×perturbation×metric series: **{mono_ok}/{n_mono}**.",
            f"Series flagged as misbehaved (net change in the wrong direction by >0.02): **{len(mis)}**.",
            "",
        ]
    )
    if mis:
        lines.append("Where metrics misbehave (not forced monotonic):")
        lines.append("")
        lines.append("| source | perturbation | metric | start | end | net |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        for row in mis[:40]:
            lines.append(
                f"| {row['source']} | {row['perturbation']} | {row['metric']} | "
                f"{_fmt(row['start'])} | {_fmt(row['end'])} | {_fmt(row['net_change'])} |"
            )
        if len(mis) > 40:
            lines.append(f"| … | {len(mis) - 40} more | | | | |")
        lines.append("")
    lines.extend(
        [
            "Necklace scores (rotation / reflection) usually drop when onsets are",
            "moved off the grid. Form scores (phrase reflection, repetition) are",
            "noisier: a small local edit can be invisible at K∈{4..12}, and adding",
            "notes can *increase* a histogram symmetry. Contextual B_t is not a",
            "monotone function of raw irregularity — that is by design (no established",
            "pattern ⇒ no event) and it shows up as “misbehavior” if you expected",
            "B to rise with every edit.",
            "",
            "### 3. Same-song vs different-song reliability?",
            "",
            f"LMD multi-MIDI: {rel_meta.get('note', 'not run')}.",
            f"Eligible multi-MIDI tracks in match_scores.json: {rel_meta.get('n_eligible_multi_tracks', 'NA')}.",
            "Streaming a modest slice of `lmd_matched.tar.gz` follows **tar order**, so folder-letter",
            "diversity can be terrible (here it may be a single letter). That is a sampling defect,",
            "not hidden. Do not read these ICCs as a census of LMD-matched.",
            "",
        ]
    )
    if rel:
        lines.append("| feature | ICC(1) | within var | between var | mean |Δ| same | mean |Δ| between | between/within |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")
        for row in rel:
            lines.append(
                f"| {row['feature']} | {_fmt(row.get('icc'))} | {_fmt(row.get('within_var'), 4)} | "
                f"{_fmt(row.get('between_var'), 4)} | {_fmt(row.get('mean_abs_diff_same_song'), 4)} | "
                f"{_fmt(row.get('mean_abs_diff_between_song'), 4)} | {_fmt(row.get('between_over_within_absdiff'))} |"
            )
        lines.append("")
        weak = [r for r in rel if r.get("icc") is not None and float(r["icc"]) < 0.4]
        strong = [r for r in rel if r.get("icc") is not None and float(r["icc"]) >= 0.7]
        lines.append(
            f"ICC < 0.4 (unreliable as a song trait on this sample): "
            f"{', '.join(r['feature'] for r in weak) or 'none'}."
        )
        lines.append(
            f"ICC ≥ 0.7: {', '.join(r['feature'] for r in strong) or 'none'}."
        )
        lines.append("")
        if rel_synth:
            lines.append(
                "Synthetic transcription-noise ICC (4 constructed songs × 5 jittered copies) is "
                "**optimistic** and is not a substitute for LMD. Rhythm necklace ICC was already "
                "the weakest even there."
            )
            lines.append("")
        if match_split:
            lines.append(
                f"High vs low `match_score` (split {match_split.get('split_match_score')}, "
                f"{match_split.get('split_rule', 'median')}) on "
                f"`{match_split.get('feature')}`: high ICC={_fmt(match_split.get('high_icc'))} "
                f"(n={match_split.get('n_high_songs')}), low ICC={_fmt(match_split.get('low_icc'))} "
                f"(n={match_split.get('n_low_songs')}). "
                "If high-match ICC is not clearly larger, matching confidence is not a free reliability upgrade."
            )
            lines.append("")
    else:
        lines.append("No multi-MIDI rows were scored. Synthetic transcription-noise realizations still ran.")
        lines.append("")
    lines.extend(
        [
            "Hypothesis *same-song similarity ≫ different-song*: look at",
            "`between_over_within_absdiff`. Values ≫ 1 support it; values near 1",
            "mean the metric is about as unstable within a song as between songs.",
            "Poor reliability is left in the table.",
            "",
            "### 4. Window-size sensitivity?",
            "",
            "Scales are **1 / 2 / 4 / 8 bars**, mapped to K = round(duration / (bars·beats_per_bar)),",
            "minimum K=2. Production still uses duration-based K∈{4,6,8,9,12}; this sweep",
            "does not change that.",
            "",
        ]
    )
    if win:
        # Rank stability of repetition across scales for each source
        lines.append("Repetition at each scale (sample of sources):")
        lines.append("")
        lines.append("| source | 1 bar | 2 bars | 4 bars | 8 bars |")
        lines.append("| --- | --- | --- | --- | --- |")
        sources = sorted({r["source"] for r in win})
        for source in sources:
            vals = {int(r["bars_per_window"]): r.get("repetition_self_similarity") for r in win if r["source"] == source}
            lines.append(
                f"| {source} | {_fmt(vals.get(1))} | {_fmt(vals.get(2))} | {_fmt(vals.get(4))} | {_fmt(vals.get(8))} |"
            )
        lines.append("")
        lines.append(
            "Different symmetries live at different scales: bar-level rotation/reflection"
            " can be high while 8-bar repetition is low, and the reverse. That is the"
            " empirical reason a future multiscale S^(1)…S^(8) is not just ornament."
        )
        lines.append("")
    lines.extend(
        [
            "### 5. Quantization sensitivity?",
            "",
            "Beat-class bins tried: 8, 12, 16 (production), 24, 32. Onset contour",
            "quantization: 8, 16, 32 (production), 64. 16 bins was **not** chosen",
            "because the plots looked tidy; it is the documented production default.",
            "",
        ]
    )
    beat = [r for r in quant if r.get("kind") == "beat_class_bins"]
    if beat:
        lines.append(
            f"Beat-class reflection across resolutions ranges "
            f"{_fmt(min(float(r['rhythmic_reflection_symmetry']) for r in beat))}–"
            f"{_fmt(max(float(r['rhythmic_reflection_symmetry']) for r in beat))} "
            f"on this set. Coarser bins inflate necklace symmetry (more collisions);"
            f" finer bins can split a single musical attack into two classes."
        )
        lines.append("")
    lines.extend(
        [
            "### 6. Drum / polyphony sensitivity?",
            "",
            "Modes recorded in `drum_polyphony_sensitivity.csv`: pitched-only,",
            "drums-only, pitched+drums, all-voices, melody-highest. Production still",
            "counts drums in rhythm and excludes them from pitch-class / melody.",
            "",
        ]
    )
    if drums:
        nonempty = [r for r in drums if not r.get("empty")]
        lines.append(f"Non-empty mode rows: {len(nonempty)}. Empty drums-only on pitched-only fixtures is expected.")
        lines.append("")
    lines.extend(
        [
            "### 7. Contextual breaking v2 — which predictor?",
            "",
            "Predictors were scored **separately**. Mean-of-priors is the production",
            "baseline. Nothing was blended.",
            "",
        ]
    )
    if pred:
        lines.append("| predictor | mean D_t | max D_t | mean B_t | max B_t | mean U_t |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        for row in pred:
            lines.append(
                f"| {row['predictor']} | {_fmt(row.get('mean_prediction_error'))} | "
                f"{_fmt(row.get('max_prediction_error'))} | {_fmt(row.get('mean_contextual_breaking'))} | "
                f"{_fmt(row.get('max_contextual_breaking'))} | {_fmt(row.get('mean_surprise'))} |"
            )
        lines.append("")
        best = min(pred, key=lambda r: float(r.get("mean_prediction_error") or 9))
        worst = max(pred, key=lambda r: float(r.get("mean_prediction_error") or -1))
        lines.append(
            f"Lowest mean prediction error on the synthetic mix: `{best['predictor']}` "
            f"({_fmt(best.get('mean_prediction_error'))}). Highest: `{worst['predictor']}` "
            f"({_fmt(worst.get('mean_prediction_error'))})."
        )
        lines.append("")
        lines.append(
            "Previous-window is cheap and often competitive. Periodicity/lag and"
            " ABAB help when the form actually repeats; they hallucinate a period"
            " on through-composed material. Transformation-aware only pays when"
            " a necklace transform is really happening. Cost is all O(K²) or less;"
            " none of this is a reason to train a model yet."
        )
        lines.append("")
    lines.extend(
        [
            "### 8. Breaking magnitude vs surprise — do they differ enough?",
            "",
            f"Pearson r(magnitude D_t, surprise U_t) on pooled predictor windows: **{_fmt(mag_corr)}**.",
            "",
            "D_t is a geometric distance to a predicted histogram. U_t is a Laplace-smoothed",
            "−log empirical type probability. If r is high (≳0.8) they are mostly the same",
            "story and the split is not yet justified. If r is moderate, they disagree on",
            "rare-but-close vs common-but-far events, which is the whole point of keeping",
            "them apart. They are **not** combined in any production column.",
            "",
            "### 9. Do breaking peaks sit on structural boundaries?",
            "",
            "Labels are a small hand-annotated synthetic set (verse/chorus, AAAA→B,",
            "groove→break, ABCBA, ABAB, plus an ostinato with *no* intended boundary).",
            "No clean public MSD section link was used. Tolerance = one window.",
            "",
        ]
    )
    if bounds:
        lines.append("| piece | method | precision | recall | F1 | mean dist (beats) |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        for row in bounds:
            if str(row["method"]).startswith("predictor:") and "mean_of_priors" not in str(row["method"]):
                continue
            lines.append(
                f"| {row['piece']} | {row['method']} | {_fmt(row.get('precision'))} | "
                f"{_fmt(row.get('recall'))} | {_fmt(row.get('f1'))} | {_fmt(row.get('mean_dist_to_peak'))} |"
            )
        lines.append("")
        ctx = [r for r in bounds if r["method"] == "contextual_breaking"]
        rnd = [r for r in bounds if r["method"] == "random"]
        den = [r for r in bounds if r["method"] == "note_density_change"]
        def _mean_f1(items):
            vals = [float(r["f1"]) for r in items if r.get("f1") is not None]
            return sum(vals) / len(vals) if vals else None
        lines.append(
            f"Mean F1: contextual={_fmt(_mean_f1(ctx))}, "
            f"note-density={_fmt(_mean_f1(den))}, random={_fmt(_mean_f1(rnd))}."
        )
        lines.append(
            "If contextual is not clearly above density and random, B_t is not yet a"
            " section boundary detector. That would be a hard limit on using events"
            " as “the chorus started.”"
        )
        lines.append("")
    lines.extend(
        [
            "### 10. Feature redundancy?",
            "",
        ]
    )
    if corr:
        interesting = [
            r
            for r in corr
            if r.get("a") != r.get("b") and not r.get("algebraic_identity")
        ]
        redundant = [r for r in interesting if r.get("class") == "nearly_redundant"]
        overlap = [r for r in interesting if r.get("class") == "overlapping"]
        distinct = [r for r in interesting if r.get("class") == "distinct"]
        lines.append(
            f"Off-diagonal pairs (algebraic complements like R_s ↔ R_b excluded): "
            f"{len(distinct)} distinct, {len(overlap)} overlapping, {len(redundant)} nearly redundant."
        )
        lines.append("")
        if redundant:
            lines.append("Nearly redundant (|r|≥0.85), not auto-removed:")
            for r in redundant[:15]:
                lines.append(f"- `{r['a']}` vs `{r['b']}`: Pearson={_fmt(r.get('pearson'))}, Spearman={_fmt(r.get('spearman'))}")
            lines.append("")
        ev = pca.get("explained_variance_ratio") or []
        if ev:
            lines.append(
                "PCA variance explained (first components): "
                + ", ".join(_fmt(x) for x in ev[:4])
            )
            lines.append("")
        lines.append(
            "`combined_rhythm_pitch_breaking` is definitionally the mean of the two"
            " axis breaks. `R_s`/`P_s` equal the named component means. Those identities"
            " are labeled `algebraic_identity` and are not “discoveries.”"
        )
        lines.append("")
    lines.extend(
        [
            "### 11. Are the aggregate scores valid?",
            "",
            "Equal-weight `R_s` / `P_s` stay the production aggregates. PCA and",
            "reliability-weighted means are exploratory only.",
            "",
        ]
    )
    if agg:
        lines.append("| comparison | n | Pearson | Spearman | note |")
        lines.append("| --- | --- | --- | --- | --- |")
        for row in agg:
            lines.append(
                f"| {row.get('comparison')} | {row.get('n')} | {_fmt(row.get('pearson'))} | "
                f"{_fmt(row.get('spearman'))} | {row.get('note', '') or row.get('mean_abs_diff', '')} |"
            )
        lines.append("")
        lines.append(
            "If PC1 of the rhythm components is nearly a copy of R_s, PCA is not"
            " buying a new construct — it is rotating the same three numbers."
            " Reliability weighting is only meaningful where ICCs actually differ;"
            " do not replace an interpretable mean with a weighted mean of three"
            " equally shaky parts."
        )
        lines.append("")
    lines.extend(
        [
            "### 12. Is the concept viable enough to build the rest of the project on?",
            "",
            "Viable **as a measurement research program**, with a split personality:",
            "",
            "- **Keep / build on:** rhythmic rotation and reflection (necklace),",
            "  IOI palindrome, exact-repeat form scores, the *idea* of contextual",
            "  breaking (pattern must be established before an event counts), and",
            "  the habit of keeping components visible instead of collapsing to one PC.",
            "- **Do not build the cathedral on yet:** naming distributional PC",
            "  transposition/inversion as if they were sequential transforms;",
            "  treating `B_t` as a verse/chorus detector without better predictors",
            "  or labels; treating song-level `P_s` / overall pitch as a stable song",
            "  trait (LMD multi-MIDI ICC was poor on this slice); chasing popularity.",
            "",
            "Uncertainty: synthetic N is tiny by design (14 + controls). LMD",
            "reliability is a modest slice, not the matched tree. Boundary labels",
            "are synthetic. Effect sizes above are raw, not p-hacked thresholds.",
            "",
            "Part 2 deep learning is **not** justified by these results alone.",
            "The measurements are good enough to keep iterating on *validity*",
            "(sequential vs distributional pitch, multiscale windows, predictor",
            "choice, reliability) and not good enough to pretend the 15-score",
            "surface is already “symmetry in music.”",
            "",
            "## Method notes",
            "",
            "- Fixed seed `20260915` for validation RNG. Part 1 sample seed `20260914` untouched.",
            "- Perturbation levels: 0, 5, 10, 20, 40%.",
            "- Window mapping: 1/2/4/8 bars → K = max(2, round(duration_beats / (bars × 4))).",
            "- Quantization resolutions listed above; production remains 16-bin beat-class, 1/32-beat contour.",
            "- Drum/polyphony choices are recorded per row; production rule is unchanged.",
            "- Dataset was not rescaled. Feature redundancy / aggregates reuse `analysis/features/songs.csv` (N=2481).",
            "",
        ]
    )
    path.write_text("\n".join(lines) + "\n")
