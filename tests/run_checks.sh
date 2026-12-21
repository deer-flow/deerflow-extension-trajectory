#!/usr/bin/env bash
set -euo pipefail

host=$(cd "${1:?Usage: bash tests/run_checks.sh /path/to/deer-flow}" && pwd -P)
cd "$(dirname "$0")/.."
python="$host/backend/.venv/bin/python"

"$python" -m ruff check --no-cache .
"$python" -m ruff format --check --no-cache .
node --check deerflow_extension_trajectory/static/dist/index.mjs
node --test tests/test_turns.mjs

# Use the same isolated wheel for the Python suite and the browser's Gateway.
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
uv build --wheel --out-dir "$scratch/wheel"
uv pip install --python "$python" --no-deps --target "$scratch/installed" "$scratch"/wheel/*.whl
export PYTHONPATH="$scratch/installed:$host/backend"
export PYTHONSAFEPATH=1 PYTHONDONTWRITEBYTECODE=1
export TRAJECTORY_REQUIRE_WHEEL=1
"$python" -m pytest -p no:cacheprovider -q tests

# Reuse the host's Playwright config and mock API without overwriting host tests.
suite=$(mktemp -d "$host/frontend/tests/e2e/trajectory-XXXXXXXX")
trap 'rm -rf -- "$scratch" "$suite"' EXIT
cp frontend/tests/e2e/trajectory-plugin.spec.ts tests/trajectory_plugin_gateway.py "$suite/"
cd "$host/frontend"
CI=1 pnpm exec playwright test "tests/e2e/${suite##*/}/trajectory-plugin.spec.ts" \
  --project=chromium --workers=1 --retries=0 --reporter=list --output="$scratch/results"
