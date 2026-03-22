#!/usr/bin/env bash
set -euo pipefail

INTERVAL_SECONDS="${NIGHTSHIFT_YOLO_INTERVAL_SECONDS:-21600}"
MAX_PROJECTS="${NIGHTSHIFT_YOLO_MAX_PROJECTS:-0}"
MAX_TASKS="${NIGHTSHIFT_YOLO_MAX_TASKS:-1}"
RUN_ONCE="${NIGHTSHIFT_YOLO_RUN_ONCE:-0}"
IGNORE_BUDGET_RAW="${NIGHTSHIFT_YOLO_IGNORE_BUDGET:-false}"
ENABLED_PROVIDERS_RAW="${NIGHTSHIFT_YOLO_ENABLED_PROVIDERS:-}"
CONFIG_PATH="${HOME}/.config/nightshift/config.yaml"

IGNORE_BUDGET="false"
case "$(printf '%s' "${IGNORE_BUDGET_RAW}" | tr '[:upper:]' '[:lower:]')" in
  true|1|yes|on)
    IGNORE_BUDGET="true"
    ;;
  false|0|no|off|"")
    IGNORE_BUDGET="false"
    ;;
  *)
    echo "Invalid NIGHTSHIFT_YOLO_IGNORE_BUDGET value: ${IGNORE_BUDGET_RAW}" >&2
    exit 1
    ;;
esac

enabled_providers="$(printf '%s' "${ENABLED_PROVIDERS_RAW}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
codex_enabled='false'
copilot_enabled='false'
if [[ ",${enabled_providers}," == *",codex,"* ]]; then
  codex_enabled='true'
fi
if [[ ",${enabled_providers}," == *",copilot,"* ]]; then
  copilot_enabled='true'
fi

if [[ ! -f "${CONFIG_PATH}" ]]; then
  echo "Missing Nightshift config: ${CONFIG_PATH}" >&2
  exit 1
fi

cmd=(nightshift run --yes --max-tasks "${MAX_TASKS}")
preview_cmd=(nightshift preview --plain --explain)
apply_ignore_budget='false'
if [[ "${MAX_PROJECTS}" != "0" ]]; then
  cmd+=(--max-projects "${MAX_PROJECTS}")
fi
if [[ "${IGNORE_BUDGET}" == "true" ]]; then
  if [[ "${copilot_enabled}" == "true" && "${codex_enabled}" == "false" ]]; then
    apply_ignore_budget='true'
    cmd+=(--ignore-budget)
  elif [[ "${codex_enabled}" == "true" ]]; then
    echo "NIGHTSHIFT_YOLO_IGNORE_BUDGET requested, but codex is enabled; enforcing budget checks."
  else
    echo "NIGHTSHIFT_YOLO_IGNORE_BUDGET requested, but copilot-only mode is not active; enforcing budget checks."
  fi
fi

if [[ "${apply_ignore_budget}" == 'true' ]]; then
  preview_cmd+=(--ignore-budget)
fi

echo "Using config: ${CONFIG_PATH}"
nightshift doctor
"${preview_cmd[@]}" || true

while true; do
  printf '[%s] Running: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${cmd[*]}"
  "${cmd[@]}"

  if [[ "${RUN_ONCE}" == "1" ]]; then
    break
  fi

  printf '[%s] Sleeping for %s seconds\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${INTERVAL_SECONDS}"
  sleep "${INTERVAL_SECONDS}"
done
