"""Command-line entry point."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Sequence

from midi_symmetry.analyze import (
    BREAKING_METRICS,
    SYMMETRY_METRICS,
    Scores,
    analyze_midi,
)
from midi_symmetry.batch import run_batch
from midi_symmetry.download import format_catalog, main as fetch_lmd_main
from midi_symmetry.extract import run_cli as extract_main
from midi_symmetry.fixtures import write_sample_dir
from midi_symmetry.lmd import LmdPaths, merge_paths
from midi_symmetry.popularity import run_cli as analyze_popularity_main
from midi_symmetry.studies import run_cli as analyze_studies_main
from midi_symmetry.state_export import main as state_export_main
from midi_symmetry.validation.run import run_cli as validate_main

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


def _line(number: int, title: str, value: float | int) -> str:
    if isinstance(value, int) and not isinstance(value, bool):
        rendered = f"{value:6d}"
    else:
        rendered = f"{float(value):6.3f}"
    return f"  {number:2d}. {title:<48} {rendered}"


def explain(scores: Scores) -> str:
    lines = [
        "Convention: metrics 1–8 higher = more symmetric [0, 1]; "
        "metrics 9–14 higher = more breaking [0, 1] "
        "(variance is population variance of a [0, 1] series, so [0, 0.25]); "
        "metric 15 is a count of local events. "
        "Metrics 3–4 are distributional pitch-class necklace scores "
        "(schema 0.8 canonical names); sequential pitch is printed after "
        "the 15-metric Part 1 surface and is not folded into R_s/P_s.",
        "",
        "Symmetry",
    ]
    for i, (key, title) in enumerate(SYMMETRY_METRICS, start=1):
        lines.append(_line(i, title, getattr(scores, key)))
    lines.extend(["", "Symmetry-breaking"])
    for i, (key, title) in enumerate(BREAKING_METRICS, start=9):
        lines.append(_line(i, title, getattr(scores, key)))
    seq = scores.details.get("sequential_pitch") or {}
    lines.extend(
        [
            "",
            "Sequence-aware pitch (schema 0.8; not in the Part 1 15-metric mean)",
            _line(16, "Melodic transposition symmetry", float(seq.get("melodic_transposition_symmetry") or 0.0)),
            _line(17, "Melodic inversion symmetry", float(seq.get("melodic_inversion_symmetry") or 0.0)),
        ]
    )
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
            "Measure pitch, rhythm, and form symmetry in MIDI files. "
            "Prints 15 scores: 8 symmetry measures (higher = more symmetric) "
            "and 7 symmetry-breaking measures. "
            "Also batch-scores a local Lakh MIDI Dataset tree."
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
        help="write scores to this file (JSON for single files; JSONL/CSV for LMD batch)",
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

    lmd = parser.add_argument_group("Lakh MIDI Dataset / Million Song Dataset")
    lmd.add_argument("--lmd-urls", action="store_true", help="print official LMD mirror URLs and exit")
    lmd.add_argument(
        "--lmd-root",
        type=Path,
        help="dataset root (expects lmd_matched/, lmd_full/, match_scores.json, optional HDF5)",
    )
    lmd.add_argument("--lmd-matched", type=Path, help="path to the lmd_matched MIDI tree")
    lmd.add_argument("--lmd-full", type=Path, help="path to the lmd_full MIDI tree")
    lmd.add_argument("--match-scores", type=Path, help="path to match_scores.json")
    lmd.add_argument(
        "--lmd-h5",
        type=Path,
        help="path to LMD-matched MSD HDF5 metadata tree (optional, needs h5py)",
    )
    lmd.add_argument(
        "--subset",
        choices=("auto", "matched", "full", "both"),
        default="auto",
        help="which LMD tree(s) to walk (default: matched if present, else full)",
    )
    lmd.add_argument("--limit", type=int, metavar="N", help="score at most N MIDI files")
    lmd.add_argument("--resume", action="store_true", help="skip paths already in the output file")
    lmd.add_argument(
        "--format",
        choices=("jsonl", "csv"),
        help="batch output format (default: from -o suffix, else jsonl)",
    )
    lmd.add_argument(
        "--strict",
        action="store_true",
        help="stop the LMD batch on the first unreadable MIDI (default: skip and record error)",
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


def _is_lmd_batch(args: argparse.Namespace) -> bool:
    return any(
        [
            args.lmd_root,
            args.lmd_matched,
            args.lmd_full,
        ]
    )


def _batch_format(args: argparse.Namespace) -> str:
    if args.format:
        return args.format
    if args.output and args.output.suffix.lower() == ".csv":
        return "csv"
    return "jsonl"


def _run_lmd_batch(args: argparse.Namespace) -> int:
    paths = merge_paths(
        LmdPaths.from_env(),
        root=args.lmd_root,
        matched=args.lmd_matched,
        full=args.lmd_full,
        match_scores=args.match_scores,
        h5=args.lmd_h5,
    ).resolved()
    output = args.output or Path("lmd_scores.jsonl")
    try:
        summary = run_batch(
            paths,
            output,
            subset=args.subset,
            fmt=_batch_format(args),
            limit=args.limit,
            resume=args.resume,
            skip_corrupt=not args.strict,
        )
    except FileNotFoundError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    if summary.scored == 0 and summary.errors > 0:
        return 1
    if summary.scored == 0 and summary.skipped == 0:
        print("error: no MIDI files scored", file=sys.stderr)
        return 1
    return 0


def main(argv: Sequence[str] | None = None) -> int:
    raw = list(argv) if argv is not None else sys.argv[1:]
    if raw and raw[0] == "fetch-lmd":
        return fetch_lmd_main(raw[1:])
    if raw and raw[0] == "analyze-popularity":
        return analyze_popularity_main(raw[1:])
    if raw and raw[0] == "extract":
        return extract_main(raw[1:])
    if raw and raw[0] == "analyze-studies":
        return analyze_studies_main(raw[1:])
    if raw and raw[0] == "validate":
        return validate_main(raw[1:])
    if raw and raw[0] == "state-export":
        return state_export_main(raw[1:])
    if raw and raw[0] == "collection-batch":
        from midi_symmetry.collection import collection_batch_main

        return collection_batch_main(raw[1:])
    if raw and raw[0] == "transcribe-batch":
        from midi_symmetry.transcription.batch import transcription_batch_main

        return transcription_batch_main(raw[1:])

    parser = build_parser()
    args = parser.parse_args(raw)

    if args.lmd_urls:
        print(format_catalog())
        return 0

    if args.write_samples:
        written = write_sample_dir(args.write_samples)
        for name, path in written.items():
            print(f"wrote {name}: {path}")
        return 0

    if _is_lmd_batch(args):
        return _run_lmd_batch(args)

    try:
        if args.demo:
            paths = _demo_paths()
        else:
            if not args.paths:
                parser.print_help()
                print("\nProvide a MIDI path, --demo, --lmd-matched, fetch-lmd, extract, analyze-popularity, analyze-studies, validate, or state-export.", file=sys.stderr)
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
