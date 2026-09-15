"""Window-size, quantization, and drum/polyphony sensitivity (no production changes)."""

from __future__ import annotations

from typing import Any

from midi_symmetry.events import breaking_strength_stats, local_breaking_series
from midi_symmetry.form import (
    best_lag_similarity,
    chroma_windows,
    notes_by_onset_window,
    palindrome_similarity,
    repetition_similarity,
    ternary_similarity,
)
from midi_symmetry.mathutil import circular_reflection_break, circular_rotation_break
from midi_symmetry.notes import Note, melody_contour
from midi_symmetry.pitch import retrograde_break, retrograde_inversion_break
from midi_symmetry.rhythm import beat_class_histogram
from midi_symmetry.validation.constants import (
    DRUM_MODES,
    ONSET_QUANTIZE,
    QUANTIZATION_BINS,
    WINDOW_SCALES_BARS,
)
from midi_symmetry.validation.notesutil import drums_only, melody_only, pitched_only
from midi_symmetry.validation.scoring import score_notes
from midi_symmetry.windows import build_windows


def _span(notes: list[Note]) -> tuple[float, float]:
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    if end <= start:
        end = start + 1.0
    return start, end


def windows_for_bars(
    notes: list[Note],
    bars_per_window: int,
    *,
    beats_per_bar: float = 4.0,
) -> list[dict[str, Any]]:
    start, end = _span(notes)
    width = bars_per_window * beats_per_bar
    k = max(2, int(round((end - start) / width)))
    return build_windows(notes, beats_per_bar=beats_per_bar, start=start, end=end, n_windows=k)


def form_at_k(notes: list[Note], k: int) -> dict[str, float]:
    start, end = _span(notes)
    features = chroma_windows(notes, start, end, k)
    rep = repetition_similarity(features)
    pal = palindrome_similarity(features)
    aba = ternary_similarity(features)
    lag, _ = best_lag_similarity(features)
    series = local_breaking_series(notes, features, start, end, 4.0)
    events = breaking_strength_stats(series)
    return {
        "n_windows": float(k),
        "temporal_phrase_reflection_symmetry": pal,
        "repetition_self_similarity": max(rep, aba, lag),
        "average_breaking_strength": float(events["average_breaking_strength"]),
        "maximum_breaking_strength": float(events["maximum_breaking_strength"]),
        "n_major_breaking_events": float(events["n_major_breaking_events"]),
    }


def window_sensitivity_rows(
    named_notes: dict[str, list[Note]],
    *,
    beats_per_bar: float = 4.0,
    scales: tuple[int, ...] = WINDOW_SCALES_BARS,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for name, notes in named_notes.items():
        if len(notes) < 2:
            continue
        start, end = _span(notes)
        duration_bars = (end - start) / beats_per_bar
        for bars in scales:
            width = bars * beats_per_bar
            k = max(2, int(round((end - start) / width)))
            form = form_at_k(notes, k)
            windows = build_windows(notes, beats_per_bar=beats_per_bar, start=start, end=end, n_windows=k)
            peak = max(windows, key=lambda r: r["contextual_breaking"]) if windows else None
            rows.append(
                {
                    "source": name,
                    "bars_per_window": bars,
                    "n_windows": k,
                    "duration_bars": duration_bars,
                    "fixed_window_mapping": f"{bars} bars ≈ {width:.1f} beats; K=round(duration/{width:.1f})={k}",
                    "temporal_phrase_reflection_symmetry": form["temporal_phrase_reflection_symmetry"],
                    "repetition_self_similarity": form["repetition_self_similarity"],
                    "average_breaking_strength": form["average_breaking_strength"],
                    "maximum_breaking_strength": form["maximum_breaking_strength"],
                    "n_major_breaking_events": form["n_major_breaking_events"],
                    "contextual_breaking_mean": (
                        sum(w["contextual_breaking"] for w in windows) / len(windows) if windows else None
                    ),
                    "contextual_breaking_max": peak["contextual_breaking"] if peak else None,
                    "strongest_event_window": peak["window_index"] if peak else None,
                    "strongest_event_frac": (
                        (peak["window_index"] + 0.5) / k if peak else None
                    ),
                    "mean_rhythm_window_symmetry": (
                        sum(w["rhythm_symmetry"] for w in windows) / len(windows) if windows else None
                    ),
                    "mean_pitch_window_symmetry": (
                        sum(w["pitch_symmetry"] for w in windows) / len(windows) if windows else None
                    ),
                }
            )
    return rows


def quantization_rows(
    named_notes: dict[str, list[Note]],
    *,
    beats_per_bar: float = 4.0,
    bins_list: tuple[int, ...] = QUANTIZATION_BINS,
    onset_list: tuple[float, ...] = ONSET_QUANTIZE,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for name, notes in named_notes.items():
        if not notes:
            continue
        for bins in bins_list:
            hist = beat_class_histogram(notes, beats_per_bar=beats_per_bar, bins=bins)
            rot, rot_s = circular_rotation_break(hist)
            ref, ref_a = circular_reflection_break(hist)
            rows.append(
                {
                    "source": name,
                    "kind": "beat_class_bins",
                    "resolution": bins,
                    "rhythmic_rotational_symmetry": 1.0 - rot,
                    "rhythmic_reflection_symmetry": 1.0 - ref,
                    "best_rotation_shift": rot_s,
                    "best_reflection_axis": ref_a,
                    "n_nonzero_bins": sum(1 for x in hist if x > 0),
                    "n_notes": len(notes),
                }
            )
        for q in onset_list:
            contour = melody_contour(notes, quantize=q)
            retro = retrograde_break(contour)
            ri = retrograde_inversion_break(contour)
            rows.append(
                {
                    "source": name,
                    "kind": "onset_quantize",
                    "resolution": q,
                    "sequential_contour_symmetry": 1.0 - min(retro, ri),
                    "melodic_retrograde_break": retro,
                    "melodic_ri_break": ri,
                    "contour_length": len(contour),
                    "n_notes": len(notes),
                }
            )
    return rows


def drum_polyphony_rows(named_notes: dict[str, list[Note]]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for name, notes in named_notes.items():
        variants: dict[str, list[Note]] = {
            "pitched_plus_drums": list(notes),
            "pitched_only": pitched_only(notes),
            "drums_only": drums_only(notes),
            "all_voices": pitched_only(notes),
            "melody_highest": melody_only(notes),
        }
        for mode, subset in variants.items():
            family = "drum" if mode in DRUM_MODES else "polyphony"
            if not subset:
                rows.append(
                    {
                        "source": name,
                        "mode": mode,
                        "family": family,
                        "n_notes": 0,
                        "empty": True,
                    }
                )
                continue
            scored = score_notes(subset)
            row = {
                "source": name,
                "mode": mode,
                "family": family,
                "n_notes": len(subset),
                "n_pitched": sum(1 for n in subset if not n.is_drum),
                "n_drum": sum(1 for n in subset if n.is_drum),
                "empty": False,
                "overall_rhythmic_symmetry": scored.get("overall_rhythmic_symmetry"),
                "overall_pitch_symmetry": scored.get("overall_pitch_symmetry"),
                "rhythmic_rotational_symmetry": scored.get("rhythmic_rotational_symmetry"),
                "rhythmic_reflection_symmetry": scored.get("rhythmic_reflection_symmetry"),
                "pitch_transpositional_symmetry": scored.get("pitch_transpositional_symmetry"),
                "pitch_inversion_symmetry": scored.get("pitch_inversion_symmetry"),
                "repetition_self_similarity": scored.get("repetition_self_similarity"),
                "combined_rhythm_pitch_breaking": scored.get("combined_rhythm_pitch_breaking"),
                "contextual_breaking_mean": scored.get("contextual_breaking_mean"),
            }
            rows.append(row)
    return rows


def add_drums(notes: list[Note], *, pattern: str = "backbeat") -> list[Note]:
    """Attach a GM drum track so drum/polyphony modes are non-empty."""
    if not notes:
        return notes
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    drums: list[Note] = []
    t = start
    while t < end:
        # Kick on 1, snare on 3 (channel 9).
        drums.append(Note(pitch=36, onset=t, duration=0.2, velocity=100, channel=9))
        drums.append(Note(pitch=38, onset=t + 2.0, duration=0.2, velocity=90, channel=9))
        t += 4.0
    return sorted(notes + drums, key=lambda n: (n.onset, n.channel, n.pitch))
