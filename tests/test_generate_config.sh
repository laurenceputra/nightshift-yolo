#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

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

recent_a="$(node -e "const d=new Date(Date.now()-10*24*60*60*1000); process.stdout.write(d.toISOString());")"
recent_b="$(node -e "const d=new Date(Date.now()-20*24*60*60*1000); process.stdout.write(d.toISOString());")"
stale="$(node -e "const d=new Date(Date.now()-90*24*60*60*1000); process.stdout.write(d.toISOString());")"

make_repo "${WORKDIR}/active-a" "${recent_a}"
make_repo "${WORKDIR}/active-b" "${recent_b}"
make_repo "${WORKDIR}/stale" "${stale}"

OUT="${WORKDIR}/config.yaml"
TSV="${WORKDIR}/projects.tsv"
"${ROOT}/scripts/generate-config.sh" --workspace "${WORKDIR}" --days 45 --output "${OUT}" --projects-output "${TSV}"

grep -q '/active-a' "${OUT}"
grep -q '/active-b' "${OUT}"
! grep -q '/stale' "${OUT}"
grep -q 'data_path: "~/.codex"' "${OUT}"
grep -q 'data_path: "~/.copilot"' "${OUT}"
grep -q $'^.*/active-a\t' "${TSV}"
grep -q $'^.*/active-b\t' "${TSV}"

COPILOT_ONLY="${WORKDIR}/copilot-only.yaml"
"${ROOT}/scripts/generate-config.sh" --workspace "${WORKDIR}" --days 45 --output "${COPILOT_ONLY}" --copilot
grep -q 'data_path: "~/.copilot"' "${COPILOT_ONLY}"
! grep -q 'data_path: "~/.codex"' "${COPILOT_ONLY}"
