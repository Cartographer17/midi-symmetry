"""Export one MIDI file to song, state, and transition tables.

This is a thin wrapper around the existing parsers and analyzers.
It does not reimplement symmetry formulas, Policy B, or Step 11.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Sequence

from midi_symmetry import __version__
from midi_symmetry.analyze import analyze_notes
from midi_symmetry.extract import flatten_song, song_fieldnames
from midi_symmetry.notes import MidiPerformance, parse_midi
from midi_symmetry.rhythm import BEAT_CLASS_BINS
from midi_symmetry.schema import EXTRACT_SCHEMA_VERSION, SCHEMA_VERSION
from midi_symmetry.symmetry_state import (
    MAX_STATE_WINDOWS,
    MELODIC_CONFIDENCE_MIN,
    RHYTHM_BIN_CHOICES,
    STATE_N_WINDOWS,
    analyze_state_series,
    validate_state_options,
)
from midi_symmetry.thresholds import ACTIVE_MIN, AMBIGUITY_GAP, BROKEN_MAX, WEAK_DROP
from midi_symmetry.timing import classify_timing_source, timing_note
from midi_symmetry.validation.io import write_csv, write_json

MIDI_SUFFIXES = {".mid", ".midi"}
_UNSAFE_ID = re.compile(r"[^A-Za-z0-9._-]+")

THRESHOLDS_NOTE = (
    "Thresholds use documented defaults unless overridden and were not fitted to this file."
)
PITCH_NAME_NOTE = (
    "song.csv column pitch_transpositional_symmetry is the song-level "
    "distributional pitch-class transposition measure. states.csv column "
    "S_transposition is the local Policy-B continuation score. They are "
    "different measurements and are not renamed into each other."
)


class StateExportError(Exception):
    """A controlled, user-facing failure for one MIDI file."""


def safe_song_id(name: str | None, fallback: str = "upload") -> str:
    """Filename stem safe to store as an id. Not used as a shell command."""
    raw = Path(str(name or "")).name
    raw = Path(raw).stem
    cleaned = _UNSAFE_ID.sub("_", raw).strip("._-")
    if not cleaned:
        cleaned = fallback
    if cleaned[0].isdigit():
        cleaned = f"s_{cleaned}"
    return cleaned[:80]


def display_filename(name: str | None, source: Path) -> str:
    raw = (name or source.name).replace("\\", "/")
    raw = raw.split("/")[-1]
    raw = " ".join(raw.replace("\n", " ").replace("\r", " ").split())
    if not raw:
        raw = source.name
    return raw[:180]


def _repo_roots() -> list[Path]:
    roots = [Path(__file__).resolve().parents[2]]
    cwd = Path.cwd().resolve()
    if cwd not in roots:
        roots.append(cwd)
    return roots


def is_protected_output(out_dir: Path) -> bool:
    """True when out_dir is analysis/ or shiny/data/ inside this repo or cwd."""
    try:
        resolved = out_dir.resolve()
    except OSError:
        return False
    for root in _repo_roots():
        for rel in (Path("analysis"), Path("shiny") / "data"):
            protected = (root / rel).resolve()
            if resolved == protected or protected in resolved.parents:
                return True
    return False


def _short_reason(exc: BaseException) -> str:
    text = " ".join(str(exc).split())
    if not text or "Traceback" in text:
        return "the file could not be parsed as MIDI"
    if len(text) > 180:
        text = text[:177] + "..."
    return text


def _analysis_extra(performance: MidiPerformance) -> dict[str, Any]:
    return {
        "time_signature": f"{performance.numerator}/{performance.denominator}",
        "ticks_per_beat": performance.ticks_per_beat,
        "tempo_bpm": performance.tempo_bpm,
        "tempo_us_per_beat": performance.tempo_us_per_beat,
    }


def _identity(performance: MidiPerformance, source: Path, song_id: str, display_name: str) -> dict[str, Any]:
    try:
        digest = hashlib.md5(source.read_bytes()).hexdigest()
    except OSError:
        digest = ""
    # Popularity, genre, and year stay blank. Uploads are not joined to MSD,
    # Taste Profile, or tagtraum. A blank year is missing, not year 0.
    return {
        "song_id": song_id,
        "midi_path": display_name,
        "midi_rel": "",
        "midi_md5": digest,
        "msd_track_id": "",
        "match_score": "",
        "subset": "session_upload",
        "artist": "",
        "title": display_name,
        "year": "",
        "release": "",
        "genre": "",
        "genre_source": "",
        "msd_song_id": "",
        "song_hotttnesss": "",
        "artist_hotttnesss": "",
        "artist_familiarity": "",
        "play_count": "",
        "n_listeners": "",
        "log_play_count": "",
    }


def _clear_outputs(out_dir: Path) -> None:
    for name in ("song.csv", "states.csv", "transitions.csv", "manifest.json"):
        path = out_dir / name
        if path.is_file():
            path.unlink()


def _manifest(
    *,
    performance: MidiPerformance,
    source: Path,
    song_id: str,
    display_name: str,
    n_notes: int,
    n_pitched: int,
    song_summary_n_windows: Any,
    state_series_n_windows: int,
    window_beats: float | None,
    rhythm_bins: int,
    active_min: float | None,
    melodic_confidence_min: float,
) -> dict[str, Any]:
    return {
        "status": "ok",
        "input_filename": display_name,
        "song_id": song_id,
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "n_windows": state_series_n_windows,
        "state_series_n_windows": state_series_n_windows,
        "window_mode": "fixed_beats" if window_beats is not None else "equal_count",
        "window_beats": float(window_beats) if window_beats is not None else None,
        "rhythm_bins": int(rhythm_bins),
        "song_summary_n_windows": song_summary_n_windows,
        "time_signature": f"{performance.numerator}/{performance.denominator}",
        "beats_per_bar": performance.beats_per_bar,
        "n_notes": n_notes,
        "n_pitched": n_pitched,
        "n_drum": n_notes - n_pitched,
        "tempo_bpm": performance.tempo_bpm,
        "schema_version": SCHEMA_VERSION,
        "extract_schema_version": EXTRACT_SCHEMA_VERSION,
        "package_version": __version__,
        "thresholds": {
            "ACTIVE_MIN": ACTIVE_MIN if active_min is None else float(active_min),
            "MELODIC_CONFIDENCE_MIN": float(melodic_confidence_min),
            "WEAK_DROP": WEAK_DROP,
            "BROKEN_MAX": BROKEN_MAX,
            "AMBIGUITY_GAP": AMBIGUITY_GAP,
        },
        "thresholds_note": THRESHOLDS_NOTE,
        "pitch_name_note": PITCH_NAME_NOTE,
        "meter_note": (
            "The parser exposes one beats_per_bar value for the performance. "
            "Changing time signatures are not modeled as a time-varying meter."
        ),
        "corpus_note": (
            "This file was analyzed for the caller-supplied output directory only. "
            "It was not added to the committed research corpus and was not joined "
            "to MSD popularity, Taste Profile, or tagtraum metadata."
        ),
        "files": ["song.csv", "states.csv", "transitions.csv", "manifest.json"],
    }


def export_one_midi(
    source: str | Path,
    out_dir: str | Path,
    *,
    song_id: str | None = None,
    display_name: str | None = None,
    include_timing: bool = False,
    n_windows: int | None = None,
    window_beats: float | None = None,
    active_min: float | None = None,
    melodic_confidence_min: float = MELODIC_CONFIDENCE_MIN,
    rhythm_bins: int = BEAT_CLASS_BINS,
) -> dict[str, Any]:
    """Write song.csv, states.csv, transitions.csv, and manifest.json.

    Returns the manifest plus the in-memory ``song``, ``states``, and ``transitions`` rows.
    Standalone uploads can classify file timing. Collections record provenance separately.
    """
    path = Path(source)
    dest = Path(out_dir)
    if is_protected_output(dest):
        raise StateExportError(
            "Refusing to write this analysis under analysis/ or shiny/data/. "
            "Choose a session or working directory outside the committed corpus."
        )
    if not path.exists():
        raise StateExportError(f"File not found: {path.name}")
    if not path.is_file():
        raise StateExportError("Choose one .mid or .midi file.")
    if path.suffix.lower() not in MIDI_SUFFIXES:
        raise StateExportError("This analysis accepts one .mid or .midi file.")

    shown = display_filename(display_name, path)
    sid = safe_song_id(song_id or shown)

    try:
        performance = parse_midi(path)
    except Exception as exc:  # noqa: BLE001 — controlled CLI failure, no traceback
        raise StateExportError(
            f"Could not parse this file as MIDI ({_short_reason(exc)})."
        ) from None

    notes = list(performance.notes)
    n_pitched = sum(1 for note in notes if not note.is_drum)
    if len(notes) < 2:
        raise StateExportError(
            "This MIDI does not have enough notes for local state analysis "
            "(at least 2 notes are required)."
        )

    try:
        states, transitions = analyze_state_series(
            notes,
            beats_per_bar=performance.beats_per_bar,
            n_windows=n_windows,
            song_id=sid,
            window_beats=window_beats,
            active_min=active_min,
            melodic_confidence_min=melodic_confidence_min,
            rhythm_bins=rhythm_bins,
        )
        scores = analyze_notes(
            notes,
            beats_per_bar=performance.beats_per_bar,
            extra=_analysis_extra(performance),
        )
    except Exception as exc:  # noqa: BLE001 — controlled CLI failure, no traceback
        raise StateExportError(
            f"The symmetry analysis could not be completed ({_short_reason(exc)})."
        ) from None

    if not states or not transitions:
        raise StateExportError(
            "This MIDI does not have enough notes for local state analysis "
            "(at least 2 notes are required)."
        )

    song_row = flatten_song(scores, _identity(performance, path, sid, shown))
    manifest = _manifest(
        performance=performance,
        source=path,
        song_id=sid,
        display_name=shown,
        n_notes=len(notes),
        n_pitched=n_pitched,
        song_summary_n_windows=song_row.get("n_windows"),
        state_series_n_windows=len(states),
        window_beats=window_beats,
        rhythm_bins=rhythm_bins,
        active_min=active_min,
        melodic_confidence_min=melodic_confidence_min,
    )
    if include_timing:
        timing_source = classify_timing_source(path)
        manifest["timing_source"] = timing_source
        manifest["timing_note"] = timing_note(timing_source)

    dest.mkdir(parents=True, exist_ok=True)
    _clear_outputs(dest)
    _write_song_csv(dest / "song.csv", song_row)
    write_csv(dest / "states.csv", states)
    write_csv(dest / "transitions.csv", transitions)
    write_json(dest / "manifest.json", manifest)
    return {
        "song": song_row,
        "states": states,
        "transitions": transitions,
        "manifest": manifest,
    }


def _write_song_csv(path: Path, row: dict[str, Any]) -> None:
    """Write one song row in the established extract column order."""
    fields = song_fieldnames([row])
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerow({key: row.get(key, "") for key in fields})


def add_state_analysis_options(parser: argparse.ArgumentParser) -> None:
    windows = parser.add_mutually_exclusive_group()
    windows.add_argument(
        "--n-windows", type=int,
        help=f"divide the MIDI note span into 2–{MAX_STATE_WINDOWS} equal windows (default: {STATE_N_WINDOWS})",
    )
    windows.add_argument(
        "--window-beats", type=float,
        help=f"fixed length in quarter-note beats, up to {MAX_STATE_WINDOWS} windows with the final remainder clipped",
    )
    parser.add_argument("--active-min", type=float, help=f"minimum supported fit for activation (0–1, default: {ACTIVE_MIN:.2f})")
    parser.add_argument(
        "--melodic-confidence-min", type=float, default=MELODIC_CONFIDENCE_MIN,
        help=f"minimum exact-match fraction for melodic support (0–1, default: {MELODIC_CONFIDENCE_MIN:.2f})",
    )
    parser.add_argument(
        "--rhythm-bins", type=int, choices=RHYTHM_BIN_CHOICES, default=BEAT_CLASS_BINS,
        help=f"rhythm positions per bar for local analysis (default: {BEAT_CLASS_BINS})",
    )


def parse_state_analysis_options(parser: argparse.ArgumentParser, args: argparse.Namespace) -> dict[str, float | int | None]:
    options = {key: getattr(args, key) for key in (
        "n_windows", "window_beats", "active_min", "melodic_confidence_min", "rhythm_bins",
    )}
    try:
        validate_state_options(**options)
    except ValueError as error:
        parser.error(str(error))
    return options


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="midi-symmetry state-export",
        description=(
            "Analyze one MIDI file with the existing song-level and local-state "
            "functions and write song.csv, states.csv, transitions.csv, and manifest.json. "
            "Local state analysis uses eight equal windows by default."
        ),
    )
    parser.add_argument("midi", type=Path, help="one .mid or .midi file")
    parser.add_argument(
        "--out-dir",
        type=Path,
        required=True,
        help="directory for the derived tables (not analysis/ or shiny/data/)",
    )
    parser.add_argument(
        "--song-id",
        default=None,
        help="optional id; sanitized from the filename when omitted",
    )
    parser.add_argument(
        "--display-name",
        default=None,
        help="filename to record in the manifest; defaults to the input filename",
    )
    add_state_analysis_options(parser)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)
    options = parse_state_analysis_options(parser, args)
    try:
        export_one_midi(
            args.midi,
            args.out_dir,
            song_id=args.song_id,
            display_name=args.display_name,
            include_timing=True,
            **options,
        )
    except StateExportError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"wrote {args.out_dir}")
    return 0
