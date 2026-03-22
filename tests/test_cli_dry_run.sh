#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}"' EXIT

export HOME="${TEST_HOME}"

mkdir -p "${HOME}/.codex"
mkdir -p "${HOME}/.copilot"
mkdir -p "${HOME}/.config/gh"
mkdir -p "${HOME}/.ssh"
touch "${HOME}/.gitconfig"
touch "${HOME}/.ssh/config"
touch "${HOME}/.ssh/known_hosts"

git init -q "${WORKDIR}/active"
git -C "${WORKDIR}/active" config user.name "test"
git -C "${WORKDIR}/active" config user.email "test@example.com"
printf 'x\n' > "${WORKDIR}/active/README.md"
git -C "${WORKDIR}/active" add README.md
recent="$(node -e "const d=new Date(Date.now()-5*24*60*60*1000); process.stdout.write(d.toISOString());")"
GIT_AUTHOR_DATE="${recent}" GIT_COMMITTER_DATE="${recent}" git -C "${WORKDIR}/active" commit -q -m init

output="$("${ROOT}/bin/nightshift-yolo" start --workspace "${WORKDIR}" --days 45 --copilot --dry-run)"

printf '%s\n' "${output}" | grep -q 'Generated config:'
printf '%s\n' "${output}" | grep -q 'Active projects: 1'
printf '%s\n' "${output}" | grep -q 'Providers: copilot'
printf '%s\n' "${output}" | grep -q 'docker run'
printf '%s\n' "${output}" | grep -q '/.copilot:/home/nightshift/.copilot'
printf '%s\n' "${output}" | grep -q '/.config/gh:/home/nightshift/.config/gh'
printf '%s\n' "${output}" | grep -q '/home/nightshift/.ssh'
