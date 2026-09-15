"""Measurement-redesign experiments (schema 0.8). Production 15-keys unchanged."""

from __future__ import annotations

import random
from pathlib import Path
from typing import Any

import mido

from midi_symmetry.mathutil import cosine_similarity, l1_normalize, safe_mean
from midi_symmetry.notes import Note, parse_midi
from midi_symmetry.pitch import (
    melodic_transform_score,
    pitch_class_histogram,
    pitch_class_sequence,
    pitch_score,
)
from midi_symmetry.statsutil import pearson_r, spearman_rho
from midi_symmetry.states import label_windows
from midi_symmetry.transform_breaking import evaluate_transform_breaking, summarize_transform_breaking
from midi_symmetry.validation.constants import VALIDATION_SEED
from midi_symmetry.validation.notesutil import clone, concat, grid
from midi_symmetry.validation.predictors import evaluate_predictors, series_for_notes
from midi_symmetry.validation.reliability import icc1, reliability_table
from midi_symmetry.validation.scoring import score_notes
from midi_symmetry.validation.synthetic import build_case, example_exact_inversion


def _shuffle_keep_histogram(notes: list[Note], rng: random.Random) -> list[Note]:
    pitched = [n for n in notes if not n.is_drum]
    pitches = [n.pitch for n in pitched]
    rng.shuffle(pitches)
    out = []
    j = 0
    for note in notes:
        if note.is_drum:
            out.append(note)
        else:
            out.append(clone(note, pitch=pitches[j]))
            j += 1
    return out


def pitch_sequence_validation(*, seed: int = VALIDATION_SEED) -> list[dict[str, Any]]:
    """Required sequential tests + distributional contrast."""
    rng = random.Random(seed)
    motif = [60, 62, 64, 67]
    exact = concat(*[grid([p + 2 * k for p in motif], step=0.5) for k in range(4)])
    one_last = [p + 2 * 3 for p in motif]
    one_last[-1] = one_last[-1] + 3  # one pitch in the last statement
    one = concat(
        *[
            grid([p + 2 * k for p in motif], step=0.5) if k < 3 else grid(one_last, step=0.5)
            for k in range(4)
        ]
    )
    many = concat(
        *[
            grid([p + 2 * k for p in motif], step=0.5)
            if k == 0
            else grid(
                [p + 2 * k + (3 if i % 2 == 0 else -2) for i, p in enumerate(motif)],
                step=0.5,
            )
            for k in range(4)
        ]
    )
    shuffled = _shuffle_keep_histogram(exact, rng)
    inv_exact = example_exact_inversion()
    inv_broken = build_case("broken_inversion")
    rows = []
    cases = [
        ("exact_transposition", exact, "sequential transpose +2"),
        ("one_note_change", one, "one pitch in last statement wrong"),
        ("many_changes", many, "several pitches wrong"),
        ("shuffled_same_histogram", shuffled, "same PC multiset, order destroyed"),
        ("exact_inversion", inv_exact, "sequential inversion"),
        ("broken_inversion", inv_broken, "inversion with two displaced tones"),
        ("whole_tone_necklace", build_case("whole_tone_necklace"), "distributional control"),
        ("single_pc", build_case("single_pc"), "distributional control"),
    ]
    for name, notes, note in cases:
        seq = melodic_transform_score(notes)
        dist = pitch_score(notes)
        hist = pitch_class_histogram(notes)
        rows.append(
            {
                "row_type": "score",
                "name": name,
                "note": note,
                "melodic_transposition_symmetry": seq["melodic_transposition_symmetry"],
                "melodic_transposition_k": seq["melodic_transposition_k"],
                "melodic_transposition_n": seq["melodic_transposition_n"],
                "melodic_transposition_confidence": seq["melodic_transposition_confidence"],
                "melodic_inversion_symmetry": seq["melodic_inversion_symmetry"],
                "melodic_inversion_axis": seq["melodic_inversion_axis"],
                "melodic_inversion_n": seq["melodic_inversion_n"],
                "melodic_inversion_confidence": seq["melodic_inversion_confidence"],
                "pitch_class_transposition_distribution_similarity": dist["pitch_class_transposition_distribution_similarity"],
                "pitch_class_inversion_distribution_similarity": dist["pitch_class_inversion_distribution_similarity"],
                "pitch_transpositional_symmetry": dist["transpositional_symmetry"],
                "n_notes": len(notes),
                "pc_histogram_l1": sum(hist),
                "sequence": ",".join(str(p) for p in pitch_class_sequence(notes)[:24]),
            }
        )
    return rows


def pitch_sequence_checks(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    table = {r["name"]: r for r in rows}

    def check(name: str, left: str, key: str, op: str, right: str | float) -> dict[str, Any]:
        a = float(table[left][key])
        if isinstance(right, str):
            b = float(table[right][key])
            right_name = right
        else:
            b = float(right)
            right_name = str(right)
        passed = a > b if op == ">" else a >= b if op == ">=" else a < b
        return {
            "row_type": "check",
            "check": name,
            "metric": key,
            "left": left,
            "op": op,
            "right": right_name,
            "left_value": a,
            "right_value": b,
            "passed": passed,
        }

    return [
        check("exact_transpose_high", "exact_transposition", "melodic_transposition_symmetry", ">=", 0.95),
        check("one_change_lower", "exact_transposition", "melodic_transposition_symmetry", ">", "one_note_change"),
        check("many_lower_than_one", "one_note_change", "melodic_transposition_symmetry", ">", "many_changes"),
        check("shuffle_not_sequential", "exact_transposition", "melodic_transposition_symmetry", ">", "shuffled_same_histogram"),
        check("shuffle_still_distributional", "shuffled_same_histogram", "pitch_class_transposition_distribution_similarity", ">=", 0.5),
        check("exact_invert_high", "exact_inversion", "melodic_inversion_symmetry", ">=", 0.90),
        check("broken_invert_lower", "exact_inversion", "melodic_inversion_symmetry", ">", "broken_inversion"),
    ]


def targeted_perturbations(*, seed: int = VALIDATION_SEED) -> list[dict[str, Any]]:
    """Destroy one g; record target drop and accidental rises elsewhere."""
    rng = random.Random(seed + 3)
    tracked = [
        "rhythmic_rotational_symmetry",
        "rhythmic_reflection_symmetry",
        "pitch_transpositional_symmetry",
        "pitch_inversion_symmetry",
        "melodic_transposition_symmetry",
        "melodic_inversion_symmetry",
        "repetition_self_similarity",
        "temporal_phrase_reflection_symmetry",
        "ioi_palindrome_symmetry",
        "overall_rhythmic_symmetry",
        "overall_pitch_symmetry",
    ]

    def score(notes: list[Note]) -> dict[str, float]:
        row = score_notes(notes)
        seq = melodic_transform_score(notes)
        row.update(seq)
        return row

    specs = [
        ("rotation", "perfect_rotation", "nudge_onsets_off_halfbar"),
        ("reflection", "perfect_reflection", "add_off_axis_hit"),
        ("repetition", "exact_motif", "alter_last_statement"),
        ("transposition", "exact_transposition", "break_sequence_pitches"),
        ("inversion", "exact_inversion", "break_inversion_pitches"),
    ]
    rows = []
    for target_g, source, kind in specs:
        base = build_case(source)
        before = score(base)
        after_notes = list(base)
        if kind == "nudge_onsets_off_halfbar":
            after_notes = [clone(n, onset=n.onset + (0.33 if i % 3 == 0 else 0.0)) for i, n in enumerate(base)]
        elif kind == "add_off_axis_hit":
            extra = [Note(pitch=60, onset=n.onset + 0.3125, duration=0.1) for n in base[::4]]
            after_notes = sorted(base + extra, key=lambda n: n.onset)
        elif kind == "alter_last_statement":
            cut = min(n.onset for n in base) + 0.75 * (max(n.offset for n in base) - min(n.onset for n in base))
            after_notes = [
                clone(n, pitch=n.pitch + rng.choice([3, 5, 8])) if n.onset >= cut else n for n in base
            ]
        elif kind == "break_sequence_pitches":
            after_notes = [clone(n, pitch=n.pitch + (5 if i % 5 == 0 else 0)) for i, n in enumerate(base)]
        elif kind == "break_inversion_pitches":
            after_notes = [clone(n, pitch=n.pitch + (4 if i % 4 == 0 else 0)) for i, n in enumerate(base)]
        after = score(after_notes)
        target_key = {
            "rotation": "rhythmic_rotational_symmetry",
            "reflection": "rhythmic_reflection_symmetry",
            "repetition": "repetition_self_similarity",
            "transposition": "melodic_transposition_symmetry",
            "inversion": "melodic_inversion_symmetry",
        }[target_g]
        accidental = []
        for key in tracked:
            if key == target_key:
                continue
            delta = float(after.get(key) or 0) - float(before.get(key) or 0)
            if delta > 0.02:
                accidental.append(f"{key}:{delta:+.3f}")
        rows.append(
            {
                "target_g": target_g,
                "source": source,
                "perturbation": kind,
                "target_metric": target_key,
                "before": before.get(target_key),
                "after": after.get(target_key),
                "target_delta": float(after.get(target_key) or 0) - float(before.get(target_key) or 0),
                "target_destroyed": float(after.get(target_key) or 0) < float(before.get(target_key) or 0) - 1e-9,
                "accidental_symmetry": ";".join(accidental) if accidental else "",
                "n_accidental_rises": len(accidental),
                **{f"delta_{k}": float(after.get(k) or 0) - float(before.get(k) or 0) for k in tracked},
            }
        )
    return rows


def midi_fingerprint(path: Path) -> dict[str, Any]:
    mid = mido.MidiFile(str(path))
    perf = parse_midi(path)
    notes = list(perf.notes)
    programs: set[int] = set()
    for track in mid.tracks:
        for msg in track:
            if msg.type == "program_change":
                programs.add(int(msg.program))
    pitched = [n for n in notes if not n.is_drum]
    start = min((n.onset for n in notes), default=0.0)
    end = max((n.offset for n in notes), default=0.0)
    duration = max(end - start, 0.0)
    onsets = [n.onset for n in notes]
    grid_err = safe_mean([abs(t - round(t * 4) / 4) for t in onsets]) if onsets else 0.0
    channels = {n.channel for n in notes}
    return {
        "n_notes": len(notes),
        "n_pitched": len(pitched),
        "n_drum": len(notes) - len(pitched),
        "n_midi_tracks": len(mid.tracks),
        "n_channels": len(channels),
        "n_programs": len(programs),
        "duration_beats": duration,
        "tempo_bpm": perf.tempo_bpm,
        "pitch_min": min((n.pitch for n in pitched), default=None),
        "pitch_max": max((n.pitch for n in pitched), default=None),
        "pitch_range": (
            max((n.pitch for n in pitched), default=0) - min((n.pitch for n in pitched), default=0)
        ),
        "note_density": (len(notes) / duration) if duration else 0.0,
        "onset_grid_error": grid_err,
        "quantization": grid_err,
        "drum_fraction": ((len(notes) - len(pitched)) / len(notes)) if notes else 0.0,
        "pitched_coverage": (len(pitched) / len(notes)) if notes else 0.0,
        "coverage": (len(pitched) / len(notes)) if notes else 0.0,
        "coverage_beats": duration,
    }


def multimidi_diagnostics(scored_rows: list[dict[str, Any]]) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Pairwise same-song MIDI diffs vs |Δscore|. Also stratified ICC."""
    features = [
        "rhythmic_rotational_symmetry",
        "rhythmic_reflection_symmetry",
        "pitch_transpositional_symmetry",
        "pitch_inversion_symmetry",
        "melodic_transposition_symmetry",
        "melodic_inversion_symmetry",
        "repetition_self_similarity",
        "overall_rhythmic_symmetry",
        "overall_pitch_symmetry",
        "R_s",
        "P_s",
        "contextual_breaking_mean",
    ]
    diff_keys = [
        "n_notes",
        "n_pitched",
        "n_drum",
        "n_midi_tracks",
        "n_channels",
        "n_programs",
        "duration_beats",
        "tempo_bpm",
        "pitch_range",
        "note_density",
        "onset_grid_error",
        "quantization",
        "drum_fraction",
        "pitched_coverage",
        "coverage",
        "match_score",
    ]
    by_song: dict[str, list[dict[str, Any]]] = {}
    for row in scored_rows:
        path = row.get("midi_path")
        if not path or not Path(path).is_file():
            continue
        try:
            fp = midi_fingerprint(Path(path))
        except Exception:
            continue
        merged = dict(row)
        merged.update(fp)
        if merged.get("melodic_transposition_symmetry") is None and path:
            try:
                seq = melodic_transform_score(list(parse_midi(path).notes))
                merged.update(seq)
            except Exception:
                pass
        by_song.setdefault(str(row.get("msd_track_id")), []).append(merged)

    pairs = []
    for track, items in by_song.items():
        if len(items) < 2:
            continue
        for i in range(len(items)):
            for j in range(i + 1, len(items)):
                a, b = items[i], items[j]
                pair = {"msd_track_id": track, "md5_a": a.get("midi_md5"), "md5_b": b.get("midi_md5")}
                for key in diff_keys:
                    va, vb = a.get(key), b.get(key)
                    if isinstance(va, (int, float)) and isinstance(vb, (int, float)):
                        pair[f"absdiff_{key}"] = abs(float(va) - float(vb))
                for feat in features:
                    va, vb = a.get(feat), b.get(feat)
                    if isinstance(va, (int, float)) and isinstance(vb, (int, float)):
                        pair[f"absdiff_{feat}"] = abs(float(va) - float(vb))
                pairs.append(pair)

    # Which MIDI diffs predict score disagreement?
    predictors = [f"absdiff_{k}" for k in diff_keys]
    influence = []
    for feat in features:
        ykey = f"absdiff_{feat}"
        for xkey in predictors:
            xs, ys = [], []
            for p in pairs:
                if isinstance(p.get(xkey), (int, float)) and isinstance(p.get(ykey), (int, float)):
                    xs.append(float(p[xkey]))
                    ys.append(float(p[ykey]))
            if len(xs) < 5:
                continue
            influence.append(
                {
                    "score_feature": feat,
                    "midi_diff": xkey.replace("absdiff_", ""),
                    "n_pairs": len(xs),
                    "pearson": pearson_r(xs, ys),
                    "spearman": spearman_rho(xs, ys),
                }
            )

    # Stratified ICC on available scored rows (with fingerprints).
    flat = [item for items in by_song.values() for item in items]
    strata = {
        "all": flat,
        "high_match": [r for r in flat if isinstance(r.get("match_score"), (int, float)) and r["match_score"] >= 0.7],
        "similar_duration": _similar(flat, "duration_beats", 0.15),
        "similar_density": _similar(flat, "note_density", 0.20),
        "similar_track_count": _similar(flat, "n_midi_tracks", 0.0, integer=True),
        "pitched_majority": [r for r in flat if float(r.get("drum_fraction") or 1) < 0.2],
        "has_drums": [r for r in flat if float(r.get("drum_fraction") or 0) >= 0.2],
    }
    strat_rows = []
    for name, subset in strata.items():
        table = reliability_table(subset) if subset else []
        for row in table:
            row["stratum"] = name
            row["n_subset"] = len(subset)
            strat_rows.append(row)
    return influence, strat_rows, pairs


def _similar(rows: list[dict[str, Any]], key: str, rel: float, *, integer: bool = False) -> list[dict[str, Any]]:
    """Keep songs whose within-song range of ``key`` is small; return those rows."""
    by: dict[str, list[dict[str, Any]]] = {}
    for row in rows:
        sid = str(row.get("msd_track_id") or "")
        if sid:
            by.setdefault(sid, []).append(row)
    keep = []
    for items in by.values():
        vals = [float(i[key]) for i in items if isinstance(i.get(key), (int, float))]
        if len(vals) < 2:
            continue
        if integer:
            ok = max(vals) == min(vals)
        else:
            mid = (max(vals) + min(vals)) / 2 or 1.0
            ok = (max(vals) - min(vals)) / abs(mid) <= rel
        if ok:
            keep.extend(items)
    return keep


def aggregate_diagnosis(songs: list[dict[str, Any]], icc: dict[str, float | None] | None = None) -> list[dict[str, Any]]:
    """Why R_s ≈ IOI palindrome, and exploratory recombinations. Not adopted."""
    import numpy as np

    rhythm = [
        "rhythmic_rotational_symmetry",
        "rhythmic_reflection_symmetry",
        "ioi_palindrome_symmetry",
    ]
    complete = [
        r
        for r in songs
        if all(isinstance(r.get(k), (int, float)) for k in rhythm + ["R_s"])
    ]
    if len(complete) < 8:
        return [{"note": "too few rows"}]
    X = np.asarray([[float(r[k]) for k in rhythm] for r in complete])
    rs = np.asarray([float(r["R_s"]) for r in complete])
    out = []
    for i, key in enumerate(rhythm):
        col = X[:, i]
        out.append(
            {
                "block": "component_moments",
                "feature": key,
                "mean": float(col.mean()),
                "std": float(col.std()),
                "min": float(col.min()),
                "max": float(col.max()),
                "range": float(col.max() - col.min()),
                "pearson_vs_Rs": pearson_r(col.tolist(), rs.tolist()),
                "variance_share": float(col.var() / (X.var(axis=0).sum() or 1.0)),
            }
        )
    # After z-score, equal-weight mean vs R_s
    Z = (X - X.mean(0)) / np.where(X.std(0) == 0, 1.0, X.std(0))
    z_mean = Z.mean(axis=1)
    raw_eq = X.mean(axis=1)
    med = np.median(X, axis=1)
    icc = icc or {}
    weights = np.array([max(0.0, float(icc.get(k) or 0.0)) for k in rhythm])
    if weights.sum() <= 0:
        weights = np.ones(3)
    rel = (X * weights / weights.sum()).sum(axis=1)
    out.append(
        {
            "block": "recombination",
            "feature": "zscored_equal_weight",
            "pearson_vs_Rs": pearson_r(z_mean.tolist(), rs.tolist()),
            "note": "exploratory; not adopted",
        }
    )
    out.append(
        {
            "block": "recombination",
            "feature": "raw_equal_weight",
            "pearson_vs_Rs": pearson_r(raw_eq.tolist(), rs.tolist()),
            "mean_abs_diff": float(np.mean(np.abs(raw_eq - rs))),
            "note": "should match R_s (algebraic)",
        }
    )
    out.append(
        {
            "block": "recombination",
            "feature": "component_median",
            "pearson_vs_Rs": pearson_r(med.tolist(), rs.tolist()),
            "note": "exploratory; not adopted",
        }
    )
    out.append(
        {
            "block": "recombination",
            "feature": "reliability_weighted",
            "pearson_vs_Rs": pearson_r(rel.tolist(), rs.tolist()),
            "weights": ",".join(f"{k}:{w:.3f}" for k, w in zip(rhythm, weights)),
            "note": "exploratory; not adopted",
        }
    )
    # Leave-one-out: R_s without IOI
    two = X[:, :2].mean(axis=1)
    out.append(
        {
            "block": "leave_one_out",
            "feature": "mean_rotation_reflection_only",
            "pearson_vs_Rs": pearson_r(two.tolist(), rs.tolist()),
            "note": "If this drops a lot vs IOI, R_s is IOI-dominated",
        }
    )
    return out


def context_predictor_v2_rows(named_notes: dict[str, list[Note]]) -> list[dict[str, Any]]:
    rows = []
    for source, notes in named_notes.items():
        for axis in ("pitch", "rhythm"):
            series = series_for_notes(notes, n_windows=8, axis=axis)
            for row in evaluate_predictors(series):
                row = dict(row)
                row["source"] = source
                row["axis"] = axis
                rows.append(row)
    return rows


def transform_breaking_tables(named_notes: dict[str, list[Note]]) -> tuple[list[dict], list[dict], list[dict]]:
    long_rows = []
    summaries = []
    transitions = []
    for source, notes in named_notes.items():
        steps = evaluate_transform_breaking(notes, n_windows=8)
        for row in steps:
            row = dict(row)
            row["source"] = source
            long_rows.append(row)
        summaries.extend(summarize_transform_breaking(steps, source))
        labels = label_windows(steps)
        for lab in labels:
            lab = dict(lab)
            lab["source"] = source
            transitions.append(lab)
    return long_rows, summaries, transitions


def pitch_distribution_change(notes: list[Note], start: float, end: float, k: int) -> list[float]:
    from midi_symmetry.form import chroma_windows

    chroma = chroma_windows(notes, start, end, k)
    ready = [l1_normalize([max(0.0, x) for x in v]) for v in chroma]
    out = [0.0]
    for i in range(1, len(ready)):
        out.append(clamp01_local(1.0 - max(0.0, cosine_similarity(ready[i], ready[i - 1]))))
    return out


def clamp01_local(value: float) -> float:
    return 0.0 if value < 0 else 1.0 if value > 1 else value
