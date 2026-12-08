FROM ghcr.io/astral-sh/uv:0.13.9 AS uv

FROM eddelbuettel/r2u:noble
COPY --from=uv /uv /usr/local/bin/uv

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl ffmpeg fonts-dejavu-core git python3 util-linux zip \
      r-cran-bslib r-cran-dplyr r-cran-dt r-cran-ggplot2 r-cran-jsonlite \
      r-cran-plotly r-cran-processx r-cran-readr r-cran-scales r-cran-shiny \
      r-cran-tibble r-cran-tidyr \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 midi \
    && install -d -o midi -g midi /opt/models

ENV UV_LINK_MODE=hardlink \
    UV_NO_PROGRESS=1 \
    UV_SYSTEM_CERTS=1 \
    PATH=/opt/midi-venv/bin:$PATH

RUN --mount=type=bind,target=/build-input \
    install -d /opt/midi-symmetry \
    && cd /opt/midi-symmetry \
    && cp -R /build-input/pyproject.toml /build-input/README.md /build-input/src \
             /build-input/scripts /build-input/shiny . \
    && chmod -R a+rX /opt/midi-symmetry \
    && install -m 755 /build-input/deploy/audio-worker /build-input/deploy/setup-audio-models /usr/local/bin/ \
    && uv venv --python /usr/bin/python3 /opt/midi-venv \
    && uv pip install --python /opt/midi-venv/bin/python --no-cache .

ENV PORT=8080 \
    MIDI_SYMMETRY_AUDIO_BIN=/usr/local/bin/audio-worker \
    MIDI_SYMMETRY_SHINY_HOST=0.0.0.0 \
    OMP_NUM_THREADS=2 \
    VROOM_THREADS=2
EXPOSE 8080
USER midi
CMD ["sh", "-c", "export MIDI_SYMMETRY_SHINY_PORT=\"$PORT\"; exec /opt/midi-symmetry/scripts/transcription/run-shiny /opt/models/mt3 /opt/models/onsets-and-frames"]
