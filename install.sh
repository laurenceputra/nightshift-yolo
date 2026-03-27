#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${NIGHTSHIFT_YOLO_INSTALL_DIR:-${HOME}/.nightshift-yolo}"
BIN_DIR="${NIGHTSHIFT_YOLO_BIN_DIR:-${HOME}/.local/bin}"
TARGET="${BIN_DIR}/nightshift-yolo"

mkdir -p "${INSTALL_DIR}"

REPO_REAL="$(cd "${REPO_DIR}" && pwd -P)"
INSTALL_REAL="$(cd "${INSTALL_DIR}" && pwd -P)"

case "${INSTALL_REAL}" in
  "${REPO_REAL}"/*)
    printf 'Refusing to install inside source tree: %s\n' "${INSTALL_REAL}" >&2
    exit 1
    ;;
esac

cleanup_install_dir() {
  local entry base
  shopt -s dotglob nullglob
  for entry in "${INSTALL_DIR}"/*; do
    base="$(basename "${entry}")"
    case "${base}" in
      nightshift-yolo.yaml|.nightshift-yolo.yaml)
        continue
        ;;
    esac
    rm -rf "${entry}"
  done
  shopt -u dotglob nullglob
}

copy_runtime_files() {
  mkdir -p "${INSTALL_DIR}/bin" "${INSTALL_DIR}/scripts" "${INSTALL_DIR}/docker"
  cp "${REPO_DIR}/bin/nightshift-yolo" "${INSTALL_DIR}/bin/nightshift-yolo"
  cp "${REPO_DIR}/scripts/generate-config.sh" "${INSTALL_DIR}/scripts/generate-config.sh"
  cp "${REPO_DIR}/scripts/scan-dependency-risks.sh" "${INSTALL_DIR}/scripts/scan-dependency-risks.sh"
  cp "${REPO_DIR}/docker/entrypoint.sh" "${INSTALL_DIR}/docker/entrypoint.sh"
  cp "${REPO_DIR}/docker/run-loop.sh" "${INSTALL_DIR}/docker/run-loop.sh"
  cp "${REPO_DIR}/Dockerfile" "${INSTALL_DIR}/Dockerfile"
  cp "${REPO_DIR}/VERSION" "${INSTALL_DIR}/VERSION"
  cp "${REPO_DIR}/nightshift-yolo.yaml.sample" "${INSTALL_DIR}/nightshift-yolo.yaml.sample"
}

cleanup_install_dir
copy_runtime_files

if ! mkdir -p "${BIN_DIR}" >/dev/null 2>&1; then
  BIN_DIR="${INSTALL_DIR}/dist/bin"
  TARGET="${BIN_DIR}/nightshift-yolo"
  mkdir -p "${BIN_DIR}"
fi

ln -snf "${INSTALL_DIR}/bin/nightshift-yolo" "${TARGET}"
chmod +x \
  "${INSTALL_DIR}/bin/nightshift-yolo" \
  "${INSTALL_DIR}/scripts/generate-config.sh" \
  "${INSTALL_DIR}/scripts/scan-dependency-risks.sh"

printf 'Installed runtime to %s\n' "${INSTALL_DIR}"
printf 'Installed %s -> %s\n' "${TARGET}" "${INSTALL_DIR}/bin/nightshift-yolo"
if [[ ! -f "${INSTALL_DIR}/nightshift-yolo.yaml" && ! -f "${INSTALL_DIR}/.nightshift-yolo.yaml" ]]; then
  printf 'Sample config: %s\n' "${INSTALL_DIR}/nightshift-yolo.yaml.sample"
fi

case ":${PATH}:" in
  *":${BIN_DIR}:"*)
    ;;
  *)
    printf 'Add %s to PATH if needed.\n' "${BIN_DIR}"
    ;;
esac
