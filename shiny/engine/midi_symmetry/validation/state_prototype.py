"""Controlled state-transition prototype experiments (final viability pass)."""

from __future__ import annotations

import random
from pathlib import Path
from typing import Any, Callable

from midi_symmetry.notes import Note, parse_midi
from midi_symmetry.statsutil import pearson_r, spearman_rho
from midi_symmetry.symmetry_state import (
    ACTIVE_MIN,
    STATE_GROUPS,
    TRANSITION_TYPES,
    analyze_state_series,
    summarize_transitions,
)
from midi_symmetry.validation.constants import VALIDATION_SEED
from midi_symmetry.validation.notesutil import concat, grid, onsets_to_notes
from midi_symmetry.validation.predictors import periodicity_lag_detail, series_for_notes
from midi_symmetry.lmd import midi_md5_from_path, msd_id_from_path
from midi_symmetry.validation.redesign import midi_fingerprint
from midi_symmetry.validation.tables import read_csv
from midi_symmetry.validation.reliability import icc1
from midi_symmetry.validation.synthetic import (
    example_exact_motif,
    example_irregular,
    example_perfect_rotation,
    example_verse_chorus,
)


Phrase = list[Note]


def _phrase_a() -> Phrase:
    return grid([60, 62, 64, 67, 64, 62, 60, 62], step=0.5)


def _phrase_b() -> Phrase:
    # Intentionally not a T/I of A: leaps + unrelated PC set so AAAB can *break*.
    return grid([48, 71, 50, 76, 43, 81, 47, 84], step=0.5)


def _phrase_t(k: int) -> Phrase:
    return grid([60 + k, 62 + k, 64 + k, 67 + k, 64 + k, 62 + k, 60 + k, 62 + k], step=0.5)


def _phrase_inv() -> Phrase:
    prime = [60, 62, 64, 67, 65, 64, 62, 60]
    axis = prime[0]
    inv = [2 * axis - p for p in prime]
    return grid(inv, step=0.5)


def _rotation_bar() -> Phrase:
    return onsets_to_notes([0.0, 0.25, 2.0, 2.25], pitch=64, duration=0.2)


def _reflection_bar() -> Phrase:
    return onsets_to_notes([0.0, 0.75, 2.0, 3.25], pitch=67, duration=0.2)


def synth_preservation_aaaa() -> Phrase:
    return concat(*[_phrase_a() for _ in range(8)])


def synth_break_aaab() -> Phrase:
    # Six A windows then two B windows: a break that does not yet persist as a regime.
    return concat(*([_phrase_a()] * 6 + [_phrase_b()] * 2))


def synth_new_irregular_then_aaaa(seed: int = VALIDATION_SEED) -> Phrase:
    rng = random.Random(seed)
    irr: list[Note] = []
    t = 0.0
    for _ in range(32):
        irr.append(Note(pitch=rng.randint(40, 90), onset=t, duration=0.2, velocity=rng.randint(50, 110)))
        t += rng.choice([0.21, 0.37, 0.53, 0.71])
    # Pad irregular to ~16 beats then 4×A.
    return concat(irr, *[_phrase_a() for _ in range(4)])


def synth_transform_sequence() -> Phrase:
    return concat(*[_phrase_t(2 * k) for k in range(8)])


def synth_transform_then_repeat() -> Phrase:
    return concat(*([_phrase_a()] * 3 + [_phrase_t(5)] * 5))


def synth_invert_sequence() -> Phrase:
    a = grid([60, 62, 64, 67, 65, 64, 62, 60], step=0.5)
    return concat(a, _phrase_inv(), a, _phrase_inv(), a, _phrase_inv(), a, _phrase_inv())


def synth_rotation_to_reflection() -> Phrase:
    return concat(*([_rotation_bar()] * 8 + [_reflection_bar()] * 8))


def synth_transient_break() -> Phrase:
    a = _phrase_a()
    a_prime = grid([36, 80, 41, 83, 38, 90, 44, 77], step=0.5)
    return concat(a, a, a, a_prime, a, a, a, a)


def synth_permanent_regime() -> Phrase:
    return concat(*([_phrase_a()] * 4 + [_phrase_b()] * 4))


def synth_ambiguous_multi() -> Phrase:
    """Repeating palindromic melody on an even grid — repetition + reflection occupy."""
    phrase = grid([60, 64, 67, 64, 60, 64, 67, 64], step=0.5)
    return concat(*[phrase for _ in range(8)])


STATE_CASES: dict[str, tuple[Callable[[], Phrase], str]] = {
    "preservation_aaaa": (synth_preservation_aaaa, "preservation after warmup"),
    "break_aaab": (synth_break_aaab, "breaking at A→B"),
    "new_irregular_then_aaaa": (synth_new_irregular_then_aaaa, "new_established then preservation"),
    "transform_sequence": (synth_transform_sequence, "ongoing transposition"),
    "transform_then_repeat": (synth_transform_then_repeat, "T then new repetition"),
    "invert_sequence": (synth_invert_sequence, "inversion alternation"),
    "rotation_to_reflection": (synth_rotation_to_reflection, "occupy rotation then reflection"),
    "transient_break": (synth_transient_break, "temporary AAAA'AA recovery"),
    "permanent_regime": (synth_permanent_regime, "AAABBB regime change"),
    "ambiguous_multi": (synth_ambiguous_multi, "multiple actives allowed"),
}


def score_state_case(name: str, n_windows: int = 8) -> tuple[list[dict], list[dict]]:
    builder, _expected = STATE_CASES[name]
    notes = builder()
    states, trans = analyze_state_series(notes, n_windows=n_windows, song_id=name)
    for row in states:
        row["source"] = name
    for row in trans:
        row["source"] = name
    return states, trans


def run_state_synthetics(n_windows: int = 8) -> tuple[list[dict], list[dict], list[dict], list[dict]]:
    states, trans, summaries, checks = [], [], [], []
    for name, (_builder, expected) in STATE_CASES.items():
        s, t = score_state_case(name, n_windows=n_windows)
        states.extend(s)
        trans.extend(t)
        summaries.append({**summarize_transitions(t, name), "expected": expected})
        checks.extend(_case_checks(name, s, t))
    return states, trans, summaries, checks


def _has_type(trans: list[dict], kind: str) -> bool:
    return any(r["transition_type"] == kind for r in trans)


def _after_warmup(trans: list[dict], start: int = 2) -> list[dict]:
    return [r for r in trans if int(r["window_index"]) >= start]


def _case_checks(name: str, states: list[dict], trans: list[dict]) -> list[dict]:
    def pack(check: str, passed: bool, detail: str) -> dict:
        return {"source": name, "check": check, "passed": passed, "detail": detail}

    out = []
    types = [r["transition_type"] for r in trans]
    if name == "preservation_aaaa":
        later = _after_warmup(trans, 2)
        n_pres = sum(1 for r in later if r["transition_type"] == "preservation")
        out.append(pack("mostly_preservation", n_pres >= max(1, len(later) // 2), f"preservation={n_pres}/{len(later)}"))
        out.append(pack("repetition_active", any("repetition" in (r.get("current_actives") or "") for r in later), "repetition in actives"))
    elif name == "break_aaab":
        out.append(pack("has_breaking_or_transform", _has_type(trans, "breaking") or _has_type(trans, "transform"), ",".join(types)))
    elif name == "new_irregular_then_aaaa":
        out.append(pack("has_new_established", _has_type(trans, "new_established"), ",".join(types)))
    elif name == "transform_sequence":
        out.append(
            pack(
                "transposition_seen",
                any("transposition" in (r.get("current_actives") or "") or r.get("to_g") == "transposition" for r in trans),
                ",".join(types),
            )
        )
        out.append(pack("not_lumped_as_one_change", len(set(types)) >= 2, ",".join(sorted(set(types)))))
    elif name == "transform_then_repeat":
        out.append(pack("has_transform_or_new", _has_type(trans, "transform") or _has_type(trans, "new_established"), ",".join(types)))
    elif name == "invert_sequence":
        out.append(
            pack(
                "inversion_seen",
                any("inversion" in (r.get("current_actives") or "") or r.get("to_g") == "inversion" for r in trans),
                ",".join(types),
            )
        )
    elif name == "rotation_to_reflection":
        rot_hi = any(float(r.get("S_rotation") or 0) >= ACTIVE_MIN for r in states[: max(1, len(states) // 2)])
        ref_hi = any(float(r.get("S_reflection") or 0) >= ACTIVE_MIN for r in states[len(states) // 2 :])
        out.append(pack("occupy_rotation_then_reflection", rot_hi and ref_hi, f"rot={rot_hi} ref={ref_hi}"))
    elif name == "transient_break":
        out.append(pack("recovers", any(r.get("material_recovered") or r.get("temporary_break") for r in trans) or _has_type(trans, "preservation"), f"material_recovered={any(r.get('material_recovered') for r in trans)}"))
    elif name == "permanent_regime":
        out.append(pack("regime_or_breaking", any(r.get("regime_change") for r in trans) or _has_type(trans, "breaking"), ",".join(types)))
        out.append(
            pack(
                "not_all_recovered",
                not any(r.get("material_recovered") for r in trans if r["transition_type"] == "breaking") or not _has_type(trans, "breaking"),
                "permanent vs transient",
            )
        )
    elif name == "ambiguous_multi":
        out.append(pack("allows_multiple_or_none_forced", any(int(r.get("n_active") or 0) != 1 or r.get("ambiguous") for r in states[1:]), "multi-label preserved"))
    # Universal: never force a label when all scores are low.
    forced = [r for r in states if float(max(r.get(f"conf_{g}") or 0 for g in STATE_GROUPS)) < 0.4 and r.get("dominant_g") not in (None, "none", "")]
    out.append(pack("no_forced_label_when_weak", not forced, f"forced={len(forced)}"))
    return out


def periodicity_analysis(n_windows: int = 8) -> list[dict[str, Any]]:
    """When lag works, whether it is lag=1, window-size dependence, extra vs previous-window."""
    cases = {
        "aaaa": synth_preservation_aaaa(),
        "abab": concat(*[_phrase_a() if i % 2 == 0 else _phrase_b() for i in range(8)]),
        "sequence": synth_transform_sequence(),
        "irregular": example_irregular(),
        "verse_chorus": example_verse_chorus(),
        "rotation": example_perfect_rotation(),
        "ostinato": example_exact_motif(),
    }
    rows = []
    for k in (4, 8, 12):
        for name, notes in cases.items():
            for axis in ("pitch", "rhythm"):
                series = series_for_notes(notes, n_windows=k, axis=axis)
                if len(series) < 3:
                    continue
                lags, extras, ones, errors, prevs = [], [], 0, [], []
                for t in range(1, len(series)):
                    det = periodicity_lag_detail(series[:t], series[t])
                    lags.append(det["lag"])
                    if det["lag_is_one"]:
                        ones += 1
                    if det["beats_previous_window"] is not None:
                        extras.append(float(det["beats_previous_window"]))
                    if det["prediction_error"] is not None:
                        errors.append(float(det["prediction_error"]))
                    if det["previous_window_error"] is not None:
                        prevs.append(float(det["previous_window_error"]))
                mode_lag = max(set(lags), key=lags.count) if lags else 0
                stable = (sum(1 for x in lags if x == mode_lag) / len(lags)) if lags else 0.0
                mean_extra = sum(extras) / len(extras) if extras else None
                rows.append(
                    {
                        "source": name,
                        "axis": axis,
                        "n_windows": k,
                        "mode_lag": mode_lag,
                        "lag_stability": stable,
                        "frac_lag_is_one": ones / len(lags) if lags else None,
                        "mean_lag_error": sum(errors) / len(errors) if errors else None,
                        "mean_previous_window_error": sum(prevs) / len(prevs) if prevs else None,
                        "mean_extra_vs_previous": mean_extra,
                        "beats_previous": (mean_extra is not None and mean_extra > 0.02),
                        "mostly_repetition": (ones / len(lags) >= 0.5) if lags else None,
                    }
                )
    return rows


def state_vs_generic_change(trans: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Does WHICH g changed add information beyond generic MIDI change?"""
    rows = []
    typed = {"breaking", "transform", "new_established"}
    by_src: dict[str, list[dict]] = {}
    for row in trans:
        by_src.setdefault(str(row.get("source") or row.get("song_id") or ""), []).append(row)
    pooled = [r for r in trans if r.get("window_index", 0) > 0]
    if not pooled:
        return [{"note": "no transitions"}]
    generic_keys = ("previous_window_error", "pitch_distribution_change", "note_density_change", "onset_density_change")
    for key in generic_keys:
        xs = [float(r.get(key) or 0) for r in pooled]
        ys = [1.0 if r["transition_type"] in typed else 0.0 for r in pooled]
        rows.append(
            {
                "block": "association",
                "generic": key,
                "pearson_vs_typed_change": pearson_r(xs, ys),
                "spearman_vs_typed_change": spearman_rho(xs, ys),
                "n": len(xs),
            }
        )
    # Mean generic D by transition type.
    for ttype in TRANSITION_TYPES:
        items = [r for r in pooled if r["transition_type"] == ttype]
        if not items:
            continue
        rows.append(
            {
                "block": "mean_generic_by_type",
                "transition_type": ttype,
                "n": len(items),
                "mean_previous_window_error": sum(float(r.get("previous_window_error") or 0) for r in items) / len(items),
                "mean_pitch_distribution_change": sum(float(r.get("pitch_distribution_change") or 0) for r in items) / len(items),
                "mean_B_max": sum(float(r.get("B_max") or 0) for r in items) / len(items),
                "frac_with_named_g": sum(1 for r in items if r.get("to_g") not in (None, "", "none") or r.get("from_g") not in (None, "", "none")) / len(items),
            }
        )
    # Extra info: transforms where previous-window error is *not* huge —
    # continuation is a named g rather than "stuff changed".
    transforms = [r for r in pooled if r["transition_type"] == "transform"]
    pres = [r for r in pooled if r["transition_type"] == "preservation"]
    if transforms and pres:
        t_err = sum(float(r.get("previous_window_error") or 0) for r in transforms) / len(transforms)
        p_err = sum(float(r.get("previous_window_error") or 0) for r in pres) / len(pres)
        named = sum(1 for r in transforms if r.get("to_g") not in (None, "", "none"))
        rows.append(
            {
                "block": "extra_info",
                "generic": "previous_window_error",
                "mean_error_transform": t_err,
                "mean_error_preservation": p_err,
                "frac_transform_named_g": named / len(transforms),
                "note": (
                    "If transform error ≈ preservation error, which-g is extra. "
                    "If transform error ≫ preservation, detection is mostly generic change."
                ),
            }
        )
    # High generic-D windows that are still preservation (false generic).
    if pooled:
        errs = sorted(float(r.get("previous_window_error") or 0) for r in pooled)
        thresh = errs[int(0.7 * (len(errs) - 1))] if errs else 1.0
        high = [r for r in pooled if float(r.get("previous_window_error") or 0) >= thresh]
        if high:
            rows.append(
                {
                    "block": "high_generic_overlap",
                    "n_high_generic": len(high),
                    "frac_preservation": sum(1 for r in high if r["transition_type"] == "preservation") / len(high),
                    "frac_typed": sum(1 for r in high if r["transition_type"] in typed) / len(high),
                    "threshold": thresh,
                    "note": "High previous-window D that is still preservation = generic change without state change.",
                }
            )
    return rows


FEATURE_KEYS = (
    "conf_rotation",
    "conf_reflection",
    "S_ioi_palindrome",
    "conf_repetition",
    "conf_transposition",
    "conf_inversion",
    "S_pc_transposition_distribution",
    "S_pc_inversion_distribution",
    "B_rotation",
    "B_reflection",
    "B_repetition",
    "B_transposition",
    "B_inversion",
    "B_max",
)


def _pair_ok(a: dict, b: dict, stage: str) -> bool:
    def num(row, key):
        v = row.get(key)
        return float(v) if isinstance(v, (int, float)) else None

    if stage == "all":
        return True
    if stage == "high_match":
        ma, mb = num(a, "match_score"), num(b, "match_score")
        return ma is not None and mb is not None and ma >= 0.7 and mb >= 0.7
    if stage == "similar_duration":
        da, db = num(a, "duration_beats"), num(b, "duration_beats")
        if da is None or db is None:
            return False
        mid = (da + db) / 2 or 1.0
        return abs(da - db) / abs(mid) <= 0.15
    if stage == "similar_density":
        da, db = num(a, "note_density"), num(b, "note_density")
        if da is None or db is None:
            return False
        mid = (da + db) / 2 or 1.0
        return abs(da - db) / abs(mid) <= 0.20
    if stage == "same_track_count":
        ta, tb = num(a, "n_midi_tracks"), num(b, "n_midi_tracks")
        return ta is not None and ta == tb
    if stage == "similar_drum_config":
        fa, fb = num(a, "drum_fraction"), num(b, "drum_fraction")
        if fa is None or fb is None:
            return False
        return (fa < 0.2) == (fb < 0.2)
    if stage == "comparable_arrangement":
        return all(_pair_ok(a, b, s) for s in ("similar_duration", "similar_density", "same_track_count", "similar_drum_config"))
    return True


STAGES = (
    "all",
    "high_match",
    "similar_duration",
    "similar_density",
    "same_track_count",
    "similar_drum_config",
    "comparable_arrangement",
)


def _song_mean_states(path: Path, n_windows: int = 8) -> dict[str, float] | None:
    try:
        notes = list(parse_midi(path).notes)
    except Exception:
        return None
    states, trans = analyze_state_series(notes, n_windows=n_windows)
    if not states:
        return None
    out = {}
    for key in FEATURE_KEYS:
        vals = [float(r[key]) for r in states if isinstance(r.get(key), (int, float))]
        if vals:
            out[key] = sum(vals) / len(vals)
    if trans:
        out["mean_B_max"] = sum(float(r.get("B_max") or 0) for r in trans) / len(trans)
        out["frac_preservation"] = sum(1 for r in trans if r["transition_type"] == "preservation") / len(trans)
    return out


def conditional_multimidi(
    scored_rows: list[dict[str, Any]],
    *,
    n_windows: int = 8,
) -> list[dict[str, Any]]:
    """Progressive pair filters. Report N every stratum. No cherry-pick."""
    prepared = []
    for row in scored_rows:
        path = row.get("midi_path")
        if not path or not Path(path).is_file():
            continue
        try:
            fp = midi_fingerprint(Path(path))
        except Exception:
            continue
        means = _song_mean_states(Path(path), n_windows=n_windows)
        if means is None:
            continue
        merged = dict(row)
        merged.update(fp)
        merged.update(means)
        prepared.append(merged)

    by_song: dict[str, list[dict]] = {}
    for row in prepared:
        sid = str(row.get("msd_track_id") or "")
        if sid:
            by_song.setdefault(sid, []).append(row)

    out = []
    for stage in STAGES:
        # Keep songs that still have ≥2 MIDIs passing the pairwise filter.
        kept_groups = []
        n_pairs = 0
        for items in by_song.values():
            if len(items) < 2:
                continue
            good = []
            for i, a in enumerate(items):
                for b in items[i + 1 :]:
                    if _pair_ok(a, b, stage):
                        n_pairs += 1
                        if a not in good:
                            good.append(a)
                        if b not in good:
                            good.append(b)
            if len(good) >= 2:
                kept_groups.append(good)
        flat = [item for g in kept_groups for item in g]
        n_songs = len(kept_groups)
        for feat in FEATURE_KEYS:
            groups = []
            for g in kept_groups:
                vals = [float(r[feat]) for r in g if isinstance(r.get(feat), (int, float))]
                if len(vals) >= 2:
                    groups.append(vals)
            stats = icc1(groups)
            same = []
            for g in groups:
                for i in range(len(g)):
                    for j in range(i + 1, len(g)):
                        same.append(abs(g[i] - g[j]))
            out.append(
                {
                    "stratum": stage,
                    "feature": feat,
                    "n_songs": n_songs,
                    "n_midis": len(flat),
                    "n_pairs": n_pairs,
                    "icc": stats.get("icc"),
                    "within_var": stats.get("within_var"),
                    "between_var": stats.get("between_var"),
                    "median_abs_diff": (sorted(same)[len(same) // 2] if same else None),
                    "n_groups_used": stats.get("n_groups"),
                }
            )
        out.append(
            {
                "stratum": stage,
                "feature": "_stratum_size",
                "n_songs": n_songs,
                "n_midis": len(flat),
                "n_pairs": n_pairs,
                "icc": None,
                "note": "filter size only; not an ICC",
            }
        )
    return out


def example_timeline_rows(name: str, notes: list[Note], n_windows: int = 8) -> list[dict[str, Any]]:
    states, trans = analyze_state_series(notes, n_windows=n_windows, song_id=name)
    by_t = {int(r["window_index"]): r for r in trans}
    out = []
    for s in states:
        t = by_t.get(int(s["window_index"]), {})
        out.append(
            {
                "song_id": name,
                "window_index": s["window_index"],
                "t0": round(float(s["start_time"]), 3),
                "t1": round(float(s["end_time"]), 3),
                "S_rotation": s["S_rotation"],
                "S_reflection": s["S_reflection"],
                "S_repetition": s["S_repetition"],
                "S_transposition": s["S_transposition"],
                "S_inversion": s["S_inversion"],
                "actives": s["active_groups"],
                "dominant": s["dominant_g"],
                "transition": t.get("transition_type"),
                "from_g": t.get("from_g"),
                "to_g": t.get("to_g"),
                "k": s.get("transposition_k"),
                "axis": s.get("inversion_axis"),
                "lag": s.get("periodicity_lag"),
                "B_max": s.get("B_max"),
                "prev_err": s.get("previous_window_error"),
                "recovery": t.get("recovery_time"),
                "persist": t.get("state_persistence"),
                "temporary_break": t.get("temporary_break"),
                "material_recovered": t.get("material_recovered"),
                "break_duration": t.get("break_duration"),
                "regime_change": t.get("regime_change"),
            }
        )
    return out


def format_timeline_text(rows: list[dict[str, Any]]) -> str:
    lines = [
        f"# {rows[0]['song_id'] if rows else 'timeline'}",
        "",
        "| t | actives | dominant | transition | from→to | k/axis/lag | B_max | prev D | rec/persist |",
        "| --- | --- | --- | --- | --- | --- | --- | --- | --- |",
    ]
    for r in rows:
        rec = r.get("recovery")
        lines.append(
            f"| {r['window_index']} | {r['actives'] or '—'} | {r['dominant']} | {r['transition']} | "
            f"{r['from_g']}→{r['to_g']} | k={r['k']} a={r['axis']} L={r['lag']} | "
            f"{float(r['B_max'] or 0):.3f} | {float(r['prev_err'] or 0):.3f} | "
            f"rec={rec} p={r.get('persist')} tmp={r.get('temporary_break')} |"
        )
    return "\n".join(lines) + "\n"


def scored_lmd_from_existing(
    scores_csv: Path | None = None,
    cache_dir: Path | None = None,
) -> list[dict[str, Any]]:
    """Reuse already-scored LMD rows / cache. Does not stream the archive."""
    rows: list[dict[str, Any]] = []
    if scores_csv and scores_csv.is_file():
        for row in read_csv(scores_csv):
            path = row.get("midi_path")
            if not path or not Path(path).is_file():
                continue
            if str(row.get("corpus") or "") not in {"lmd_matched", ""}:
                continue
            if str(row.get("source") or "") == "synthetic_transcription_noise":
                continue
            rows.append(dict(row))
    if rows:
        return rows
    if cache_dir is None or not cache_dir.is_dir():
        return []
    by_track: dict[str, list[dict[str, Any]]] = {}
    for path in sorted(cache_dir.rglob("*.mid")):
        track = msd_id_from_path(path)
        md5 = midi_md5_from_path(path)
        if not track or not md5:
            continue
        by_track.setdefault(track, []).append(
            {
                "msd_track_id": track,
                "midi_md5": md5,
                "midi_path": str(path),
                "corpus": "lmd_matched",
            }
        )
    out = []
    for items in by_track.values():
        if len(items) >= 2:
            out.extend(items)
    return out


def pick_real_midis(scored_rows: list[dict[str, Any]], n: int = 3) -> list[tuple[str, Path]]:
    seen = []
    for row in scored_rows:
        path = row.get("midi_path")
        sid = str(row.get("msd_track_id") or "")
        if path and Path(path).is_file() and sid and sid not in {s for s, _ in seen}:
            seen.append((sid, Path(path)))
        if len(seen) >= n:
            break
    return seen


def score_real_midis(picked: list[tuple[str, Path]], n_windows: int = 8) -> tuple[list[dict], list[dict], list[dict]]:
    states, trans, timelines = [], [], []
    for sid, path in picked:
        try:
            notes = list(parse_midi(path).notes)
        except Exception:
            continue
        s, t = analyze_state_series(notes, n_windows=n_windows, song_id=sid)
        for row in s:
            row["source"] = sid
        for row in t:
            row["source"] = sid
        states.extend(s)
        trans.extend(t)
        timelines.append(example_timeline_rows(sid, notes, n_windows=n_windows))
    return states, trans, timelines


def build_state_bundle(
    *,
    lmd_rows: list[dict[str, Any]] | None = None,
    n_windows: int = 8,
    n_real: int = 3,
    run_conditional: bool = True,
) -> dict[str, Any]:
    """Compute prototype tables. Conditional multi-MIDI only if ``lmd_rows`` given."""
    states, trans, summaries, checks = run_state_synthetics(n_windows=n_windows)
    period = periodicity_analysis(n_windows=n_windows)
    generic = state_vs_generic_change(trans)
    lmd_rows = list(lmd_rows or [])
    real_states, real_trans, real_timelines = [], [], []
    cond: list[dict[str, Any]] = []
    if lmd_rows:
        picked = pick_real_midis(lmd_rows, n=n_real)
        real_states, real_trans, real_timelines = score_real_midis(picked, n_windows=n_windows)
        if run_conditional:
            cond = conditional_multimidi(lmd_rows, n_windows=n_windows)
    if not cond:
        cond = [
            {
                "stratum": "all",
                "feature": "_stratum_size",
                "n_songs": 0,
                "n_midis": 0,
                "n_pairs": 0,
                "icc": None,
                "note": "LMD skipped this run; no cache rows passed in",
            }
        ]
    synth_timelines = []
    for name, (builder, _expected) in STATE_CASES.items():
        synth_timelines.append(example_timeline_rows(name, builder(), n_windows=n_windows))
    all_states = states + real_states
    all_trans = trans + real_trans
    generic_all = state_vs_generic_change(all_trans) if real_trans else generic
    return {
        "symmetry_states": all_states,
        "symmetry_transitions": all_trans,
        "state_transition_synthetics": summaries + checks,
        "state_summaries": summaries,
        "state_checks": checks,
        "periodicity_analysis": period,
        "conditional_multimidi_reliability": cond,
        "state_vs_generic_change": generic_all,
        "synth_timelines": synth_timelines,
        "real_timelines": real_timelines,
        "n_state_checks_passed": sum(1 for c in checks if c.get("passed")),
        "n_state_checks": len(checks),
        "n_real_timelines": len(real_timelines),
        "n_lmd_rows": len(lmd_rows),
    }


def write_state_artifacts(out_dir: Path, bundle: dict[str, Any], plots_dir: Path | None = None) -> None:
    from midi_symmetry.validation.io import write_csv
    from midi_symmetry.validation import plots as vplots

    out_dir.mkdir(parents=True, exist_ok=True)
    plots_dir = plots_dir or (out_dir / "plots")
    plots_dir.mkdir(parents=True, exist_ok=True)
    write_csv(out_dir / "symmetry_states.csv", bundle["symmetry_states"])
    write_csv(out_dir / "symmetry_transitions.csv", bundle["symmetry_transitions"])
    write_csv(out_dir / "state_transition_synthetics.csv", bundle["state_transition_synthetics"])
    write_csv(out_dir / "periodicity_analysis.csv", bundle["periodicity_analysis"])
    write_csv(out_dir / "conditional_multimidi_reliability.csv", bundle["conditional_multimidi_reliability"])
    write_csv(out_dir / "state_vs_generic_change.csv", bundle["state_vs_generic_change"])
    tl_dir = out_dir / "example_timelines"
    tl_dir.mkdir(parents=True, exist_ok=True)
    tl_flat: list[dict[str, Any]] = []
    for rows in bundle["synth_timelines"] + bundle["real_timelines"]:
        if not rows:
            continue
        sid = str(rows[0].get("song_id") or "timeline")
        (tl_dir / f"{sid}.md").write_text(format_timeline_text(rows))
        vplots.plot_example_timeline(rows, tl_dir / f"{sid}.png")
        tl_flat.extend(rows)
    write_csv(tl_dir / "timelines.csv", tl_flat)
    vplots.plot_state_components(bundle["symmetry_states"], plots_dir / "symmetry_states.png")
    vplots.plot_transition_types(bundle["symmetry_transitions"], plots_dir / "symmetry_transitions.png")
    vplots.plot_periodicity(bundle["periodicity_analysis"], plots_dir / "periodicity_lag.png")
