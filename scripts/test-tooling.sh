#!/usr/bin/env bash
# Run both offline unittest trees: tests/ (cask rewrite, discovery, publishing)
# and scripts/tests/ (resolvers, formula writer, bottles, GUI harness).
# They fake curl and gh on PATH and need uv, jq and Ruby.
#
# Usage: scripts/test-tooling.sh
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in uv jq ruby
do
  command -v "${tool}" >/dev/null || {
    printf 'ERROR: %s is required\n' "${tool}" >&2
    exit 1
  }
done

bash scripts/tap-python.sh -m unittest discover -s tests
bash scripts/tap-python.sh -m unittest discover -s scripts/tests
