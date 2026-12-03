"""Build the small prepared collections used to try ZIP import.

The grouped and ungrouped ZIPs are pipeline output. The invalid ZIP is
not: it exists so a bad import shows an error and does not sit inside
the demo people open first.
"""

from __future__ import annotations

import csv
import json
import shutil
import tempfile
import zipfile
from pathlib import Path

from midi_symmetry.collection import load_jobs_csv, pack_collection_zip, process_collection

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "examples" / "collections"
SAMPLES = ROOT / "samples"
BACH = Path("/tmp/mir-fetch")

ATTRIBUTION = (
    "Excerpt from MAESTRO v3.0.0, Google LLC, CC BY-NC-SA 4.0. "
    "Hawthorne, Stasyuk, Roberts, Simon, Huang, Dieleman, Elsen, Engel, and Eck, "
    "Enabling Factorized Piano Music Modeling and Generation with the MAESTRO Dataset, ICLR 2019. "
    "https://magenta.tensorflow.org/datasets/maestro"
)


def _jobs(rows: list[dict], path: Path) -> None:
    fields = [
        "path",
        "source_id",
        "kind",
        "transcription_method",
        "transcription_version",
        "model_id",
        "result_origin",
        "group",
        "attribution",
        "display_name",
    ]
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def _base_rows(grouped: bool) -> list[dict]:
    group = "Example" if grouped else ""
    piano = "Piano" if grouped else ""
    rows = [
        {
            "path": str(SAMPLES / "symmetric.mid"),
            "source_id": "sample-symmetric",
            "kind": "midi",
            "result_origin": "newly_processed",
            "group": group,
            "display_name": "symmetric.mid",
        },
        {
            "path": str(SAMPLES / "asymmetric.mid"),
            "source_id": "sample-asymmetric",
            "kind": "midi",
            "result_origin": "newly_processed",
            "group": group,
            "display_name": "asymmetric.mid",
        },
        {
            "path": str(OUT / "_not_midi.mid"),
            "source_id": "deliberate-failure",
            "kind": "midi",
            "result_origin": "newly_processed",
            "group": group,
            "display_name": "not-midi.mid",
        },
    ]
    mt3 = BACH / "mt3.mid"
    oaf = BACH / "onsets_and_frames.mid"
    if mt3.is_file() and oaf.is_file():
        rows.extend(
            [
                {
                    "path": str(mt3),
                    "source_id": "maestro-bach-bwv850-2017",
                    "kind": "saved_midi",
                    "transcription_method": "mt3",
                    "transcription_version": "saved-output",
                    "model_id": "mt3-saved",
                    "result_origin": "cached",
                    "group": piano,
                    "attribution": ATTRIBUTION,
                    "display_name": "Bach BWV 850 excerpt, MT3",
                },
                {
                    "path": str(oaf),
                    "source_id": "maestro-bach-bwv850-2017",
                    "kind": "saved_midi",
                    "transcription_method": "onsets_and_frames",
                    "transcription_version": "saved-output",
                    "model_id": "onsets-and-frames-saved",
                    "result_origin": "cached",
                    "group": piano,
                    "attribution": ATTRIBUTION,
                    "display_name": "Bach BWV 850 excerpt, Onsets and Frames",
                },
            ]
        )
    return rows


def _build(name: str, grouped: bool) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        bad = tmp_path / "not-midi.mid"
        bad.write_bytes(b"this is not a MIDI file")
        rows = _base_rows(grouped)
        for row in rows:
            if row["source_id"] == "deliberate-failure":
                row["path"] = str(bad)
        jobs = tmp_path / "jobs.csv"
        _jobs(rows, jobs)
        work = tmp_path / "collection"
        process_collection(load_jobs_csv(jobs), work)
        pack_collection_zip(work, OUT / name)


def _invalid() -> None:
    """A collection whose only items leave the archive. Not a demo to open first."""
    folder = Path(tempfile.mkdtemp())
    manifest = {
        "format_version": 1,
        "collection_id": "c_invalid",
        "items": [
            {
                "item_id": "escape",
                "source_id": "escape",
                "directory": "../outside",
                "status": "ok",
                "display_name": "Parent directory",
            },
            {
                "item_id": "absolute",
                "source_id": "absolute",
                "directory": "/tmp",
                "status": "ok",
                "display_name": "Absolute path",
            },
        ],
    }
    (folder / "collection_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    destination = OUT / "invalid-import.zip"
    if destination.exists():
        destination.unlink()
    with zipfile.ZipFile(destination, "w") as archive:
        archive.write(folder / "collection_manifest.json", "collection_manifest.json")
    shutil.rmtree(folder)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    _build("grouped-demo.zip", grouped=True)
    _build("ungrouped-demo.zip", grouped=False)
    _invalid()
    for name in ("grouped-demo.zip", "ungrouped-demo.zip", "invalid-import.zip"):
        print(name, (OUT / name).stat().st_size)


if __name__ == "__main__":
    main()
