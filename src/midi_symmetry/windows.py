"""Time-window feature table per song.

Windows use the same equal-time cuts as form analysis (K in {4,6,8,9,12}
on the note span). Each row is one window of one MIDI file.

Rhythm/pitch *inside* a window are necklace symmetries only (beat-class
rotation+reflection; pitch-class transposition+inversion). Whole-piece
IOI palindrome and melody retrograde stay song-level — a 2-bar window
is too short for those to be stable.

Quantization: beat-class uses 16 bins in the bar; melody contour (song
level) quantizes onsets to 1/32 beat. Polyphony is preserved; the
pitch-class histogram is duration×velocity; drums are rhythm-only.
"""

from __future__ import annotations

from typing import Any, Sequence

from midi_symmetry.contextual import series_from_windows
from midi_symmetry.events import MAJOR_EVENT_THRESHOLD, internal_break, partner_similarity
from midi_symmetry.form import chroma_windows, choose_window_count, notes_by_onset_window
from midi_symmetry.mathutil import clamp01
from midi_symmetry.notes import Note
from midi_symmetry.pitch import pitch_class_break, pitch_transposition_break
from midi_symmetry.rhythm import beat_class_histogram, beat_class_break, beat_class_rotation_break

WINDOW_COLUMNS: tuple[str, ...] = (
    "song_id",
    "midi_path",
    "msd_track_id",
    "midi_md5",
    "window_index",
    "n_windows",
    "start_time",
    "end_time",
    "n_notes",
    "n_pitched",
    "rhythm_symmetry",
    "pitch_symmetry",
    "rhythm_breaking",
    "pitch_breaking",
    "rhythm_confidence",
    "pitch_confidence",
    "established_pattern_confidence",
    "rhythm_predicted_distance",
    "pitch_predicted_distance",
    "rhythm_contextual_breaking",
    "pitch_contextual_breaking",
    "contextual_breaking",
    "internal_mismatch",
)


def window_rhythm_symmetry(
    notes: Sequence[Note],
    beats_per_bar: float = 4.0,
) -> float:
    if not notes:
        return 1.0
    rot, _ = beat_class_rotation_break(list(notes), beats_per_bar=beats_per_bar)
    ref, _ = beat_class_break(list(notes), beats_per_bar=beats_per_bar)
    return (1.0 - rot + 1.0 - ref) / 2.0


def window_pitch_symmetry(notes: Sequence[Note]) -> float:
    pitched = [n for n in notes if not n.is_drum]
    if not pitched:
        return 1.0
    inv, _ = pitch_class_break(pitched)
    trans, _ = pitch_transposition_break(pitched)
    return (1.0 - inv + 1.0 - trans) / 2.0


def _span(notes: Sequence[Note]) -> tuple[float, float]:
    start = min(n.onset for n in notes)
    end = max(n.offset for n in notes)
    if end <= start:
        end = start + 1.0
    return start, end


def build_windows(
    notes: Sequence[Note],
    *,
    beats_per_bar: float = 4.0,
    start: float | None = None,
    end: float | None = None,
    n_windows: int | None = None,
    chroma: list[list[float]] | None = None,
    song_id: str | None = None,
    midi_path: str | None = None,
    msd_track_id: str | None = None,
    midi_md5: str | None = None,
) -> list[dict[str, Any]]:
    """Return one dict per equal-time window, with contextual breaking filled in."""
    if len(notes) < 2:
        return []
    if start is None or end is None:
        start, end = _span(notes)
    duration = end - start
    k = n_windows or choose_window_count(duration, beats_per_bar, len(notes))
    if k <= 0 or duration <= 0:
        return []
    width = duration / k
    buckets = notes_by_onset_window(notes, start, end, k)
    chroma = chroma if chroma is not None else chroma_windows(notes, start, end, k)
    rhythm_hists = [beat_class_histogram(bucket, beats_per_bar=beats_per_bar) for bucket in buckets]

    pitch_ctx = series_from_windows(chroma)
    rhythm_ctx = series_from_windows(rhythm_hists)

    rows: list[dict[str, Any]] = []
    for i, bucket in enumerate(buckets):
        w0 = start + i * width
        w1 = w0 + width
        r_sym = window_rhythm_symmetry(bucket, beats_per_bar=beats_per_bar)
        p_sym = window_pitch_symmetry(bucket)
        n_pitched = sum(1 for n in bucket if not n.is_drum)
        internal = internal_break(bucket, beats_per_bar)
        unmatched = 1.0 - partner_similarity(chroma, i)
        pc = pitch_ctx[i]
        rc = rhythm_ctx[i]
        c_combined = 0.5 * rc["established_pattern_confidence"] + 0.5 * pc["established_pattern_confidence"]
        b_combined = 0.5 * rc["contextual_breaking"] + 0.5 * pc["contextual_breaking"]
        rows.append(
            {
                "song_id": song_id,
                "midi_path": midi_path,
                "msd_track_id": msd_track_id,
                "midi_md5": midi_md5,
                "window_index": i,
                "n_windows": k,
                "start_time": w0,
                "end_time": w1,
                "n_notes": len(bucket),
                "n_pitched": n_pitched,
                "rhythm_symmetry": r_sym,
                "pitch_symmetry": p_sym,
                "rhythm_breaking": 1.0 - r_sym,
                "pitch_breaking": 1.0 - p_sym,
                "rhythm_confidence": rc["established_pattern_confidence"],
                "pitch_confidence": pc["established_pattern_confidence"],
                "established_pattern_confidence": c_combined,
                "rhythm_predicted_distance": rc["predicted_distance"],
                "pitch_predicted_distance": pc["predicted_distance"],
                "rhythm_contextual_breaking": rc["contextual_breaking"],
                "pitch_contextual_breaking": pc["contextual_breaking"],
                "contextual_breaking": clamp01(b_combined),
                "internal_mismatch": clamp01(0.5 * internal + 0.5 * unmatched),
                "threshold": MAJOR_EVENT_THRESHOLD,
            }
        )
    return rows
