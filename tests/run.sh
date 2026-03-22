#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash -n "${ROOT}/bin/nightshift-yolo"
bash -n "${ROOT}/scripts/generate-config.sh"
bash -n "${ROOT}/docker/entrypoint.sh"
bash -n "${ROOT}/docker/run-loop.sh"
bash -n "${ROOT}/install.sh"

"${ROOT}/tests/test_generate_config.sh"
"${ROOT}/tests/test_cli_dry_run.sh"

echo "All tests passed."
