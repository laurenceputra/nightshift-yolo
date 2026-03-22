#!/usr/bin/env bash
set -euo pipefail

INTERVAL_SECONDS="${NIGHTSHIFT_YOLO_INTERVAL_SECONDS:-21600}"
MAX_PROJECTS="${NIGHTSHIFT_YOLO_MAX_PROJECTS:-0}"
MAX_TASKS="${NIGHTSHIFT_YOLO_MAX_TASKS:-1}"
RUN_ONCE="${NIGHTSHIFT_YOLO_RUN_ONCE:-0}"
CONFIG_PATH="${HOME}/.config/nightshift/config.yaml"

if [[ ! -f "${CONFIG_PATH}" ]]; then
  echo "Missing Nightshift config: ${CONFIG_PATH}" >&2
  exit 1
fi

cmd=(nightshift run --yes --max-tasks "${MAX_TASKS}")
if [[ "${MAX_PROJECTS}" != "0" ]]; then
  cmd+=(--max-projects "${MAX_PROJECTS}")
fi

echo "Using config: ${CONFIG_PATH}"
nightshift doctor
nightshift preview --plain --explain || true

while true; do
  printf '[%s] Running: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${cmd[*]}"
  "${cmd[@]}"

  if [[ "${RUN_ONCE}" == "1" ]]; then
    break
  fi

  printf '[%s] Sleeping for %s seconds\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${INTERVAL_SECONDS}"
  sleep "${INTERVAL_SECONDS}"
done

