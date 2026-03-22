#!/usr/bin/env bash
set -euo pipefail

HOST_UID="${HOST_UID:-1000}"
HOST_GID="${HOST_GID:-1000}"
HOST_USER="${HOST_USER:-nightshift}"
HOST_GROUP="${HOST_GROUP:-nightshift}"
TARGET_HOME="${HOME:-/home/nightshift}"

if ! getent group "${HOST_GID}" >/dev/null 2>&1; then
  groupadd -g "${HOST_GID}" "${HOST_GROUP}" >/dev/null 2>&1 || true
fi

if ! getent passwd "${HOST_UID}" >/dev/null 2>&1; then
  useradd -m -d "${TARGET_HOME}" -s /bin/bash -u "${HOST_UID}" -g "${HOST_GID}" "${HOST_USER}" >/dev/null 2>&1 || true
fi

mkdir -p "${TARGET_HOME}"
chown -R "${HOST_UID}:${HOST_GID}" "${TARGET_HOME}" >/dev/null 2>&1 || true

exec gosu "${HOST_UID}:${HOST_GID}" "$@"

