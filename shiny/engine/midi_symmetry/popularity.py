"""Join midi-symmetry scores to MSD popularity and run correlations."""

from __future__ import annotations

import csv
import json
import math
import sqlite3
from pathlib import Path
from typing import Any, Iterable, Sequence

from midi_symmetry.analyze import ALL_METRIC_KEYS
from midi_symmetry.lmd import is_msd_track_id, normalize_msd_id
from midi_symmetry.msd import read_msd_h5
from midi_symmetry.statsutil import (
    benjamini_hochberg,
    bonferroni,
    fisher_z_pvalue,
    ols_slope,
    partial_correlation,
    pearson_r,
    spearman_rho,
)

# Echo Nest 0–1 popularity-like fields shipped with MSD.
DEFAULT_POPULARITY_FIELDS = (
    "song_hotttnesss",
    "artist_hotttnesss",
    "artist_familiarity",
)
LISTENING_FIELDS = (
    "play_count",
    "n_listeners",
    "log_play_count",
)

POPULARITY_REASONS = {
    "song_hotttnesss": (
        "Track-level Echo Nest 'hotttnesss' (how much buzz the recording has). "
        "Closest MSD field to song popularity; often missing even in the summary HDF5."
    ),
    "artist_hotttnesss": (
        "Artist-level Echo Nest hotttnesss. More complete than song_hotttnesss; "
        "measures the artist rather than the recording."
    ),
    "artist_familiarity": (
        "Artist-level Echo Nest familiarity (how well-known the artist is). "
        "Related to popularity but closer to recognition than current buzz."
    ),
    "play_count": (
        "Echo Nest Taste Profile train-set play count (sum of user–song triplets, ~2011). "
        "Song-level listening, not artist buzz. Heavy-tailed; prefer log_play_count for r."
    ),
    "n_listeners": (
        "Number of Taste Profile users who played the song at least once (train triplets)."
    ),
    "log_play_count": (
        "log1p(play_count) from Taste Profile triplets. Song-level listening with compressed tail."
    ),
}


def is_missing_popularity(value: Any) -> bool:
    if value is None:
        return True
    if isinstance(value, str) and value.strip() in {"", "nan", "None", "NA"}:
        return True
    try:
        number = float(value)
    except (TypeError, ValueError):
        return True
    if math.isnan(number) or math.isinf(number):
        return True
    # MSD uses nan; some dumps use negative sentinels. 0 is a real (rare) value.
    if number < 0:
        return True
    return False


def _clean_number(value: Any) -> float | None:
    if is_missing_popularity(value):
        return None
    return float(value)


def load_scores_table(path: Path) -> list[dict[str, Any]]:
    if path.suffix.lower() == ".csv":
        with path.open(newline="") as handle:
            rows = [{k: _maybe_number(v) for k, v in row.items()} for row in csv.DictReader(handle)]
        return rows
    rows = []
    with path.open() as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            rows.append(json.loads(line))
    return rows


def _maybe_number(value: Any) -> Any:
    if value is None or value == "":
        return None
    if isinstance(value, (int, float)):
        return value
    try:
        if isinstance(value, str) and value.strip() == "":
            return None
        return float(value)
    except (TypeError, ValueError):
        return value


def load_popularity_table(path: Path) -> dict[str, dict[str, Any]]:
    suffix = path.suffix.lower()
    if suffix in {".db", ".sqlite", ".sqlite3"}:
        return _load_sqlite_popularity(path)
    if suffix == ".json":
        raw = json.loads(path.read_text())
        return {normalize_msd_id(k): v for k, v in raw.items()}
    with path.open(newline="") as handle:
        out: dict[str, dict[str, Any]] = {}
        for row in csv.DictReader(handle):
            track = row.get("msd_track_id") or row.get("track_id")
            if not track:
                continue
            out[normalize_msd_id(track)] = {
                "song_hotttnesss": _clean_number(row.get("song_hotttnesss")),
                "artist_hotttnesss": _clean_number(row.get("artist_hotttnesss")),
                "artist_familiarity": _clean_number(row.get("artist_familiarity")),
                "year": _clean_number(row.get("year")),
                "artist": row.get("artist") or row.get("artist_name"),
                "title": row.get("title"),
                "song_id": row.get("song_id") or row.get("msd_song_id"),
                "play_count": _clean_number(row.get("play_count")),
                "n_listeners": _clean_number(row.get("n_listeners")),
                "log_play_count": _clean_number(row.get("log_play_count")),
            }
        return out


def _load_sqlite_popularity(path: Path) -> dict[str, dict[str, Any]]:
    conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row
    try:
        tables = [r[0] for r in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")]
        table = "songs" if "songs" in tables else tables[0]
        cols = {row[1] for row in conn.execute(f"PRAGMA table_info({table})")}
        mapping = {
            "track_id": "track_id" if "track_id" in cols else None,
            "song_id": "song_id" if "song_id" in cols else None,
            "song_hotttnesss": "song_hotttnesss" if "song_hotttnesss" in cols else None,
            "artist_hotttnesss": "artist_hotttnesss" if "artist_hotttnesss" in cols else None,
            "artist_familiarity": "artist_familiarity" if "artist_familiarity" in cols else None,
            "year": "year" if "year" in cols else None,
            "artist": "artist_name" if "artist_name" in cols else ("artist" if "artist" in cols else None),
            "title": "title" if "title" in cols else None,
        }
        if mapping["track_id"] is None:
            raise ValueError(f"{path} has no track_id column")
        select = ", ".join(f"{sql} AS {alias}" for alias, sql in mapping.items() if sql)
        out: dict[str, dict[str, Any]] = {}
        for row in conn.execute(f"SELECT {select} FROM {table}"):
            track = row["track_id"]
            if not track or not is_msd_track_id(str(track)):
                continue
            out[normalize_msd_id(str(track))] = {
                "song_hotttnesss": _clean_number(row["song_hotttnesss"] if mapping["song_hotttnesss"] else None),
                "artist_hotttnesss": _clean_number(row["artist_hotttnesss"] if mapping["artist_hotttnesss"] else None),
                "artist_familiarity": _clean_number(row["artist_familiarity"] if mapping["artist_familiarity"] else None),
                "year": _clean_number(row["year"] if mapping["year"] else None),
                "artist": row["artist"] if mapping["artist"] else None,
                "title": row["title"] if mapping["title"] else None,
                "song_id": row["song_id"] if mapping.get("song_id") else None,
            }
        return out
    finally:
        conn.close()


def merge_h5_popularity(
    table: dict[str, dict[str, Any]],
    h5_root: Path,
    track_ids: Iterable[str],
) -> int:
    """Fill song_hotttnesss (and missing artist fields) from MSD HDF5 files."""
    from midi_symmetry.lmd import h5_path_for_track

    filled = 0
    for track in track_ids:
        path = h5_path_for_track(h5_root, track)
        extra = _read_h5_popularity(path)
        if not extra:
            continue
        row = table.setdefault(normalize_msd_id(track), {})
        for key, value in extra.items():
            if row.get(key) is None and value is not None:
                row[key] = value
                if key in DEFAULT_POPULARITY_FIELDS:
                    filled += 1
    return filled


def _read_h5_popularity(path: Path) -> dict[str, Any]:
    raw = read_msd_h5(path)
    # read_msd_h5 currently returns artist/title/year/release only.
    # Pull hotttnesss directly so we do not change the generic metadata helper.
    if not path.is_file():
        return {}
    try:
        import h5py
    except ImportError:
        return raw
    try:
        with h5py.File(path, "r") as handle:
            meta = handle["metadata"]["songs"][0] if "metadata" in handle else None
            names = getattr(getattr(meta, "dtype", None), "names", None) if meta is not None else None
            if names:
                def get(field: str) -> Any:
                    return meta[field] if field in names else None

                raw["song_hotttnesss"] = _clean_number(get("song_hotttnesss"))
                if raw.get("artist_hotttnesss") is None:
                    raw["artist_hotttnesss"] = _clean_number(get("artist_hotttnesss"))
                if raw.get("artist_familiarity") is None:
                    raw["artist_familiarity"] = _clean_number(get("artist_familiarity"))
    except OSError:
        return raw
    return raw


def load_summary_hotttnesss(path: Path, track_ids: Iterable[str] | None = None) -> dict[str, dict[str, Any]]:
    """Read ``song_hotttnesss`` from ``msd_summary_file.h5``.

    The summary file stores ``track_id`` on ``analysis/songs`` and
    ``song_hotttnesss`` on ``metadata/songs`` (row-aligned, 1M tracks).
    """
    try:
        import h5py
    except ImportError:
        return {}
    wanted = {normalize_msd_id(t) for t in track_ids} if track_ids is not None else None
    out: dict[str, dict[str, Any]] = {}
    try:
        with h5py.File(path, "r") as handle:
            analysis = handle["analysis"]["songs"] if "analysis" in handle else None
            meta = handle["metadata"]["songs"] if "metadata" in handle else None
            if analysis is None or meta is None:
                return {}
            a_names = analysis.dtype.names or ()
            m_names = meta.dtype.names or ()
            if "track_id" not in a_names or "song_hotttnesss" not in m_names:
                return {}
            track_col = analysis["track_id"]
            hot_col = meta["song_hotttnesss"]
            art_hot = meta["artist_hotttnesss"] if "artist_hotttnesss" in m_names else None
            art_fam = meta["artist_familiarity"] if "artist_familiarity" in m_names else None
            n = min(len(track_col), len(hot_col))
            for i in range(n):
                raw_id = track_col[i]
                if isinstance(raw_id, bytes):
                    track = raw_id.decode("utf-8", errors="replace").replace("\x00", "").strip()
                else:
                    track = str(raw_id).replace("\x00", "").strip()
                if not track or not is_msd_track_id(track):
                    continue
                track = normalize_msd_id(track)
                if wanted is not None and track not in wanted:
                    continue
                row: dict[str, Any] = {"song_hotttnesss": _clean_number(hot_col[i])}
                if art_hot is not None and row.get("song_hotttnesss") is not None:
                    pass
                if art_hot is not None:
                    row["artist_hotttnesss"] = _clean_number(art_hot[i])
                if art_fam is not None:
                    row["artist_familiarity"] = _clean_number(art_fam[i])
                out[track] = row
    except OSError:
        return {}
    return out


def merge_summary_hotttnesss(
    table: dict[str, dict[str, Any]],
    summary: dict[str, dict[str, Any]],
) -> int:
    filled = 0
    for track, extra in summary.items():
        row = table.setdefault(normalize_msd_id(track), {})
        for key, value in extra.items():
            if row.get(key) is None and value is not None:
                row[key] = value
                if key == "song_hotttnesss":
                    filled += 1
    return filled


def popularity_fields_present(rows: Sequence[dict[str, Any]]) -> list[str]:
    fields = list(DEFAULT_POPULARITY_FIELDS)
    for extra in LISTENING_FIELDS:
        if any(not is_missing_popularity(row.get(extra)) for row in rows):
            fields.append(extra)
    return fields


def join_scores_and_popularity(
    score_rows: Sequence[dict[str, Any]],
    popularity: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
    joined: list[dict[str, Any]] = []
    for row in score_rows:
        if row.get("error"):
            continue
        track = row.get("msd_track_id")
        if not track:
            continue
        track = normalize_msd_id(str(track))
        pop = popularity.get(track)
        if not pop:
            merged = dict(row)
            merged["msd_track_id"] = track
            for field in (*DEFAULT_POPULARITY_FIELDS, *LISTENING_FIELDS):
                merged.setdefault(field, None)
            merged["year"] = merged.get("year")
            joined.append(merged)
            continue
        merged = dict(row)
        merged["msd_track_id"] = track
        for field in (*DEFAULT_POPULARITY_FIELDS, *LISTENING_FIELDS, "song_id"):
            if pop.get(field) is not None:
                merged[field] = pop.get(field)
            elif field not in merged:
                merged[field] = None
        if merged.get("artist") in (None, "") and pop.get("artist"):
            merged["artist"] = pop.get("artist")
        if merged.get("title") in (None, "") and pop.get("title"):
            merged["title"] = pop.get("title")
        if merged.get("msd_song_id") in (None, "") and pop.get("song_id"):
            merged["msd_song_id"] = pop.get("song_id")
        year = pop.get("year")
        if year and float(year) > 0:
            merged["year"] = int(float(year))
        joined.append(merged)
    return joined


def aggregate_by_track(
    joined: Sequence[dict[str, Any]],
    metric_keys: Sequence[str] = ALL_METRIC_KEYS,
) -> list[dict[str, Any]]:
    """Mean scores per MSD track (avoids treating sibling MIDIs as independent)."""
    groups: dict[str, list[dict[str, Any]]] = {}
    for row in joined:
        track = row.get("msd_track_id")
        if not track:
            continue
        groups.setdefault(str(track), []).append(row)
    out: list[dict[str, Any]] = []
    for track, rows in groups.items():
        agg = dict(rows[0])
        agg["msd_track_id"] = track
        agg["n_midis"] = len(rows)
        for key in metric_keys:
            vals: list[float] = []
            for row in rows:
                value = row.get(key)
                if value is None:
                    continue
                try:
                    vals.append(float(value))
                except (TypeError, ValueError):
                    continue
            agg[key] = sum(vals) / len(vals) if vals else None
        out.append(agg)
    return out


def analyze_popularity(
    joined: Sequence[dict[str, Any]],
    *,
    popularity_fields: Sequence[str] = DEFAULT_POPULARITY_FIELDS,
    metric_keys: Sequence[str] = ALL_METRIC_KEYS,
    min_n: int = 8,
    unit: str = "row",
) -> dict[str, Any]:
    results: list[dict[str, Any]] = []
    field_summaries: dict[str, Any] = {}
    for field in popularity_fields:
        y = [row.get(field) for row in joined]
        n_total = len(joined)
        n_obs = sum(1 for v in y if not is_missing_popularity(v))
        field_summaries[field] = {
            "n_joined_rows": n_total,
            "n_with_popularity": n_obs,
            "reason": POPULARITY_REASONS.get(field, ""),
        }
        for metric in metric_keys:
            x = [row.get(metric) for row in joined]
            pairs_x, pairs_y = [], []
            years = []
            for row in joined:
                xv, yv = row.get(metric), row.get(field)
                if xv is None or is_missing_popularity(yv):
                    continue
                try:
                    xf = float(xv)
                    yf = float(yv)
                except (TypeError, ValueError):
                    continue
                if math.isnan(xf) or math.isnan(yf):
                    continue
                pairs_x.append(xf)
                pairs_y.append(yf)
                year = row.get("year")
                years.append(float(year) if year and float(year) > 0 else None)
            n = len(pairs_x)
            pearson = pearson_r(pairs_x, pairs_y) if n >= min_n else None
            spearman = spearman_rho(pairs_x, pairs_y) if n >= min_n else None
            p_pearson = fisher_z_pvalue(pearson, n)
            p_spearman = fisher_z_pvalue(spearman, n)
            ols = ols_slope(pairs_x, pairs_y) if n >= min_n else {"n": float(n), "intercept": None, "slope": None, "r2": None}
            year_vals = [yv for yv in years if yv is not None]
            partial = None
            if n >= min_n and len(year_vals) >= min_n:
                partial = partial_correlation(pairs_x, pairs_y, [yv if yv is not None else math.nan for yv in years])
            results.append(
                {
                    "popularity_field": field,
                    "metric": metric,
                    "n": n,
                    "pearson_r": pearson,
                    "pearson_p": p_pearson,
                    "spearman_rho": spearman,
                    "spearman_p": p_spearman,
                    "ols_slope": ols.get("slope"),
                    "ols_intercept": ols.get("intercept"),
                    "ols_r2": ols.get("r2"),
                    "partial_r_given_year": partial,
                }
            )
        # multiple-testing within this popularity field (15 metrics)
        field_rows = [r for r in results if r["popularity_field"] == field]
        pvals = [r["pearson_p"] for r in field_rows]
        for row, bon, fdr in zip(field_rows, bonferroni(pvals), benjamini_hochberg(pvals)):
            row["pearson_p_bonferroni"] = bon
            row["pearson_p_fdr"] = fdr
        sp = [r["spearman_p"] for r in field_rows]
        for row, bon, fdr in zip(field_rows, bonferroni(sp), benjamini_hochberg(sp)):
            row["spearman_p_bonferroni"] = bon
            row["spearman_p_fdr"] = fdr

    all_p = [r["pearson_p"] for r in results]
    for row, bon, fdr in zip(results, bonferroni(all_p), benjamini_hochberg(all_p)):
        row["pearson_p_bonferroni_all_tests"] = bon
        row["pearson_p_fdr_all_tests"] = fdr

    unique_tracks = {row.get("msd_track_id") for row in joined if row.get("msd_track_id")}
    return {
        "unit": unit,
        "n_score_rows": len(joined),
        "n_unique_msd_tracks": len(unique_tracks),
        "popularity_fields": field_summaries,
        "correlations": results,
        "metric_keys": list(metric_keys),
        "notes": {
            "p_values": "Fisher z two-sided p-values for the correlation coefficient.",
            "multiple_testing": (
                "Bonferroni and Benjamini–Hochberg FDR are computed within each popularity "
                "field (15 tests) and again across all field×metric tests."
            ),
            "partial": "partial_r_given_year is Pearson r(score, popularity | year) when year > 0.",
        },
    }


def write_popularity_outputs(analysis: dict[str, Any], out_dir: Path) -> dict[str, Path]:
    out_dir.mkdir(parents=True, exist_ok=True)
    json_path = out_dir / "correlations.json"
    csv_path = out_dir / "correlations.csv"
    summary_path = out_dir / "summary.json"
    findings_path = out_dir / "FINDINGS.md"
    json_path.write_text(json.dumps(analysis, indent=2, default=_json_default) + "\n")
    summary = {k: v for k, v in analysis.items() if k not in {"correlations", "midi_level"}}
    summary_path.write_text(json.dumps(summary, indent=2, default=_json_default) + "\n")
    fields = [
        "popularity_field",
        "metric",
        "n",
        "pearson_r",
        "pearson_p",
        "pearson_p_bonferroni",
        "pearson_p_fdr",
        "spearman_rho",
        "spearman_p",
        "spearman_p_bonferroni",
        "spearman_p_fdr",
        "ols_slope",
        "ols_intercept",
        "ols_r2",
        "partial_r_given_year",
        "pearson_p_fdr_all_tests",
    ]
    with csv_path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for row in analysis["correlations"]:
            writer.writerow({k: _fmt(row.get(k)) for k in fields})
    midi_level = analysis.get("midi_level")
    if midi_level and midi_level.get("correlations"):
        midi_csv = out_dir / "correlations_midi.csv"
        with midi_csv.open("w", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
            writer.writeheader()
            for row in midi_level["correlations"]:
                writer.writerow({k: _fmt(row.get(k)) for k in fields})
        written_midi = midi_csv
    else:
        written_midi = None
    findings_path.write_text(render_findings(analysis))
    written = {
        "json": json_path,
        "csv": csv_path,
        "summary": summary_path,
        "findings": findings_path,
    }
    if written_midi is not None:
        written["csv_midi"] = written_midi
    plot_path = _maybe_plot(analysis, out_dir)
    if plot_path:
        written["heatmap"] = plot_path
    return written


def public_midi_path(path: Any) -> Any:
    """Strip local dataset roots so committed tables are portable."""
    if path is None:
        return None
    text = str(path).replace("\\", "/")
    for marker in ("/lmd_matched/", "/lmd_full/"):
        if marker in text:
            return marker.lstrip("/") + text.split(marker, 1)[1]
    return Path(text).name if "/" in text or "\\" in str(path) else text


def write_joined_table(joined: Sequence[dict[str, Any]], path: Path) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    fields = [
        "midi_path",
        "msd_track_id",
        "midi_md5",
        "match_score",
        *DEFAULT_POPULARITY_FIELDS,
        *LISTENING_FIELDS,
        "year",
        "artist",
        "title",
        *ALL_METRIC_KEYS,
    ]
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        for row in joined:
            out = {k: row.get(k) for k in fields}
            out["midi_path"] = public_midi_path(out.get("midi_path"))
            writer.writerow(out)
    return path


def run_cli(argv: Sequence[str] | None = None) -> int:
    import argparse
    import sys

    parser = argparse.ArgumentParser(
        prog="midi-symmetry analyze-popularity",
        description="Correlate 15 midi-symmetry scores with MSD popularity proxies.",
    )
    parser.add_argument("--scores", type=Path, required=True, help="JSONL or CSV from an LMD batch run")
    parser.add_argument(
        "--metadata",
        type=Path,
        required=True,
        help="MSD track_metadata.db, or a CSV/JSON table keyed by track id",
    )
    parser.add_argument("--h5-root", type=Path, help="optional LMD-matched HDF5 tree for song_hotttnesss")
    parser.add_argument(
        "--summary-h5",
        type=Path,
        help="optional msd_summary_file.h5 (all-track song_hotttnesss, ~300 MiB)",
    )
    parser.add_argument("--out-dir", type=Path, default=Path("analysis/popularity"))
    parser.add_argument("--min-n", type=int, default=8)
    args = parser.parse_args(list(argv) if argv is not None else None)

    scores = load_scores_table(args.scores)
    popularity = load_popularity_table(args.metadata)
    if args.summary_h5:
        tracks = [row.get("msd_track_id") for row in scores if row.get("msd_track_id")]
        summary = load_summary_hotttnesss(args.summary_h5, [str(t) for t in tracks if t])
        n_fill = merge_summary_hotttnesss(popularity, summary)
        print(f"filled {n_fill} song_hotttnesss values from MSD summary HDF5", file=sys.stderr)
    if args.h5_root:
        tracks = [row.get("msd_track_id") for row in scores if row.get("msd_track_id")]
        n_fill = merge_h5_popularity(popularity, args.h5_root, [str(t) for t in tracks if t])
        print(f"filled {n_fill} popularity fields from HDF5", file=sys.stderr)
    joined = join_scores_and_popularity(scores, popularity)
    pop_fields = popularity_fields_present(joined)
    midi_analysis = analyze_popularity(
        joined, min_n=args.min_n, unit="midi_transcription", popularity_fields=pop_fields
    )
    track_rows = aggregate_by_track(joined)
    analysis = analyze_popularity(
        track_rows, min_n=args.min_n, unit="msd_track", popularity_fields=pop_fields
    )
    analysis["midi_level"] = midi_analysis
    written = write_popularity_outputs(analysis, args.out_dir)
    write_joined_table(joined, args.out_dir / "joined.csv")
    print(f"N_midi={midi_analysis['n_score_rows']} N_tracks={analysis['n_unique_msd_tracks']}")
    for field, info in analysis["popularity_fields"].items():
        print(f"  {field}: {info['n_with_popularity']} with values")
    for label, path in written.items():
        print(f"wrote {label}: {path}")
    print(f"wrote joined: {args.out_dir / 'joined.csv'}")
    return 0


def _fmt(value: Any) -> Any:
    if isinstance(value, float):
        return f"{value:.6g}"
    return value


def _json_default(value: Any) -> Any:
    if isinstance(value, float) and (math.isnan(value) or math.isinf(value)):
        return None
    raise TypeError(type(value))


def render_findings(analysis: dict[str, Any]) -> str:
    n_rows = analysis["n_score_rows"]
    n_tracks = analysis["n_unique_msd_tracks"]
    unit = analysis.get("unit", "row")
    midi_n = None
    if analysis.get("midi_level"):
        midi_n = analysis["midi_level"].get("n_score_rows")
    lines = [
        "# midi-symmetry scores vs MSD popularity",
        "",
        "This is a **sample** analysis, not a population claim about all music.",
        "",
        f"- Analysis unit (this table): **{unit}** (N={n_rows})",
        f"- Unique MSD track ids: **{n_tracks}**",
    ]
    if midi_n is not None:
        lines.append(f"- MIDI transcriptions scored (sensitivity table): **{midi_n}**")
    lines += [
        "",
        "Several LMD files can match one MSD track. **Track-level mean scores** are the",
        "inferential sample; transcription-level correlations are extra and anti-conservative.",
        "",
        "## Popularity variables",
        "",
        "MSD does not include Spotify streams. Echo Nest fields below are ~2010 buzz/recognition",
        "proxies; Taste Profile ``play_count`` / ``log_play_count`` are song-level listening when joined.",
        "",
    ]
    for field, info in analysis["popularity_fields"].items():
        lines.append(
            f"- `{field}`: N={info['n_with_popularity']} / {info['n_joined_rows']} "
            f"— {info['reason']}"
        )
    lines += [
        "",
        "Primary target: **song_hotttnesss** and Taste Profile listening when N is large enough;",
        "**artist_hotttnesss** is a secondary artist-level proxy. `artist_familiarity` is recognition.",
        "",
        "## Method",
        "",
        "- Pearson r and Spearman ρ between each of the 15 scores and each popularity field.",
        "- Two-sided p-values via Fisher z transform.",
        "- Bonferroni and Benjamini–Hochberg FDR within each popularity field (15 tests),",
        "  plus FDR across all field×metric tests.",
        "- OLS slope of popularity ~ score, and Pearson partial r controlling for MSD `year`",
        "  when year > 0.",
        "- Primary N is unique MSD tracks after averaging scores of matched MIDI files.",
        "",
        "## Results",
        "",
        "| popularity | metric | N | Pearson r | p | p (FDR within field) | Spearman ρ |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in analysis["correlations"]:
        if row["n"] == 0:
            continue
        lines.append(
            "| {popularity_field} | `{metric}` | {n} | {pearson_r} | {pearson_p} | {pearson_p_fdr} | {spearman_rho} |".format(
                popularity_field=row["popularity_field"],
                metric=row["metric"],
                n=row["n"],
                pearson_r=_num(row["pearson_r"]),
                pearson_p=_num(row["pearson_p"]),
                pearson_p_fdr=_num(row["pearson_p_fdr"]),
                spearman_rho=_num(row["spearman_rho"]),
            )
        )

    lines += ["", "## What stands out", ""]
    highlights = _highlights(analysis)
    lines.extend(highlights)
    lines += [
        "",
        "## Caveats",
        "",
        "- LMD-matched is already a biased slice: MIDI transcriptions exist for songs that",
        "  someone wrote out, which skews toward Western pop/rock and well-known catalogs.",
        "- MSD hotttnesss/familiarity are Echo Nest estimates from ~2010, not current streams.",
        "- Multiple MIDI files can match one MSD track; rows are transcription-level unless",
        "  aggregated.",
        "- Matching itself uses DTW confidence; weakly matched files can pair a MIDI to the",
        "  wrong recording.",
        "- `overall_*` scores are averages of component symmetries, and `*_symmetry_breaking`",
        "  is `1 - overall_*`; those pairs are dependent tests.",
        "- Do not treat this N as evidence about the full LMD-matched tree (this frame: 116,189 MIDI / 31,034 tracks) or MSD (~1M).",
        "- `song_hotttnesss` lives in per-track HDF5 / `msd_summary_file.h5`, not in `track_metadata.db`.",
        "- Taste Profile coverage is the Echo Nest challenge train set (~2011), not every MSD track.",
        "- Sampling method is recorded in `analysis/features/manifest.json`; a tar `--max-files` prefix is not a random sample.",
        "- Optional plot: `correlation_heatmap.png` (Pearson r matrix) when matplotlib is installed.",
        "",
        analysis["notes"]["multiple_testing"],
        "",
    ]
    return "\n".join(lines) + "\n"


def _num(value: Any) -> str:
    if value is None:
        return "—"
    if isinstance(value, float):
        if abs(value) >= 0.01 or value == 0:
            return f"{value:.3f}"
        return f"{value:.2e}"
    return str(value)


def _highlights(analysis: dict[str, Any]) -> list[str]:
    lines: list[str] = []
    by_field: dict[str, list[dict[str, Any]]] = {}
    for row in analysis["correlations"]:
        by_field.setdefault(row["popularity_field"], []).append(row)
    for field, rows in by_field.items():
        usable = [r for r in rows if r["pearson_r"] is not None]
        if not usable:
            lines.append(f"- `{field}`: not enough paired observations to estimate correlations.")
            continue
        strongest = max(usable, key=lambda r: abs(r["pearson_r"]))
        sig = [r for r in usable if r.get("pearson_p_fdr") is not None and r["pearson_p_fdr"] < 0.05]
        n = usable[0]["n"]
        lines.append(
            f"- `{field}` (N={n}): strongest |Pearson r| is `{strongest['metric']}` "
            f"at r={_num(strongest['pearson_r'])} (FDR p={_num(strongest.get('pearson_p_fdr'))}). "
            f"{len(sig)} / {len(usable)} metrics are FDR < 0.05 within this field."
        )
        if not sig:
            lines.append("  No metric survives FDR 0.05; treat even the strongest r as exploratory.")
    return lines


def _maybe_plot(analysis: dict[str, Any], out_dir: Path) -> Path | None:
    try:
        import matplotlib

        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        return None
    fields = list(analysis["popularity_fields"])
    metrics = list(analysis["metric_keys"])
    if not fields or not metrics:
        return None
    lookup = {(r["popularity_field"], r["metric"]): r.get("pearson_r") for r in analysis["correlations"]}
    matrix = [[lookup.get((field, metric)) for metric in metrics] for field in fields]
    fig, ax = plt.subplots(figsize=(12, 2.8 + 0.35 * len(fields)))
    data = [[0.0 if v is None else v for v in row] for row in matrix]
    im = ax.imshow(data, cmap="coolwarm", vmin=-1, vmax=1, aspect="auto")
    ax.set_xticks(range(len(metrics)), metrics, rotation=75, ha="right", fontsize=8)
    ax.set_yticks(range(len(fields)), fields, fontsize=9)
    fig.colorbar(im, ax=ax, fraction=0.025, pad=0.02, label="Pearson r")
    ax.set_title("midi-symmetry vs MSD popularity (Pearson r)")
    fig.tight_layout()
    path = out_dir / "correlation_heatmap.png"
    fig.savefig(path, dpi=140)
    plt.close(fig)
    return path
