#!/usr/bin/env bash
# Prove shiny/engine/_vendor supplies mido to a Python that does not have it installed.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
if command -v python3 >/dev/null 2>&1; then
  base_py="python3"
elif command -v python >/dev/null 2>&1; then
  base_py="python"
else
  echo "unavailable: Python was not found." >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
isolated="$base_py"
isolated_args=()
if "$base_py" -m venv "$work/nomido" >/dev/null 2>&1; then
  isolated="$work/nomido/bin/python"
else
  # No venv support. -S skips site-packages, so an installed mido is invisible.
  isolated_args=(-S)
fi

if "$isolated" "${isolated_args[@]}" -c "import mido" >/dev/null 2>&1; then
  echo "isolated Python can import mido; the check is not isolated" >&2
  exit 1
fi

export PYTHONPATH="${root}/shiny/engine:${root}/shiny/engine/_vendor"
"$isolated" "${isolated_args[@]}" -c 'import importlib.metadata as md, mido, midi_symmetry, os, sys
mido_file = os.path.realpath(mido.__file__)
engine_file = os.path.realpath(midi_symmetry.__file__)
vendor = os.path.realpath(os.path.join("'"${root}"'", "shiny", "engine", "_vendor"))
engine = os.path.realpath(os.path.join("'"${root}"'", "shiny", "engine"))
if not mido_file.startswith(vendor + os.sep):
    raise SystemExit("mido did not come from the vendor folder: " + mido_file)
if not engine_file.startswith(engine + os.sep):
    raise SystemExit("midi_symmetry did not come from shiny/engine: " + engine_file)
version = md.version("mido")
print("MIDI engine available: python %d.%d, mido %s" % (sys.version_info[0], sys.version_info[1], version))
'
out="${work}/export"
"$isolated" "${isolated_args[@]}" -m midi_symmetry state-export \
  "${root}/shiny/engine/midi_symmetry/samples/symmetric.mid" \
  --out-dir "$out" --song-id symmetric --display-name symmetric.mid
test -s "${out}/states.csv"
echo "vendored mido check ok"
