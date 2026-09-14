"""Command-line entry point."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Sequence

from midi_symmetry.analyze import Scores, analyze_midi
from midi_symmetry.fixtures import write_sample_dir

MIDI_SUFFIXES = {".mid", ".midi"}


def _collect_paths(raw: list[str]) -> list[Path]:
    paths: list[Path] = []
    for item in raw:
        path = Path(item)
        if path.is_dir():
            found = sorted(p for p in path.iterdir() if p.suffix.lower() in MIDI_SUFFIXES)
            if not found:
                raise FileNotFoundError(f"no MIDI files in directory: {path}")
            paths.extend(found)
        else:
            paths.append(path)
    return paths


def _component_line(label: str, score: float, extra: str) -> str:
    return f"  {label:<7} {score:6.3f}  {extra}"


def explain(scores: Scores) -> str:
    pitch = scores.details["pitch"]
    rhythm = scores.details["rhythm"]
    form = scores.details["form"]
    axis = pitch["best_inversion_axis"]
    lines = [
        "Symmetry-breaking scores (0 = symmetric, 1 = strongly breaks symmetry)",
        "",
        _component_line(
            "Pitch",
            scores.pitch,
            f"pc-inversion residual {pitch['pitch_class_inversion']:.3f} "
            f"(best axis {axis}); melody palindrome/RI {pitch['melodic_best']:.3f}",
        ),
        _component_line(
            "Rhythm",
            scores.rhythm,
            f"IOI palindrome {rhythm['ioi_palindrome']:.3f}; "
            f"bar reflection {rhythm['beat_class_reflection']:.3f}",
        ),
        _component_line(
            "Form",
            scores.form,
            f"best structure match is "
            f"repeat {form['repetition_similarity']:.3f}, "
            f"arch {form['palindrome_similarity']:.3f}, "
            f"ABA {form['ternary_similarity']:.3f}",
        ),
    ]
    return "\n".join(lines)


def format_report(path: Path, scores: Scores, *, as_json: bool, verbose: bool) -> str:
    if as_json:
        payload = scores.as_dict()
        payload["file"] = str(path)
        return json.dumps(payload, indent=2)
    header = f"{path}"
    body = explain(scores)
    if not verbose:
        return f"{header}\n{body}\n"
    details = json.dumps(scores.details, indent=2)
    return f"{header}\n{body}\n\nDetails:\n{details}\n"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="midi-symmetry",
        description=(
            "Measure how much MIDI music breaks symmetry in pitch, rhythm, and form. "
            "Scores are in [0, 1]: 0 is symmetric, 1 is strongly asymmetric."
        ),
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="MIDI file(s) or directories of .mid/.midi files",
    )
    parser.add_argument("--json", action="store_true", help="print JSON instead of text")
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        help="write JSON scores to this file (in addition to stdout)",
    )
    parser.add_argument("--verbose", action="store_true", help="include raw component details")
    parser.add_argument(
        "--demo",
        action="store_true",
        help="analyze bundled symmetric and asymmetric sample MIDI files",
    )
    parser.add_argument(
        "--write-samples",
        type=Path,
        metavar="DIR",
        help="write bundled sample MIDI files into DIR and exit",
    )
    return parser


def _demo_paths() -> list[Path]:
    try:
        from importlib.resources import files

        sample_dir = files("midi_symmetry").joinpath("samples")
        symmetric = sample_dir.joinpath("symmetric.mid")
        asymmetric = sample_dir.joinpath("asymmetric.mid")
        if symmetric.is_file() and asymmetric.is_file():
            return [Path(str(symmetric)), Path(str(asymmetric))]
    except (FileNotFoundError, ModuleNotFoundError, TypeError, AttributeError):
        pass
    written = write_sample_dir(Path.cwd() / "midi_symmetry_samples")
    return [written["symmetric"], written["asymmetric"]]


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)

    if args.write_samples:
        written = write_sample_dir(args.write_samples)
        for name, path in written.items():
            print(f"wrote {name}: {path}")
        return 0

    try:
        if args.demo:
            paths = _demo_paths()
        else:
            if not args.paths:
                parser.print_help()
                print("\nProvide a MIDI path or pass --demo.", file=sys.stderr)
                return 2
            paths = _collect_paths(list(args.paths))
    except FileNotFoundError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    reports: list[dict] = []
    exit_code = 0
    chunks: list[str] = []
    for path in paths:
        if not path.exists():
            print(f"error: file not found: {path}", file=sys.stderr)
            exit_code = 1
            continue
        try:
            scores = analyze_midi(path)
        except Exception as exc:  # noqa: BLE001 — CLI must not traceback on a bad file
            print(f"error: failed to analyze {path}: {exc}", file=sys.stderr)
            exit_code = 1
            continue
        chunks.append(format_report(path, scores, as_json=args.json, verbose=args.verbose))
        payload = scores.as_dict()
        payload["file"] = str(path)
        reports.append(payload)

    text = "\n".join(chunks)
    if text:
        print(text)
    if args.output:
        args.output.write_text(json.dumps(reports if len(reports) != 1 else reports[0], indent=2) + "\n")
        print(f"wrote {args.output}", file=sys.stderr)
    return exit_code
