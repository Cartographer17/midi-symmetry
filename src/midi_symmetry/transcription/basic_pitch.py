"""One Basic Pitch ONNX session for a local batch.

Spotify Basic Pitch is Apache License 2.0. See NOTICE.md next to this
file. The checkpoint is not vendored here. Constructing this class
loads the ONNX file once; call ``predict`` for each audio file.

The hosted Shiny app does not construct this class. Installing the
package is not evidence that hosted audio transcription works.
"""

from __future__ import annotations

import hashlib
from pathlib import Path

# basic-pitch 0.4.0 predict() defaults. Not fitted on this project.
ONSET_THRESHOLD = 0.5
FRAME_THRESHOLD = 0.3
MINIMUM_NOTE_LENGTH_MS = 127.70
MELODIA_TRICK = True

# SHA-256 of nmp.onnx as shipped in basic-pitch 0.4.0.
PINNED_ONNX_SHA256 = "2c3c1d144bfa61ad236e92e169c13535c880469a12a047d4e73451f2c059a0ec"


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


class BasicPitchSession:
    """One loaded ONNX session, reused across files in a batch."""

    method = "basic_pitch"
    version = "0.4.0"

    def __init__(self, model_path: str | Path):
        self.path = Path(model_path)
        if not self.path.is_file():
            raise FileNotFoundError(
                f"Basic Pitch ONNX file is missing at {self.path}. "
                "The batch tool does not download weights."
            )
        self.sha256 = _sha256(self.path)
        self.checkpoint_is_pinned_0_4_0 = self.sha256 == PINNED_ONNX_SHA256
        self.model_id = (
            "basic-pitch-0.4.0-nmp.onnx"
            if self.checkpoint_is_pinned_0_4_0
            else f"onnx:{self.sha256}"
        )
        self.decoding = {
            "onset_threshold": ONSET_THRESHOLD,
            "frame_threshold": FRAME_THRESHOLD,
            "minimum_note_length_ms": MINIMUM_NOTE_LENGTH_MS,
            "melodia_trick": MELODIA_TRICK,
        }
        try:
            from basic_pitch.inference import Model
        except ImportError as exc:
            raise ImportError(
                "basic-pitch is not installed in this environment. "
                "MIDI jobs can still be analyzed. Audio jobs cannot."
            ) from exc
        self.model = Model(str(self.path))
        model_type = getattr(self.model, "model_type", None)
        type_name = getattr(model_type, "name", str(model_type))
        if type_name != "ONNX":
            raise RuntimeError(
                f"Expected the ONNX Basic Pitch runtime, got {type_name}."
            )
        self.backend = type_name

    def predict(self, audio_path: str | Path) -> dict:
        from basic_pitch.inference import predict

        _model_output, midi, note_events = predict(
            str(audio_path),
            self.model,
            onset_threshold=ONSET_THRESHOLD,
            frame_threshold=FRAME_THRESHOLD,
            minimum_note_length=MINIMUM_NOTE_LENGTH_MS,
            melodia_trick=MELODIA_TRICK,
        )
        notes = []
        for start, end, pitch, amplitude, _bends in note_events:
            notes.append(
                {
                    "start": float(start),
                    "end": float(end),
                    "pitch": int(pitch),
                    "amplitude": float(amplitude),
                }
            )
        return {
            "notes": notes,
            "midi": midi,
            "model_sha256": self.sha256,
            "model_id": self.model_id,
            "decoding": dict(self.decoding),
        }
