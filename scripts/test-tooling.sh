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

# uv also puts the managed interpreter first on PATH for the fake curl and gh scripts.
uv run --no-project --managed-python --python 3.15 python -m unittest discover -s tests
uv run --no-project --managed-python --python 3.15 python -m unittest discover -s scripts/tests
