#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

bash -n "${ROOT}/bin/nightshift-yolo"
bash -n "${ROOT}/scripts/generate-config.sh"
bash -n "${ROOT}/docker/entrypoint.sh"
bash -n "${ROOT}/docker/run-loop.sh"
bash -n "${ROOT}/install.sh"
bash -n "${ROOT}/tests/helpers.sh"
bash -n "${ROOT}/tests/test_cli_env.sh"
bash -n "${ROOT}/tests/test_build_versions.sh"
bash -n "${ROOT}/tests/test_preflight.sh"
bash -n "${ROOT}/tests/test_status.sh"
bash -n "${ROOT}/tests/test_changelog.sh"
bash -n "${ROOT}/tests/test_start_failure.sh"
bash -n "${ROOT}/tests/test_run_loop_ignore_budget.sh"
bash -n "${ROOT}/tests/test_yaml_config.sh"
bash -n "${ROOT}/tests/test_install.sh"

"${ROOT}/tests/test_generate_config.sh"
"${ROOT}/tests/test_cli_dry_run.sh"
"${ROOT}/tests/test_cli_env.sh"
"${ROOT}/tests/test_build_versions.sh"
"${ROOT}/tests/test_preflight.sh"
"${ROOT}/tests/test_status.sh"
"${ROOT}/tests/test_changelog.sh"
"${ROOT}/tests/test_start_failure.sh"
"${ROOT}/tests/test_run_loop_ignore_budget.sh"
"${ROOT}/tests/test_yaml_config.sh"
"${ROOT}/tests/test_install.sh"

echo "All tests passed."
