#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${NIGHTSHIFT_YOLO_BIN_DIR:-${HOME}/.local/bin}"
TARGET="${BIN_DIR}/nightshift-yolo"

if ! mkdir -p "${BIN_DIR}" >/dev/null 2>&1; then
  BIN_DIR="${REPO_DIR}/dist/bin"
  TARGET="${BIN_DIR}/nightshift-yolo"
  mkdir -p "${BIN_DIR}"
fi

ln -snf "${REPO_DIR}/bin/nightshift-yolo" "${TARGET}"
chmod +x "${REPO_DIR}/bin/nightshift-yolo" "${REPO_DIR}/scripts/generate-config.sh"

printf 'Installed %s -> %s\n' "${TARGET}" "${REPO_DIR}/bin/nightshift-yolo"

case ":${PATH}:" in
  *":${BIN_DIR}:"*)
    ;;
  *)
    printf 'Add %s to PATH if needed.\n' "${BIN_DIR}"
    ;;
esac
