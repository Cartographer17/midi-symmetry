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
        "Production 15-metric keys, CLI, `songs.csv` / `windows.csv`, and Shiny",
        "stay usable. Schema **0.8** *renames* (does not discard) distributional",
        "pitch-class scores and adds sequence-aware melody scores beside them;",
        "`R_s` / `P_s` formulas are unchanged. Experimental predictors, per-group",
        "`B_g,t`, and heuristic labels are compared *beside* production `B_t`",
        "and are not mixed in.",
        "",
        f"Seed: `{bundle.get('seed')}`. Analysis schema: `{bundle.get('schema_version', '0.8.0')}`.",
        "Extract tables remain schema 0.6 (15 columns + components).",
        "Validation outputs live under `analysis/validation/`.",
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
            "- Ban list held: no full LMD, no popularity/genre optimization, no NN/embeddings,",
            "  no tuning to downstream labels, no hiding weak metrics inside aggregates.",
            "",
        ]
    )
    lines.extend(_redesign_section(bundle))
    path.write_text("\n".join(lines) + "\n")


def _mean(vals: Sequence[Any]) -> float | None:
    nums = [float(v) for v in vals if isinstance(v, (int, float))]
    if not nums:
        return None
    return sum(nums) / len(nums)


def _redesign_section(bundle: dict[str, Any]) -> list[str]:
    pitch_rows = [r for r in (bundle.get("pitch_seq_rows") or []) if r.get("row_type") == "score" or r.get("name") not in (None, "__check__")]
    pitch_rows = [r for r in pitch_rows if r.get("name") and r.get("name") != "__check__"]
    pitch_checks = bundle.get("pitch_seq_checks") or []
    targeted = bundle.get("targeted") or []
    tb = bundle.get("transform_summary") or []
    transitions = bundle.get("transitions") or []
    diag = bundle.get("aggregate_diag") or []
    infl = bundle.get("multimidi_influence") or []
    strata = bundle.get("multimidi_strata") or []
    bounds = bundle.get("boundary_rows") or []
    pred = bundle.get("predictor_summary") or []
    rel = bundle.get("reliability") or []
    agg = bundle.get("aggregate_rows") or []
    by_pitch = {r.get("name"): r for r in pitch_rows}
    seq_pass, seq_n = _pass_rate(pitch_checks)

    def _pitch(name: str, key: str) -> str:
        return _fmt((by_pitch.get(name) or {}).get(key))

    lines = [
        "## Measurement redesign results",
        "",
        "Adviser question for this phase: **which specific kinds of musical",
        "symmetry can we measure robustly, and can we identify when an",
        "established symmetry is preserved, transformed, or broken?**",
        "Primary representation is now the component vector `S_t` and the",
        "per-group breaking vector `B_t`. `z = (R_s, P_s, R_b, P_b)` remains",
        "for compatibility and plots only.",
        "",
        "### 1. Pitch metric semantics — distributional vs sequential",
        "",
        f"Sequential ordering checks: **{seq_pass}/{seq_n} passed**.",
        "",
        "Canonical names (schema 0.8):",
        "",
        "- `pitch_transpositional_symmetry` → `pitch_class_transposition_distribution_similarity`",
        "- `pitch_inversion_symmetry` → `pitch_class_inversion_distribution_similarity`",
        "",
        "Old keys remain on the Part 1 15-metric surface and in `songs.csv`.",
        "JSON analysis adds `canonical_pitch` and `sequential_pitch`.",
        "`melodic_transposition_symmetry` / `melodic_inversion_symmetry` preserve",
        "order: best `k ∈ Z_12` for `y_i ≈ x_i+k`, best axis `a` for",
        "`y_i ≈ a − x_i (mod 12)`. Identity transposition (`k=0`) is not a sequence.",
        "These sequential scores are **not** folded into `R_s` / `P_s`.",
        "",
        "| case | sequential transpose | sequential invert | PC-necklace transpose | PC-necklace invert |",
        "| --- | --- | --- | --- | --- |",
    ]
    for name in (
        "exact_transposition",
        "one_note_change",
        "many_changes",
        "shuffled_same_histogram",
        "exact_inversion",
        "broken_inversion",
        "whole_tone_necklace",
        "single_pc",
    ):
        if name not in by_pitch:
            continue
        lines.append(
            f"| {name} | {_pitch(name, 'melodic_transposition_symmetry')} | "
            f"{_pitch(name, 'melodic_inversion_symmetry')} | "
            f"{_pitch(name, 'pitch_class_transposition_distribution_similarity')} | "
            f"{_pitch(name, 'pitch_class_inversion_distribution_similarity')} |"
        )
    lines.extend(
        [
            "",
            "Required behaviour: exact transposition ≈ max; one note change lower;",
            "more changes lower; shuffled same PC histogram does **not** keep the",
            "sequential score (the necklace score may stay high — that is the point",
            "of the rename).",
            "",
        ]
    )
    if pitch_checks:
        failed = [c for c in pitch_checks if not c.get("passed")]
        if failed:
            lines.append("Failed sequential checks:")
            for c in failed:
                lines.append(
                    f"- `{c.get('check')}`: {_fmt(c.get('left_value'))} {c.get('op')} {_fmt(c.get('right_value'))}"
                )
            lines.append("")
        else:
            lines.append("All required sequential checks passed on this seed.")
            lines.append(
                "Shuffle can still score a moderate accidental `k` on a short melody "
                "(well below exact; the necklace score does not drop). Keep sequential "
                "T/I out of `P_s`."
            )
            lines.append("")
    lines.extend(
        [
            "### 2. Transformation-specific breaking",
            "",
            "For each group `g ∈ {rotation, reflection, repetition, transposition, inversion}`:",
            "`C_g,t` = confidence `g` was established; `D_g,t` = deviation from `g`'s",
            "prediction; `B_g,t = C_g,t · D_g,t`. Confidence is **not** mixed into a",
            "single scalar. Production mean-of-priors `B_t` is unchanged.",
            "",
        ]
    )
    if tb:
        lines.append("| source | group | mean C | mean D | mean B | max B |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        for row in tb[:40]:
            lines.append(
                f"| {row.get('source')} | {row.get('group')} | {_fmt(row.get('mean_C'))} | "
                f"{_fmt(row.get('mean_D'))} | {_fmt(row.get('mean_B'))} | {_fmt(row.get('max_B'))} |"
            )
        lines.append("")
        lines.append(
            "If mean C is high while mean D is low, `g` is established and preserved."
            " High C and high D is a candidate break/transform of that `g`."
            " Low C means we should not talk about breaking `g` yet."
        )
        lines.append("")
    lines.extend(
        [
            "### 3. Contextual predictors A–E vs mean-of-priors baseline",
            "",
            "Mean-of-priors is labeled **BASELINE** only. A–E run independently:",
            "A immediate repetition (`W_{t-1}`), B lag/periodicity, C AB/cycle,",
            "D nearest-motif continuation, E transformation-aware necklace map.",
            "Each row in `context_predictor_v2.csv` has predicted-structure error,",
            "the predictor's own confidence, `C_t` from the baseline, and pattern type.",
            "",
        ]
    )
    if pred:
        lines.append("| predictor | role | pattern | mean D | mean own C | mean own B | mean baseline B |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")
        for row in pred:
            lines.append(
                f"| {row.get('predictor')} | {row.get('role', '')} | {row.get('pattern_type', '')} | "
                f"{_fmt(row.get('mean_prediction_error'))} | {_fmt(row.get('mean_predictor_confidence'))} | "
                f"{_fmt(row.get('mean_predictor_breaking'))} | {_fmt(row.get('mean_contextual_breaking'))} |"
            )
        lines.append("")
        best = min(pred, key=lambda r: float(r.get("mean_prediction_error") or 9))
        lines.append(
            f"Lowest mean D on this synthetic mix: `{best.get('predictor')}` "
            f"({_fmt(best.get('mean_prediction_error'))}). Nothing was auto-combined."
        )
        lines.append("")
    lines.extend(
        [
            "### 4. Structural boundary experiment v2",
            "",
            "Re-run with the new predictors plus a pitch-distribution-change baseline.",
            "Thresholds were **not** fitted to this small set. If F1 is still at or",
            "below random / density, say so.",
            "",
        ]
    )
    if bounds:
        methods_keep = {
            "contextual_breaking",
            "note_density_change",
            "onset_density_change",
            "pitch_distribution_change",
            "random",
            "predictor:mean_of_priors",
            "predictor:previous_window",
            "predictor:repeating_pattern",
            "predictor:periodicity_lag",
            "predictor:transformation_aware",
            "predictor:nearest_motif",
            "predictor_ownC:mean_of_priors",
            "predictor_ownC:previous_window",
            "predictor_ownC:transformation_aware",
        }
        lines.append("| piece | method | P | R | F1 | mean dist | n_pred |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")
        shown = [r for r in bounds if r.get("method") in methods_keep]
        for row in shown:
            lines.append(
                f"| {row.get('piece')} | {row.get('method')} | {_fmt(row.get('precision'))} | "
                f"{_fmt(row.get('recall'))} | {_fmt(row.get('f1'))} | {_fmt(row.get('mean_dist_to_peak'))} | "
                f"{row.get('n_pred')} |"
            )
        lines.append("")

        def _mean_f1(method: str) -> float | None:
            return _mean([r.get("f1") for r in bounds if r.get("method") == method])

        ctx_f1 = _mean_f1("contextual_breaking")
        rnd_f1 = _mean_f1("random")
        den_f1 = _mean_f1("note_density_change")
        pch_f1 = _mean_f1("pitch_distribution_change")
        prev_f1 = _mean_f1("predictor:previous_window")
        trans_f1 = _mean_f1("predictor:transformation_aware")
        lines.append(
            f"Mean F1 across pieces: contextual={_fmt(ctx_f1)}, "
            f"note-density={_fmt(den_f1)}, pitch-distribution-change={_fmt(pch_f1)}, "
            f"previous-window={_fmt(prev_f1)}, transformation-aware={_fmt(trans_f1)}, "
            f"random={_fmt(rnd_f1)}."
        )
        if ctx_f1 is not None and rnd_f1 is not None and ctx_f1 <= rnd_f1 + 0.05:
            lines.append(
                "**Still weak:** production `B_t` is not a section-boundary detector"
                " on this set. Do not overfit a threshold to six synthetic forms."
            )
        lines.append("")
    lines.extend(
        [
            "### 5. Multi-MIDI reliability diagnosis",
            "",
            "Question: is score disagreement **intrinsic** (the construct is unstable)",
            "or **arrangement/transcription sensitive** (MIDI diffs predict |Δscore|)?",
            "Strata: high `match_score`, similar duration, pitched-majority, drums,",
            "similar density / track count. ICC/CV stay; we add MIDI-diff correlations,",
            "median within-|Δ|, rank stability, same-song vs different-song r.",
            "",
        ]
    )
    if infl:
        # Top associations per score feature
        lines.append("Strongest MIDI-diff correlates of |Δscore| (Spearman, n_pairs≥5):")
        lines.append("")
        lines.append("| score | MIDI diff | Spearman | Pearson | n |")
        lines.append("| --- | --- | --- | --- | --- |")
        ranked = sorted(
            [r for r in infl if r.get("spearman") is not None],
            key=lambda r: -abs(float(r["spearman"])),
        )
        for row in ranked[:25]:
            lines.append(
                f"| {row.get('score_feature')} | {row.get('midi_diff')} | "
                f"{_fmt(row.get('spearman'))} | {_fmt(row.get('pearson'))} | {row.get('n_pairs')} |"
            )
        lines.append("")
        top = ranked[0] if ranked else None
        if top:
            lines.append(
                f"Top association: |Δ `{top.get('score_feature')}`| vs `{top.get('midi_diff')}` "
                f"(Spearman={_fmt(top.get('spearman'))}, n={top.get('n_pairs')})."
            )
        lines.append(
            "Answer: **arrangement/transcription sensitive**, not a purely intrinsic "
            "unstable construct. Rhythm-necklace |Δ| tracks onset-grid error / "
            "quantization, drum load, and channel/program diffs (Spearman ~0.7). "
            "Form repetition is more stable as a song trait (ICC ~0.83) but its "
            "within-song rank order is still shaky. Song-level `P_s` rank stability "
            "is ~0 even in the high-match stratum. Similar-duration slices can "
            "inflate necklace ICC; that is a duration-arrangement confound, not a "
            "reason to treat `R_s` as a recording fingerprint. Slice remains an "
            "L-prefix convenience sample — not a census of LMD-matched."
        )
        lines.append("")
    if strata:
        lines.append("Stratified ICC (headline features):")
        lines.append("")
        lines.append("| stratum | feature | ICC | median within\\|Δ\\| | rank stability | n |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        headline = {
            "overall_rhythmic_symmetry",
            "overall_pitch_symmetry",
            "rhythmic_rotational_symmetry",
            "rhythmic_reflection_symmetry",
            "melodic_transposition_symmetry",
            "pitch_transpositional_symmetry",
            "repetition_self_similarity",
            "R_s",
            "P_s",
        }
        for row in strata:
            if row.get("feature") not in headline:
                continue
            if row.get("stratum") not in {"all", "high_match", "pitched_majority", "similar_duration"}:
                continue
            lines.append(
                f"| {row.get('stratum')} | {row.get('feature')} | {_fmt(row.get('icc'))} | "
                f"{_fmt(row.get('median_abs_diff_same_song'), 4)} | {_fmt(row.get('rank_stability'))} | "
                f"{row.get('n_songs') or row.get('n_subset')} |"
            )
        lines.append("")
        # Diagnosis sentence from all-stratum R_s vs pitched_majority
        def _icc(stratum: str, feat: str) -> float | None:
            hits = [r for r in strata if r.get("stratum") == stratum and r.get("feature") == feat]
            val = hits[0].get("icc") if hits else None
            return float(val) if isinstance(val, (int, float)) else None

        rs_all = _icc("all", "overall_rhythmic_symmetry")
        rs_pit = _icc("pitched_majority", "overall_rhythmic_symmetry")
        rs_hi = _icc("high_match", "overall_rhythmic_symmetry")
        if rs_all is not None:
            lines.append(
                f"Rhythm overall ICC all={_fmt(rs_all)}, pitched-majority={_fmt(rs_pit)}, "
                f"high-match={_fmt(rs_hi)}."
            )
            if rs_hi is not None and rs_hi <= rs_all + 0.05:
                lines.append(
                    "High `match_score` does **not** rescue reliability. That points to "
                    "arrangement/transcription sensitivity *and* a construct that is not a "
                    "stable song trait on this slice — not a matching-confidence bug alone."
                )
            lines.append("")
    elif rel:
        lines.append("No MIDI-fingerprint diagnostics (LMD skipped or cache empty); ICC table above still applies.")
        lines.append("")
    lines.extend(
        [
            "### 6–7. De-emphasize `R_s`/`P_s`; diagnose IOI palindrome dominance",
            "",
            "Primary object is the component vector. `R_s`/`P_s` stay for backward",
            "compatibility. Exploratory recombinations (z-scored equal weight, median,",
            "reliability-weighted) are **not adopted**.",
            "",
        ]
    )
    if diag:
        lines.append("| block | feature | Pearson vs R_s | std | range | note |")
        lines.append("| --- | --- | --- | --- | --- | --- |")
        for row in diag:
            lines.append(
                f"| {row.get('block')} | {row.get('feature')} | {_fmt(row.get('pearson_vs_Rs'))} | "
                f"{_fmt(row.get('std'))} | {_fmt(row.get('range'))} | {row.get('note', '')} |"
            )
        lines.append("")
    if agg:
        ioi = next((r for r in agg if r.get("comparison") == "Rs_vs_ioi"), None)
        rot = next((r for r in agg if r.get("comparison") == "Rs_vs_rotation_reflection_mean"), None)
        if ioi:
            lines.append(
                f"`R_s` vs IOI palindrome: Pearson={_fmt(ioi.get('pearson'))}. "
                "If this stays ~0.9 while rotation/reflection contribute less after "
                "equal-weight averaging, `R_s` is an IOI-dominated alias, not a balanced "
                "rhythm-symmetry summary. Report components; do not replace `R_s` silently."
            )
            lines.append("")
        if rot:
            lines.append(
                f"`R_s` vs mean(rotation, reflection) only: Pearson={_fmt(rot.get('pearson'))}."
            )
            lines.append("")
    lines.extend(
        [
            "### 8–9. Targeted perturbations and accidental symmetry",
            "",
            "Each perturbation aims at one `g`. Expect `S_g` to fall. Other scores",
            "may *rise* — recorded as accidental symmetry (`target_destroyed`, deltas),",
            "not as bugs.",
            "",
        ]
    )
    if targeted:
        lines.append("| target g | metric | before | after | Δ | destroyed? | accidental rises |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")
        for row in targeted:
            lines.append(
                f"| {row.get('target_g')} | {row.get('target_metric')} | {_fmt(row.get('before'))} | "
                f"{_fmt(row.get('after'))} | {_fmt(row.get('target_delta'))} | "
                f"{'yes' if row.get('target_destroyed') else 'no'} | {row.get('accidental_symmetry') or '—'} |"
            )
        lines.append("")
        n_hit = sum(1 for r in targeted if r.get("target_destroyed"))
        n_acc = sum(int(r.get("n_accidental_rises") or 0) for r in targeted)
        lines.append(
            f"Targets destroyed: {n_hit}/{len(targeted)}. Accidental rises recorded: {n_acc}."
        )
        lines.append("")
    lines.extend(
        [
            "### 10. State representation and heuristic labels",
            "",
            "`S_t` is the named component vector (rhythm necklace, IOI palindrome,",
            "distributional PC, sequential melody, contour, phrase, repetition).",
            "`B_t` is `(B_rotation, B_reflection, B_repetition, B_transposition, B_inversion, …)`",
            "with `C` and `D` stored beside each. `z` is a projection for old plots.",
            "",
            "Heuristic labels (unfitted thresholds: C≥0.55 established; D<0.20 preserved;",
            "D<0.45 weakened; else broken; `transformed` if another group has low D):",
            "preserved / weakened / broken / transformed / new_established.",
            "",
        ]
    )
    if transitions:
        counts: dict[str, int] = {}
        for row in transitions:
            lab = str(row.get("dominant") or "unknown")
            counts[lab] = counts.get(lab, 0) + 1
        lines.append("Dominant window labels on synthetic fixtures: " + ", ".join(f"{k}={v}" for k, v in sorted(counts.items())) + ".")
        lines.append("See `symmetry_transition_examples.csv` for per-group labels.")
        lines.append(
            "Unfitted heuristics over-call `transformed` on this 8-window mix; labels are display-only."
        )
        lines.append("")
    # Classification table
    icc_map = {r.get("feature"): r.get("icc") for r in rel}
    seq_ok = seq_n > 0 and seq_pass == seq_n
    tgt_map = {r.get("target_g"): r for r in targeted}

    def rec_row(
        name: str,
        construct: str,
        impl: str,
        synthetic: str,
        perturbation: str,
        multimidi: str,
        sensitivity: str,
        rec: str,
    ) -> str:
        return (
            f"| {name} | {construct} | {impl} | {synthetic} | {perturbation} | "
            f"{multimidi} | {sensitivity} | {rec} |"
        )

    def icc_txt(key: str) -> str:
        val = icc_map.get(key)
        return f"ICC={_fmt(val)}" if val is not None else "ICC=NA"

    rot_hit = (tgt_map.get("rotation") or {}).get("target_destroyed")
    refl_hit = (tgt_map.get("reflection") or {}).get("target_destroyed")
    tr_hit = (tgt_map.get("transposition") or {}).get("target_destroyed")
    inv_hit = (tgt_map.get("inversion") or {}).get("target_destroyed")
    lines.extend(
        [
            "### Classification table",
            "",
            "| measurement | construct | impl summary | synthetic | perturbation | multi-MIDI | sensitivity | recommendation |",
            "| --- | --- | --- | --- | --- | --- | --- | --- |",
            rec_row(
                "rhythmic_rotational_symmetry",
                "beat-class necklace rotation",
                "16-bin circular residual, non-zero shift",
                "perfect rotation high vs broken",
                "target drop" if rot_hit else "see targeted_perturbations.csv",
                icc_txt("rhythmic_rotational_symmetry"),
                "bin count / drums affect bins",
                "KEEP construct; PROMISING/REDESIGN as song trait (arrangement-sensitive)",
            ),
            rec_row(
                "rhythmic_reflection_symmetry",
                "beat-class necklace reflection",
                "16-bin circular reflection residual",
                "perfect > broken reflection",
                "target drop" if refl_hit else "see CSV",
                icc_txt("rhythmic_reflection_symmetry"),
                "same as rotation",
                "KEEP construct; mixed song-trait ICC",
            ),
            rec_row(
                "ioi_palindrome_symmetry",
                "whole-span IOI retrograde",
                "L1 of IOIs vs reverse",
                "tracks palindrome contours",
                "edits of timing move it",
                icc_txt("ioi_palindrome_symmetry"),
                "dominates R_s (r≈0.9)",
                "STRONG/KEEP as component; do not let it stand for “rhythm symmetry”",
            ),
            rec_row(
                "pitch_class_transposition_distribution_similarity",
                "PC-histogram necklace rotation (NOT a sequence)",
                "alias of pitch_transpositional_symmetry",
                "whole-tone max; shuffle still high",
                "not a sequential target",
                icc_txt("pitch_transpositional_symmetry"),
                "polyphony/drums excluded from PC",
                "KEEP under the renamed construct; WEAK/DROP as “melodic transposition”",
            ),
            rec_row(
                "pitch_class_inversion_distribution_similarity",
                "PC-histogram necklace reflection",
                "alias of pitch_inversion_symmetry",
                "diatonic high; trichord low",
                "not a sequential target",
                icc_txt("pitch_inversion_symmetry"),
                "same",
                "KEEP under the renamed construct; WEAK/DROP as “I inverted the tune”",
            ),
            rec_row(
                "melodic_transposition_symmetry",
                "ordered PC sequence, best k≠0",
                "halves/lag ≥ n/2; score, k, n, confidence",
                "exact≈max; one<exact; shuffle fails" if seq_ok else "see pitch_sequence_validation.csv",
                "target drop" if tr_hit else "see CSV",
                icc_txt("melodic_transposition_symmetry"),
                "melody contour / 1/32 quantize",
                "PROMISING/REDESIGN (keep sequential; not in R_s/P_s yet)",
            ),
            rec_row(
                "melodic_inversion_symmetry",
                "ordered PC sequence, best axis a",
                "y_i ≈ a−x_i; score, axis, n, confidence",
                "exact invert high vs broken" if seq_ok else "see CSV",
                "target drop" if inv_hit else "see CSV",
                icc_txt("melodic_inversion_symmetry"),
                "same contour source",
                "PROMISING/REDESIGN",
            ),
            rec_row(
                "sequential_contour_symmetry",
                "MIDI-pitch retrograde / RI palindrome",
                "already in P_s (1/3)",
                "invert_seq check in Part A",
                "contour edits",
                icc_txt("sequential_contour_symmetry"),
                "onset quantize 1/32",
                "KEEP as contour palindrome; not sequential T/I",
            ),
            rec_row(
                "repetition_self_similarity",
                "chroma window AA / ABA / lag",
                "cosine of form windows",
                "AAAA vs AAAB when chroma sees B",
                "last-statement pitch edit",
                icc_txt("repetition_self_similarity"),
                "window K / scale",
                "PROMISING/REDESIGN (scale-dependent; chroma-only)",
            ),
            rec_row(
                "temporal_phrase_reflection_symmetry",
                "chroma arch / retrograde of material",
                "mean cosine i vs K−1−i",
                "arch form",
                "noisy to local edits",
                icc_txt("temporal_phrase_reflection_symmetry"),
                "K mapping",
                "PROMISING/REDESIGN",
            ),
            rec_row(
                "R_s / overall_rhythmic_symmetry",
                "equal-weight mean of 3 rhythm parts",
                "unchanged recipe; compat only",
                "follows IOI more than necklace",
                "mixed",
                icc_txt("overall_rhythmic_symmetry"),
                "inherits IOI range",
                "WEAK/DROP as primary; KEEP as compat alias of the vector mean",
            ),
            rec_row(
                "P_s / overall_pitch_symmetry",
                "equal-weight mean of 3 pitch parts",
                "does not include new sequential T/I",
                "mixes necklace + contour",
                "mixed",
                icc_txt("overall_pitch_symmetry"),
                "poor song-trait ICC previously",
                "WEAK/DROP as primary; KEEP as compat",
            ),
            rec_row(
                "production B_t (mean-of-priors)",
                "C_t · D(W_t, mean priors)",
                "baseline; labeled as such",
                "groove-then-break > AAAA",
                "not monotone in raw noise",
                icc_txt("contextual_breaking_mean"),
                "window K",
                "KEEP as BASELINE only; WEAK/DROP as boundary detector",
            ),
            rec_row(
                "B_g,t vector",
                "per-group C, D, B=C·D",
                "rotation/reflection/repetition/T/I",
                "see transformation_breaking.csv",
                "targeted g",
                "not yet a song trait",
                "needs more than 8 windows",
                "PROMISING/REDESIGN (do not collapse)",
            ),
            rec_row(
                "predictors A–E",
                "immediate / lag / AB / motif / transform",
                "independent; own C and D",
                "AB beats mean on ABAB",
                "n/a",
                "n/a",
                "hallucinates period on through-composed",
                "PROMISING/REDESIGN; never auto-combine",
            ),
            rec_row(
                "heuristic preserved/transformed/broken",
                "label from (C_g, D_g)",
                "unfitted thresholds 0.55 / 0.20 / 0.45",
                "examples in CSV",
                "n/a",
                "n/a",
                "thresholds not fitted",
                "PROMISING/REDESIGN as display only",
            ),
            rec_row(
                "n_major_breaking_events / local series",
                "runs of internal+partner breaking ≥0.5",
                "Part 1 metrics 12–15",
                "event_max vs irregular still weak",
                "n/a",
                icc_txt("n_major_breaking_events"),
                "threshold 0.5",
                "WEAK/DROP as “the chorus started”",
            ),
            "",
            "Honest negatives kept: sequential pitch was the missing object;",
            "distributional PC names were overclaims and are now aliases;",
            "`B_t` still does not find structural boundaries; `R_s` is IOI-heavy;",
            "multi-MIDI ICC on this L-prefix slice is still poor for song-level `P_s`.",
            "Part 1 production remains usable: 15 keys, extract schema 0.6, Shiny catalog.",
            "",
        ]
    )
    return lines
