#!/usr/bin/env bash

: "${NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION:=v9.9.9}"
: "${NIGHTSHIFT_YOLO_CODEX_VERSION:=9.9.8}"
: "${NIGHTSHIFT_YOLO_COPILOT_VERSION:=9.9.7}"

export NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION
export NIGHTSHIFT_YOLO_CODEX_VERSION
export NIGHTSHIFT_YOLO_COPILOT_VERSION

recent_iso() {
  node -e 'const days=Number(process.argv[1]); const d=new Date(Date.now()-days*24*60*60*1000); process.stdout.write(d.toISOString());' "$1"
}

make_repo() {
  local path="$1"
  local when="$2"
  mkdir -p "${path}"
  git init -q "${path}"
  git -C "${path}" config user.name "test"
  git -C "${path}" config user.email "test@example.com"
  printf '%s\n' "${path}" > "${path}/README.md"
  git -C "${path}" add README.md
  GIT_AUTHOR_DATE="${when}" GIT_COMMITTER_DATE="${when}" git -C "${path}" commit -q -m "init"
}

make_commit() {
  local path="$1"
  local when="$2"
  local message="$3"
  GIT_AUTHOR_DATE="${when}" GIT_COMMITTER_DATE="${when}" git -C "${path}" commit -q --allow-empty -m "${message}"
}

make_tag() {
  local path="$1"
  local name="$2"
  local ref="${3:-HEAD}"
  git -C "${path}" tag "${name}" "${ref}"
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  if [[ "${haystack}" != *"${needle}"* ]]; then
    printf 'Expected output to contain: %s\n' "${needle}" >&2
    exit 1
  fi
}

assert_not_contains() {
  local haystack="$1"
  local needle="$2"
  if [[ "${haystack}" == *"${needle}"* ]]; then
    printf 'Did not expect output to contain: %s\n' "${needle}" >&2
    exit 1
  fi
}
