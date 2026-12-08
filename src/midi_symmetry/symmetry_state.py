"""Time-local symmetry STATE and factorized transitions (prototype).

Not a song-level “how much symmetry” score. Each window carries an
interpretable vector ``S_t`` and a soft multi-label of *active*
symmetries/transforms. Occupation and continuation transitions are reported
separately as establishment, set-membership, and raw-fit score changes.

``transition_type``, ``from_g``, and ``to_g`` remain as legacy compatibility
fields. Their continuation-first/occupation-override projection is not the
scientific transition definition. ``R_s`` / ``P_s`` / mean-of-priors ``B_t``
are not used as the primary object. Thresholds below are documented defaults,
not fitted to labels.
"""

from __future__ import annotations

from math import ceil, isfinite, nextafter
from numbers import Integral, Real
from typing import Any, Sequence

from midi_symmetry.contextual import predicted_distance
from midi_symmetry.form import chroma_windows, notes_by_onset_window
from midi_symmetry.group_actions import _best_reflection, _best_rotation, _energy, _ready
from midi_symmetry.mathutil import (
    circular_reflection_break,
    circular_rotation_break,
    clamp01,
    cosine_similarity,
    l1_normalize,
)
from midi_symmetry.notes import Note, unique_onsets
from midi_symmetry.pitch import align_melodic_transform, pitch_class_sequence, pitch_score
from midi_symmetry.predict import periodicity_lag_detail
from midi_symmetry.rhythm import BEAT_CLASS_BINS, beat_class_histogram, ioi_palindrome_break
from midi_symmetry.thresholds import (
    ACTIVE_MIN,
    AMBIGUITY_FLOOR,
    AMBIGUITY_GAP,
    BROKEN_MAX,
    CONFIDENCE_GATE,
    PERSISTENCE_MIN,
    RECOVERY_HORIZON,
    WEAK_DROP,
)

STATE_N_WINDOWS = 8
MAX_STATE_WINDOWS = 128
MELODIC_CONFIDENCE_MIN = 0.50
RHYTHM_BIN_CHOICES = (BEAT_CLASS_BINS, 48)

STATE_GROUPS = (
    "rotation",
    "reflection",
    "repetition",
    "transposition",
    "inversion",
)

OCCUPY_GROUPS = ("rotation", "reflection")
CONTINUATION_GROUPS = ("repetition", "transposition", "inversion")

TRANSITION_TYPES = (
    "preservation",
    "weakening",
    "breaking",
    "transform",
    "new_established",
    "unestablished",
)


def _span(notes: Sequence[Note]) -> tuple[float, float]:
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    if end <= start:
        end = start + 1.0
    return start, end


def _sim(a: Sequence[float], b: Sequence[float]) -> float:
    if not a or not b or _energy(a) <= 0 or _energy(b) <= 0:
        return 0.0
    return clamp01(max(0.0, cosine_similarity(_ready(a), _ready(b))))


def _support_reason(checks: Sequence[tuple[str, bool]]) -> str:
    failed = [name for name, passed in checks if not passed]
    return "eligible" if not failed else "ineligible:" + ",".join(failed)


def _pitched_chroma_support(
    notes: Sequence[Note],
    start: float,
    end: float,
) -> tuple[float, int]:
    """Return pitched chroma energy and occupied PCs overlapping a window."""
    chroma = [0.0] * 12
    for note in notes:
        if note.is_drum:
            continue
        overlap = min(note.offset, end) - max(note.onset, start)
        if overlap > 0:
            chroma[note.pitch_class] += overlap * (note.velocity / 127.0)
    return float(sum(chroma)), sum(value > 0 for value in chroma)


def _repetition_support(
    prev: dict[str, Any],
    curr: dict[str, Any],
) -> tuple[bool, str]:
    checks = (
        ("prior_pitched_chroma_energy", float(prev.get("pitched_chroma_energy", 0)) > 0),
        ("current_pitched_chroma_energy", float(curr.get("pitched_chroma_energy", 0)) > 0),
        ("prior_pitched_attacks", int(prev.get("n_pitched_attacks", 0)) >= 2),
        ("current_pitched_attacks", int(curr.get("n_pitched_attacks", 0)) >= 2),
    )
    return all(passed for _name, passed in checks), _support_reason(checks)


def _transform_support(
    source: str,
    alignment: dict[str, Any],
    prev: dict[str, Any],
    curr: dict[str, Any],
    *,
    melodic_confidence_min: float = MELODIC_CONFIDENCE_MIN,
) -> tuple[bool, str]:
    if source == "melody":
        n = int(alignment["n"])
        confidence = float(alignment["confidence"])
        checks = (
            ("alignment_n", n >= 3),
            ("alignment_confidence", confidence >= melodic_confidence_min),
            ("exact_matches", n * confidence >= 2),
        )
    elif source == "chroma":
        checks = (
            ("prior_pitched_chroma_energy", float(prev.get("pitched_chroma_energy", 0)) > 0),
            ("current_pitched_chroma_energy", float(curr.get("pitched_chroma_energy", 0)) > 0),
            ("prior_occupied_pitch_classes", int(prev.get("n_occupied_pitch_classes", 0)) >= 3),
            ("current_occupied_pitch_classes", int(curr.get("n_occupied_pitch_classes", 0)) >= 3),
        )
    else:
        checks = (("score_source", False),)
    return all(passed for _name, passed in checks), _support_reason(checks)


def _support_first_candidate(
    melodic_fit: float,
    chroma_fit: float,
    melodic_supported: bool,
    chroma_supported: bool,
) -> tuple[float, str]:
    """Policy-B diagnostic: best raw candidate among independently supported sources."""
    candidates = [
        (float(melodic_fit), "melody", bool(melodic_supported)),
        (float(chroma_fit), "chroma", bool(chroma_supported)),
    ]
    supported = [candidate for candidate in candidates if candidate[2]]
    if not supported:
        return 0.0, "none"
    fit, source, _eligible = max(supported, key=lambda candidate: candidate[0])
    if fit <= 0:
        return 0.0, "none"
    return fit, source


def _source_support_summary(
    melodic_supported: bool,
    melodic_reason: str,
    chroma_supported: bool,
    chroma_reason: str,
) -> tuple[bool, str, str]:
    """Summarize independently evaluated Policy-B source support."""
    eligible = [
        source
        for source, supported in (
            ("melody", melodic_supported),
            ("chroma", chroma_supported),
        )
        if supported
    ]
    if eligible:
        sources = ",".join(eligible)
        return True, f"eligible:{sources}", sources
    return (
        False,
        f"ineligible:melody({melodic_reason}),chroma({chroma_reason})",
        "none",
    )


def _window_occupy(
    notes: list[Note], beats_per_bar: float, rhythm_bins: int = BEAT_CLASS_BINS,
) -> dict[str, Any]:
    """Within-window necklace / contour occupation scores."""
    hist = beat_class_histogram(notes, beats_per_bar=beats_per_bar, bins=rhythm_bins)
    rhythm_energy = float(sum(hist))
    n_onsets = len(unique_onsets(notes))
    n_beat_classes = sum(value > 0 for value in hist)
    support_checks = (
        ("rhythm_energy", rhythm_energy > 0),
        ("distinct_onsets", n_onsets >= 3),
        ("occupied_beat_classes", n_beat_classes >= 3),
    )
    occupy_supported = all(passed for _name, passed in support_checks)
    empty = {
        "S_rotation": 1.0 if not notes else 0.0,
        "S_reflection": 1.0 if not notes else 0.0,
        "rotation_offset": 0,
        "reflection_axis": 0,
        "S_ioi_palindrome": 1.0 if not notes else 0.0,
        "S_pc_transposition_distribution": 1.0 if not notes else 0.0,
        "S_pc_inversion_distribution": 1.0 if not notes else 0.0,
        "n_notes": len(notes),
        "n_pitched": sum(1 for n in notes if not n.is_drum),
        "rhythm_energy": rhythm_energy,
        "n_distinct_onsets": n_onsets,
        "n_occupied_beat_classes": n_beat_classes,
        "rotation_support_eligible": occupy_supported,
        "rotation_support_reason": _support_reason(support_checks),
        "reflection_support_eligible": occupy_supported,
        "reflection_support_reason": _support_reason(support_checks),
    }
    if not notes:
        return empty
    rot_res, rot_s = circular_rotation_break(hist)
    ref_res, ref_a = circular_reflection_break(hist)
    pitch = pitch_score(notes)
    return {
        "S_rotation": float(1.0 - rot_res),
        "S_reflection": float(1.0 - ref_res),
        "rotation_offset": int(rot_s),
        "reflection_axis": int(ref_a),
        "S_ioi_palindrome": float(1.0 - ioi_palindrome_break(notes)),
        "S_pc_transposition_distribution": float(pitch["transpositional_symmetry"]),
        "S_pc_inversion_distribution": float(pitch["inversion_symmetry"]),
        "n_notes": len(notes),
        "n_pitched": sum(1 for n in notes if not n.is_drum),
        "rhythm_energy": rhythm_energy,
        "n_distinct_onsets": n_onsets,
        "n_occupied_beat_classes": n_beat_classes,
        "rotation_support_eligible": occupy_supported,
        "rotation_support_reason": _support_reason(support_checks),
        "reflection_support_eligible": occupy_supported,
        "reflection_support_reason": _support_reason(support_checks),
    }


def _continuation(
    prev: dict[str, Any] | None,
    curr: dict[str, Any],
    *,
    melodic_confidence_min: float = MELODIC_CONFIDENCE_MIN,
) -> dict[str, Any]:
    """How W_t continues W_{t-1}: score, params, error per group."""
    blank = {
        "S_repetition": 0.0,
        "S_transposition": 0.0,
        "S_inversion": 0.0,
        "S_rotation_step": 0.0,
        "S_reflection_step": 0.0,
        "repetition_error": 1.0,
        "transposition_k": None,
        "transposition_n": 0,
        "transposition_confidence": 0.0,
        "inversion_axis": None,
        "inversion_n": 0,
        "inversion_confidence": 0.0,
        "rotation_step_offset": None,
        "reflection_step_axis": None,
        "source_transposition": "none",
        "source_inversion": "none",
        "previous_window_error": 1.0,
        "repetition_support_eligible": False,
        "repetition_support_reason": "ineligible:no_previous_window",
        "repetition_support_prior_pitched_chroma_energy": 0.0,
        "repetition_support_current_pitched_chroma_energy": float(curr.get("pitched_chroma_energy", 0)),
        "repetition_support_prior_pitched_attacks": 0,
        "repetition_support_current_pitched_attacks": int(curr.get("n_pitched_attacks", 0)),
        "transposition_support_eligible": False,
        "transposition_support_reason": "ineligible:no_previous_window",
        "transposition_support_source": "none",
        "transposition_support_alignment_n": 0,
        "transposition_support_alignment_confidence": 0.0,
        "transposition_support_exact_matches": 0.0,
        "transposition_melodic_support_eligible": False,
        "transposition_melodic_support_reason": "ineligible:no_previous_window",
        "transposition_chroma_support_eligible": False,
        "transposition_chroma_support_reason": "ineligible:no_previous_window",
        "transposition_activation_fit": 0.0,
        "transposition_activation_source": "none",
        "inversion_support_eligible": False,
        "inversion_support_reason": "ineligible:no_previous_window",
        "inversion_support_source": "none",
        "inversion_support_alignment_n": 0,
        "inversion_support_alignment_confidence": 0.0,
        "inversion_support_exact_matches": 0.0,
        "inversion_melodic_support_eligible": False,
        "inversion_melodic_support_reason": "ineligible:no_previous_window",
        "inversion_chroma_support_eligible": False,
        "inversion_chroma_support_reason": "ineligible:no_previous_window",
        "inversion_activation_fit": 0.0,
        "inversion_activation_source": "none",
        "support_prior_occupied_pitch_classes": 0,
        "support_current_occupied_pitch_classes": int(curr.get("n_occupied_pitch_classes", 0)),
    }
    if prev is None:
        return blank
    rep_r = _sim(prev["rhythm"], curr["rhythm"])
    rep_c = _sim(prev["chroma"], curr["chroma"])
    rot_off, rot_fit = _best_rotation(_ready(prev["rhythm"]), _ready(curr["rhythm"])) if _energy(prev["rhythm"]) and _energy(curr["rhythm"]) else (None, -1.0)
    ref_ax, ref_fit = _best_reflection(_ready(prev["rhythm"]), _ready(curr["rhythm"])) if _energy(prev["rhythm"]) and _energy(curr["rhythm"]) else (None, -1.0)
    tr_k, tr_fit = _best_rotation(_ready(prev["chroma"]), _ready(curr["chroma"])) if _energy(prev["chroma"]) and _energy(curr["chroma"]) else (None, -1.0)
    inv_a, inv_fit = _best_reflection(_ready(prev["chroma"]), _ready(curr["chroma"])) if _energy(prev["chroma"]) and _energy(curr["chroma"]) else (None, -1.0)

    mx = pitch_class_sequence(prev["notes"])
    my = pitch_class_sequence(curr["notes"])
    mel_t = align_melodic_transform(mx, my, kind="transpose", allow_identity=True)
    mel_i = align_melodic_transform(mx, my, kind="invert", allow_identity=True)

    # Identity continuation is repetition, not transposition.
    seq_t = float(mel_t["score"]) if int(mel_t["parameter"]) != 0 else 0.0
    seq_t_conf = float(mel_t["confidence"]) if int(mel_t["parameter"]) != 0 else 0.0
    chroma_t = float(clamp01(max(0.0, tr_fit))) if tr_k not in (None, 0) else 0.0
    if seq_t >= chroma_t:
        t_score, t_src, t_k = seq_t, "melody", int(mel_t["parameter"]) if seq_t > 0 else None
        t_conf = seq_t_conf
    else:
        t_score, t_src, t_k = chroma_t, "chroma", int(tr_k) if chroma_t > 0 else None
        t_conf = chroma_t

    seq_i = float(mel_i["score"])
    chroma_i = float(clamp01(max(0.0, inv_fit)))
    if seq_i >= chroma_i:
        i_score, i_src, i_ax = seq_i, "melody", int(mel_i["parameter"])
        i_conf = float(mel_i["confidence"])
    else:
        i_score, i_src, i_ax = chroma_i, "chroma", int(inv_a) if inv_a is not None else 0
        i_conf = chroma_i

    rot_score = float(clamp01(max(0.0, rot_fit))) if rot_off not in (None, 0) else 0.0
    ref_score = float(clamp01(max(0.0, ref_fit)))
    repetition = float(rep_c)
    rhythm_repeat = float(rep_r)

    repetition_supported, repetition_support_reason = _repetition_support(prev, curr)
    t_mel_supported, t_mel_reason = _transform_support(
        "melody", mel_t, prev, curr, melodic_confidence_min=melodic_confidence_min,
    )
    t_chroma_supported, t_chroma_reason = _transform_support("chroma", mel_t, prev, curr)
    i_mel_supported, i_mel_reason = _transform_support(
        "melody", mel_i, prev, curr, melodic_confidence_min=melodic_confidence_min,
    )
    i_chroma_supported, i_chroma_reason = _transform_support("chroma", mel_i, prev, curr)
    t_activation_fit, t_activation_source = _support_first_candidate(
        seq_t,
        chroma_t,
        t_mel_supported,
        t_chroma_supported,
    )
    i_activation_fit, i_activation_source = _support_first_candidate(
        seq_i,
        chroma_i,
        i_mel_supported,
        i_chroma_supported,
    )
    t_supported, t_support_reason, t_support_sources = _source_support_summary(
        t_mel_supported,
        t_mel_reason,
        t_chroma_supported,
        t_chroma_reason,
    )
    i_supported, i_support_reason, i_support_sources = _source_support_summary(
        i_mel_supported,
        i_mel_reason,
        i_chroma_supported,
        i_chroma_reason,
    )

    return {
        "S_repetition": float(repetition),
        "S_rhythm_repeat": float(rhythm_repeat),
        "S_transposition": float(t_score),
        "S_inversion": float(i_score),
        "S_rotation_step": float(rot_score),
        "S_reflection_step": float(ref_score),
        "repetition_error": float(1.0 - repetition),
        "transposition_k": t_k,
        "transposition_n": int(mel_t["n"]),
        "transposition_confidence": float(t_conf),
        "inversion_axis": i_ax,
        "inversion_n": int(mel_i["n"]),
        "inversion_confidence": float(i_conf),
        "rotation_step_offset": int(rot_off) if rot_off is not None else None,
        "reflection_step_axis": int(ref_ax) if ref_ax is not None else None,
        "source_transposition": t_src,
        "source_inversion": i_src,
        "previous_window_error": float(1.0 - repetition),
        "melody_k0_score": float(mel_t["score"]) if int(mel_t["parameter"]) == 0 else 0.0,
        "repetition_support_eligible": repetition_supported,
        "repetition_support_reason": repetition_support_reason,
        "repetition_support_prior_pitched_chroma_energy": float(prev.get("pitched_chroma_energy", 0)),
        "repetition_support_current_pitched_chroma_energy": float(curr.get("pitched_chroma_energy", 0)),
        "repetition_support_prior_pitched_attacks": int(prev.get("n_pitched_attacks", 0)),
        "repetition_support_current_pitched_attacks": int(curr.get("n_pitched_attacks", 0)),
        "transposition_support_eligible": t_supported,
        "transposition_support_reason": t_support_reason,
        "transposition_support_source": t_support_sources,
        "transposition_support_alignment_n": int(mel_t["n"]),
        "transposition_support_alignment_confidence": float(mel_t["confidence"]),
        "transposition_support_exact_matches": float(int(mel_t["n"]) * float(mel_t["confidence"])),
        "transposition_melodic_support_eligible": t_mel_supported,
        "transposition_melodic_support_reason": t_mel_reason,
        "transposition_chroma_support_eligible": t_chroma_supported,
        "transposition_chroma_support_reason": t_chroma_reason,
        "transposition_activation_fit": t_activation_fit,
        "transposition_activation_source": t_activation_source,
        "inversion_support_eligible": i_supported,
        "inversion_support_reason": i_support_reason,
        "inversion_support_source": i_support_sources,
        "inversion_support_alignment_n": int(mel_i["n"]),
        "inversion_support_alignment_confidence": float(mel_i["confidence"]),
        "inversion_support_exact_matches": float(int(mel_i["n"]) * float(mel_i["confidence"])),
        "inversion_melodic_support_eligible": i_mel_supported,
        "inversion_melodic_support_reason": i_mel_reason,
        "inversion_chroma_support_eligible": i_chroma_supported,
        "inversion_chroma_support_reason": i_chroma_reason,
        "inversion_activation_fit": i_activation_fit,
        "inversion_activation_source": i_activation_source,
        "support_prior_occupied_pitch_classes": int(prev.get("n_occupied_pitch_classes", 0)),
        "support_current_occupied_pitch_classes": int(curr.get("n_occupied_pitch_classes", 0)),
    }


def _soft_actives(
    scores: dict[str, float],
    support: dict[str, bool] | None = None,
    *,
    active_min: float | None = None,
) -> tuple[list[str], str, bool, str]:
    """Soft multi-label: raw fit threshold plus explicit support eligibility."""
    support = support or {group: True for group in scores}
    ranked = sorted(
        ((group, score) for group, score in scores.items() if support.get(group, False)),
        key=lambda kv: -kv[1],
    )
    cutoff = ACTIVE_MIN if active_min is None else active_min
    ambiguity_floor = AMBIGUITY_FLOOR if active_min is None else round(cutoff - 0.05, 12)
    actives = [g for g, s in ranked if s >= cutoff]
    if not ranked or ranked[0][1] < cutoff:
        return [], "none", False, ""
    top_g, top_s = ranked[0]
    ambiguous = False
    competitor = ""
    if len(ranked) > 1 and (top_s - ranked[1][1]) < AMBIGUITY_GAP and ranked[1][1] >= ambiguity_floor:
        ambiguous = True
        competitor = ranked[1][0]
    return actives, top_g, ambiguous, competitor


def _transition_type(
    prior: list[str],
    current: list[str],
    prior_scores: dict[str, float],
    current_scores: dict[str, float],
) -> tuple[str, str, str]:
    """Return the legacy compatibility projection ``(type, from_g, to_g)``.

    This single-label, order-sensitive projection does not define the new
    factorized transition semantics.
    """
    prior_set, cur_set = set(prior), set(current)
    if not prior_set and not cur_set:
        return "unestablished", "none", "none"
    if not prior_set and cur_set:
        return "new_established", "none", current[0]
    if prior_set and not cur_set:
        return "breaking", prior[0] if prior else "none", "none"
    # Both nonempty.
    dropped = [g for g in prior if g not in cur_set]
    gained = [g for g in current if g not in prior_set]
    shared = [g for g in current if g in prior_set]
    if dropped and gained:
        return "transform", dropped[0], gained[0]
    if gained and not dropped:
        return "new_established", prior[0] if prior else "none", gained[0]
    if dropped and not gained:
        return "breaking", dropped[0], "none"
    # Same set: preservation vs weakening.
    if shared:
        g = shared[0]
        drop = float(prior_scores.get(g, 0.0)) - float(current_scores.get(g, 0.0))
        if drop >= WEAK_DROP:
            return "weakening", g, g
        return "preservation", g, g
    return "unestablished", "none", "none"


def _gated(score: float, confidence: float | None) -> float:
    """Activation belief: a high fit with low exact-match confidence is not active g."""
    s = float(score or 0.0)
    if confidence is None:
        return s
    c = float(confidence)
    if c >= CONFIDENCE_GATE:
        return s
    return s * c


def _cont_map(row: dict[str, Any]) -> dict[str, float]:
    """Legacy confidence-gated continuation values used by B_g diagnostics."""
    return {
        "repetition": float(row.get("S_repetition") or 0.0),
        "transposition": _gated(row.get("S_transposition") or 0.0, row.get("transposition_confidence")),
        "inversion": _gated(row.get("S_inversion") or 0.0, row.get("inversion_confidence")),
    }


def _raw_cont_map(row: dict[str, Any]) -> dict[str, float]:
    """Scientific continuation fits, before support or compatibility gating."""
    return {
        "repetition": float(row.get("S_repetition") or 0.0),
        "transposition": float(row.get("S_transposition") or 0.0),
        "inversion": float(row.get("S_inversion") or 0.0),
    }


def _activation_cont_map(row: dict[str, Any]) -> dict[str, float]:
    """Policy-B continuation fits selected only among supported sources."""
    return {
        "repetition": float(row.get("S_repetition") or 0.0),
        "transposition": float(row.get("transposition_activation_fit") or 0.0),
        "inversion": float(row.get("inversion_activation_fit") or 0.0),
    }


def _occupy_map(row: dict[str, Any]) -> dict[str, float]:
    """How the window occupies necklace states (not a continuation)."""
    return {
        "rotation": float(row.get("S_rotation") or 0.0),
        "reflection": float(row.get("S_reflection") or 0.0),
    }


def _factorized_transition(
    prefix: str,
    groups: tuple[str, ...],
    prior: list[str],
    current: list[str],
    prior_scores: dict[str, float] | None,
    current_scores: dict[str, float],
    *,
    observed: bool = True,
) -> dict[str, Any]:
    """Describe one block using set changes and continuous raw-fit deltas."""
    if not observed:
        prior_set: set[str] = set()
        current_set: set[str] = set()
        kept: set[str] = set()
        lost: set[str] = set()
        gained: set[str] = set()
        first = False
        establishment = "unobserved"
        membership = "unobserved"
    elif prior_scores is None:
        # First observation has no set transition. In particular, its current
        # members are not gains from an implicitly observed empty set.
        prior_set = set()
        current_set = set(current)
        kept = set()
        lost = set()
        gained = set()
        first = True
        establishment = "initial"
        membership = "initial"
    else:
        prior_set = set(prior)
        current_set = set(current)
        kept = prior_set & current_set
        lost = prior_set - current_set
        gained = current_set - prior_set
        first = False
        if not prior_set and not current_set:
            establishment = "unestablished"
        elif not prior_set:
            establishment = "newly_established"
        elif not current_set:
            establishment = "lost"
        else:
            establishment = "remains_established"

        if not lost and not gained:
            membership = "none"
        elif not lost:
            membership = "expanded"
        elif not gained:
            membership = "contracted"
        elif kept:
            membership = "partial_reconfiguration"
        else:
            membership = "total_reconfiguration"

    def ordered(values: set[str]) -> str:
        return ",".join(group for group in groups if group in values)

    result: dict[str, Any] = {
        f"{prefix}_observed": observed,
        f"{prefix}_establishment_change": establishment,
        f"{prefix}_membership_change": membership,
        f"{prefix}_prior_groups": ordered(prior_set),
        f"{prefix}_current_groups": ordered(current_set),
        f"{prefix}_kept_groups": ordered(kept),
        f"{prefix}_lost_groups": ordered(lost),
        f"{prefix}_gained_groups": ordered(gained),
    }
    for group in groups:
        result[f"{prefix}_{group}_score_delta"] = (
            None
            if not observed or first
            else float(current_scores[group]) - float(prior_scores[group])
        )
    return result


def _score_map(row: dict[str, Any]) -> dict[str, float]:
    """Legacy values retained for conf_* and the unchanged B_g definition."""
    return {**_occupy_map(row), **_cont_map(row)}


def _support_map(row: dict[str, Any]) -> dict[str, bool]:
    return {
        group: bool(row.get(f"{group}_support_eligible", False))
        for group in STATE_GROUPS
    }


def validate_state_options(
    *,
    n_windows: int | None = None,
    window_beats: float | None = None,
    active_min: float | None = None,
    melodic_confidence_min: float = MELODIC_CONFIDENCE_MIN,
    rhythm_bins: int = BEAT_CLASS_BINS,
) -> None:
    if n_windows is not None and window_beats is not None:
        raise ValueError("Choose a window count or a fixed window length.")
    if n_windows is not None and (
        not isinstance(n_windows, Integral) or not 2 <= n_windows <= MAX_STATE_WINDOWS
    ):
        raise ValueError(f"Window count must be a whole number from 2 to {MAX_STATE_WINDOWS}.")
    if window_beats is not None and (
        not isinstance(window_beats, Real) or not isfinite(window_beats) or window_beats <= 0
    ):
        raise ValueError("Fixed window length must be a positive number of quarter-note beats.")
    cutoff = ACTIVE_MIN if active_min is None else active_min
    for label, minimum in (("Activation cutoff", cutoff), ("Melodic confidence minimum", melodic_confidence_min)):
        if not isinstance(minimum, Real) or not 0 <= minimum <= 1:
            raise ValueError(f"{label} must be from 0 to 1.")
    if not isinstance(rhythm_bins, Integral) or rhythm_bins not in RHYTHM_BIN_CHOICES:
        raise ValueError("Rhythmic bin count must be 16 or 48.")


def _state_window_grid(
    start: float, end: float, n_windows: int | None, window_beats: float | None,
) -> tuple[int, float]:
    if window_beats is None:
        return n_windows if n_windows is not None else STATE_N_WINDOWS, end
    # Move one floating-point step down to avoid a near-zero tail when the
    # quotient rounds just above an integer. Reject selections at finer scales.
    quotient = nextafter((end - start) / window_beats, 0.0)
    if quotient > MAX_STATE_WINDOWS:
        raise ValueError(
            f"Fixed window length would produce more than {MAX_STATE_WINDOWS} windows. Choose a longer length."
        )
    count = max(ceil(quotient), 1)
    # Existing helpers divide a regular grid. The padded tail contains no
    # MIDI signal, so its only effect is to preserve the requested grid width.
    return count, start + count * window_beats


def analyze_state_series(
    notes: Sequence[Note],
    *,
    beats_per_bar: float = 4.0,
    n_windows: int | None = None,
    song_id: str | None = None,
    window_beats: float | None = None,
    active_min: float | None = None,
    melodic_confidence_min: float = MELODIC_CONFIDENCE_MIN,
    rhythm_bins: int = BEAT_CLASS_BINS,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Return state and transition rows for an equal-count or fixed-beat grid."""
    validate_state_options(
        n_windows=n_windows, window_beats=window_beats, active_min=active_min,
        melodic_confidence_min=melodic_confidence_min, rhythm_bins=rhythm_bins,
    )
    notes = list(notes)
    if len(notes) < 2:
        return [], []
    start, end = _span(notes)
    k, grid_end = _state_window_grid(start, end, n_windows, window_beats)
    width = (grid_end - start) / k
    buckets = notes_by_onset_window(notes, start, grid_end, k)
    chroma = chroma_windows(notes, start, grid_end, k)
    payloads = []
    for i, bucket in enumerate(buckets):
        window_start = start + i * width
        window_end = end if window_beats is not None and i == k - 1 else start + (i + 1) * width
        pitched_energy, occupied_pitch_classes = _pitched_chroma_support(
            notes,
            window_start,
            window_end,
        )
        payloads.append(
            {
                "notes": bucket,
                "chroma": chroma[i],
                "rhythm": beat_class_histogram(bucket, beats_per_bar=beats_per_bar, bins=rhythm_bins),
                "start_time": window_start,
                "end_time": window_end,
                "pitched_chroma_energy": pitched_energy,
                "n_occupied_pitch_classes": occupied_pitch_classes,
                "n_pitched_attacks": sum(1 for note in bucket if not note.is_drum),
            }
        )

    states: list[dict[str, Any]] = []
    for t, cur in enumerate(payloads):
        occupy = _window_occupy(cur["notes"], beats_per_bar, rhythm_bins)
        prev = payloads[t - 1] if t else None
        step = _continuation(prev, cur, melodic_confidence_min=melodic_confidence_min)
        chroma_hist = [p["chroma"] for p in payloads[:t]]
        lag = periodicity_lag_detail(chroma_hist, cur["chroma"])
        note_d = abs(len(cur["notes"]) - (len(prev["notes"]) if prev else 0))
        onset_d = abs(
            len({round(n.onset, 5) for n in cur["notes"]})
            - (len({round(n.onset, 5) for n in prev["notes"]}) if prev else 0)
        )
        pitch_d = predicted_distance(cur["chroma"], prev["chroma"] if prev else None)
        chroma_mode = int(max(range(len(cur["chroma"])), key=lambda i: cur["chroma"][i])) if cur["chroma"] and max(cur["chroma"]) > 0 else None
        row = {
            "song_id": song_id,
            "window_index": t,
            "n_windows": k,
            "start_time": cur["start_time"],
            "end_time": cur["end_time"],
            **occupy,
            **step,
            "S_rotation": occupy["S_rotation"],
            "S_reflection": occupy["S_reflection"],
            "periodicity_lag": lag["lag"],
            "periodicity_lag_confidence": lag["lag_confidence"],
            "periodicity_lag_error": lag["prediction_error"],
            "periodicity_lag_is_one": lag["lag_is_one"],
            "periodicity_beats_previous": lag["beats_previous_window"],
            "periodicity_lag_margin": lag["lag_margin"],
            "note_density_change": float(note_d),
            "onset_density_change": float(onset_d),
            "pitch_distribution_change": float(pitch_d),
            "chroma_mode": chroma_mode,
            "pitched_chroma_energy": float(cur["pitched_chroma_energy"]),
            "n_occupied_pitch_classes": int(cur["n_occupied_pitch_classes"]),
            "n_pitched_attacks": int(cur["n_pitched_attacks"]),
        }
        scores = _score_map(row)
        support = _support_map(row)
        occupy = _occupy_map(row)
        activation_cont = _activation_cont_map(row)
        occ_act, occ_dom, occ_amb, occ_rival = _soft_actives(occupy, support, active_min=active_min)
        tr_act, tr_dom, tr_amb, tr_rival = _soft_actives(activation_cont, support, active_min=active_min)
        # Combined display: continuation first, then occupy. No forced winner.
        actives = list(dict.fromkeys(tr_act + occ_act))
        if tr_dom != "none":
            dominant, amb, rival = tr_dom, tr_amb, tr_rival
        else:
            dominant, amb, rival = occ_dom, occ_amb, occ_rival
        row["active_groups"] = ",".join(actives) if actives else ""
        row["occupy_actives"] = ",".join(occ_act)
        row["transform_actives"] = ",".join(tr_act)
        row["n_active"] = len(actives)
        row["dominant_g"] = dominant
        row["ambiguous"] = bool(amb or (len(tr_act) > 1))
        row["competitor_g"] = rival
        row["conf_rotation"] = scores["rotation"]
        row["conf_reflection"] = scores["reflection"]
        row["conf_repetition"] = scores["repetition"]
        row["conf_transposition"] = scores["transposition"]
        row["conf_inversion"] = scores["inversion"]
        # Transform-specific breaking: C from prior occupancy/continuation, D now.
        states.append(row)

    # Fill B_g,t using prior confidence × current deviation from that g.
    for t, row in enumerate(states):
        prev = states[t - 1] if t else None
        scores = _score_map(row)
        for g in STATE_GROUPS:
            if prev is None:
                c_g = 0.0
            else:
                c_g = float(_score_map(prev)[g])
            d_g = 1.0 - float(scores[g])
            row[f"C_{g}"] = c_g
            row[f"D_{g}"] = d_g
            row[f"B_{g}"] = float(clamp01(c_g * d_g))
        row["B_max"] = max(row[f"B_{g}"] for g in STATE_GROUPS)
        row["B_argmax"] = max(STATE_GROUPS, key=lambda g: row[f"B_{g}"])

    transitions = _build_transitions(states)
    return states, transitions


def _build_transitions(states: list[dict[str, Any]]) -> list[dict[str, Any]]:
    out = []
    for t, row in enumerate(states):
        prev = states[t - 1] if t else None
        prior_cont = (prev["transform_actives"].split(",") if prev and prev.get("transform_actives") else [])
        cur_cont = row["transform_actives"].split(",") if row.get("transform_actives") else []
        prior_occ = (prev["occupy_actives"].split(",") if prev and prev.get("occupy_actives") else [])
        cur_occ = row["occupy_actives"].split(",") if row.get("occupy_actives") else []
        prior_cont = [g for g in prior_cont if g]
        cur_cont = [g for g in cur_cont if g]
        prior_occ = [g for g in prior_occ if g]
        cur_occ = [g for g in cur_occ if g]
        prior_cs = _cont_map(prev) if prev else {g: 0.0 for g in CONTINUATION_GROUPS}
        cur_cs = _cont_map(row)
        factorized = {
            **_factorized_transition(
                "occupy",
                OCCUPY_GROUPS,
                prior_occ,
                cur_occ,
                _occupy_map(prev) if prev else None,
                _occupy_map(row),
            ),
            **_factorized_transition(
                "continuation",
                CONTINUATION_GROUPS,
                prior_cont if t > 1 else [],
                cur_cont if t > 0 else [],
                _raw_cont_map(prev) if t > 1 else None,
                _raw_cont_map(row),
                observed=t > 0,
            ),
        }
        # Everything from here through the override table is the unchanged
        # legacy compatibility projection, not the scientific result.
        ttype, g_from, g_to = _transition_type(prior_cont, cur_cont, prior_cs, cur_cs)
        occupy_type, occupy_from, occupy_to = _transition_type(
            prior_occ,
            cur_occ,
            _occupy_map(prev) if prev else {"rotation": 0.0, "reflection": 0.0},
            _occupy_map(row),
        )
        # Continuation-first, but occupy can still surface rotation↔reflection
        # even when continuation called the step a break / empty.
        if occupy_type == "transform" and ttype in {"preservation", "unestablished", "breaking"}:
            ttype, g_from, g_to = occupy_type, occupy_from, occupy_to
        elif ttype in {"preservation", "unestablished"} and occupy_type in {
            "transform",
            "breaking",
            "new_established",
        }:
            ttype, g_from, g_to = occupy_type, occupy_from, occupy_to
        prior_actives = list(dict.fromkeys(prior_cont + prior_occ))
        cur_actives = list(dict.fromkeys(cur_cont + cur_occ))
        prior_scores = {**(_occupy_map(prev) if prev else {}), **prior_cs}
        cur_scores = {**_occupy_map(row), **cur_cs}
        expected_g = prev["dominant_g"] if prev else "none"
        expected_score = float(prior_scores.get(expected_g, 0.0)) if expected_g not in (None, "", "none") else 0.0
        observed_score = float(cur_scores.get(expected_g, 0.0)) if expected_g not in (None, "", "none") else max(cur_scores.values() or [0.0])
        deviation = float(expected_score - observed_score) if expected_g not in (None, "", "none") else float(row.get("previous_window_error") or 0.0)
        # Recovery: broken g returns soon.
        recovery = None
        recovered = False
        material_recovered = False
        if ttype == "breaking" and g_from != "none":
            prior_mode = prev.get("chroma_mode") if prev else None
            for dt in range(1, RECOVERY_HORIZON + 1):
                if t + dt < len(states):
                    later = states[t + dt]["active_groups"].split(",") if states[t + dt]["active_groups"] else []
                    if g_from in later:
                        recovery = dt
                        recovered = True
                        material_recovered = prior_mode is not None and states[t + dt].get("chroma_mode") == prior_mode
                        break
        # Persistence of current dominant looking forward.
        persist = 1
        if row["dominant_g"] != "none":
            for dt in range(1, len(states) - t):
                if states[t + dt]["dominant_g"] == row["dominant_g"]:
                    persist += 1
                else:
                    break
        regime = persist >= PERSISTENCE_MIN and not recovered
        out.append(
            {
                "song_id": row.get("song_id"),
                "window_index": t,
                "start_time": row["start_time"],
                "end_time": row["end_time"],
                "prior_actives": ",".join(prior_actives),
                "current_actives": ",".join(cur_actives),
                "prior_dominant": prev["dominant_g"] if prev else "none",
                "current_dominant": row["dominant_g"],
                "prior_confidence": (max(prior_scores.values()) if prev else 0.0),
                "current_confidence": max(cur_scores.values()) if cur_scores else 0.0,
                "expected_continuation_g": expected_g,
                "expected_score": expected_score,
                "observed_score": observed_score,
                "deviation": deviation,
                **factorized,
                # Legacy compatibility fields. Keep the historical
                # continuation-first/occupation-override behavior unchanged.
                "transition_type": ttype,
                "from_g": g_from,
                "to_g": g_to,
                "ambiguous": row["ambiguous"],
                "competitor_g": row["competitor_g"],
                "transposition_k": row.get("transposition_k"),
                "inversion_axis": row.get("inversion_axis"),
                "rotation_offset": row.get("rotation_offset"),
                "reflection_axis": row.get("reflection_axis"),
                "rotation_step_offset": row.get("rotation_step_offset"),
                "periodicity_lag": row.get("periodicity_lag"),
                "periodicity_lag_confidence": row.get("periodicity_lag_confidence"),
                "periodicity_lag_error": row.get("periodicity_lag_error"),
                "previous_window_error": row.get("previous_window_error"),
                "prediction_error": row.get("repetition_error"),
                "B_rotation": row.get("B_rotation"),
                "B_reflection": row.get("B_reflection"),
                "B_repetition": row.get("B_repetition"),
                "B_transposition": row.get("B_transposition"),
                "B_inversion": row.get("B_inversion"),
                "B_max": row.get("B_max"),
                "B_argmax": row.get("B_argmax"),
                # These diagnostics still depend on legacy transition_type;
                # Step 11 intentionally does not redefine their semantics.
                "recovery_time": recovery,
                "recovered": recovered,
                "material_recovered": material_recovered,
                "state_persistence": persist,
                "regime_change": regime and ttype in {"transform", "new_established", "breaking"} and not material_recovered,
                "temporary_break": material_recovered,
                "note_density_change": row.get("note_density_change"),
                "onset_density_change": row.get("onset_density_change"),
                "pitch_distribution_change": row.get("pitch_distribution_change"),
                "n_active": row.get("n_active"),
            }
        )
    for i, row in enumerate(out):
        # break_duration is likewise a legacy transition_type diagnostic.
        if row["transition_type"] != "breaking":
            row["break_duration"] = 0
            continue
        dur = 0
        for later in out[i:]:
            if later["transition_type"] == "breaking":
                dur += 1
            else:
                break
        row["break_duration"] = dur
    return out


def summarize_transitions(rows: list[dict[str, Any]], source: str) -> dict[str, Any]:
    types = {k: 0 for k in TRANSITION_TYPES}
    for row in rows:
        types[row["transition_type"]] = types.get(row["transition_type"], 0) + 1
    return {
        "source": source,
        "n_windows": len(rows),
        **{f"n_{k}": v for k, v in types.items()},
        "n_ambiguous": sum(1 for r in rows if r.get("ambiguous")),
        "n_recovered": sum(1 for r in rows if r.get("recovered")),
        "n_regime": sum(1 for r in rows if r.get("regime_change")),
        "mean_B_max": (sum(float(r.get("B_max") or 0) for r in rows) / len(rows)) if rows else 0.0,
    }
