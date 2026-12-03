#!/usr/bin/env bash
# Run the Shiny smoke test and the Shiny test suite from a copy of shiny/
# that cannot see the rest of the repository.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="$(mktemp -d)"
cleanup() { rm -rf "$dest"; }
trap cleanup EXIT

cp -a "$root/shiny" "$dest/shiny"
if [[ -d "$dest/analysis" || -d "$dest/src" || -d "$dest/samples" ]]; then
  echo "isolated copy unexpectedly contains repository files outside shiny/" >&2
  exit 1
fi

cd "$dest"
Rscript shiny/smoke.R
Rscript shiny/tests/run_tests.R
echo "isolated shiny check ok: $dest"
