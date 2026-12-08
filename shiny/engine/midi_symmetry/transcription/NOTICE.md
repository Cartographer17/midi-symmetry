# Basic Pitch adapter

`basic_pitch.py` is a thin caller for Spotify's Basic Pitch ONNX runtime.
It is not a copy of the mir-transcription-demo application.

Basic Pitch is published by Spotify AB under the Apache License, Version 2.0.
The model checkpoint is the `nmp.onnx` file shipped with basic-pitch 0.4.0.
This repository does not vendor the checkpoint or the basic-pitch package.
Install them only in the environment that runs the local batch tool:

```bash
pip install "basic-pitch==0.4.0" onnxruntime
```

Decode settings in the adapter are the basic-pitch 0.4.0 library defaults
(onset threshold 0.5, frame threshold 0.3, minimum note length 127.70 ms,
melodia trick on). They are not symmetry-model thresholds.
