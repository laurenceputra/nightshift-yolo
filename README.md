# nightshift-yolo

`nightshift-yolo` is a standalone Dockerized Nightshift runner for the repos under a workspace root. It does not modify the tracked files inside those repos. It builds a Nightshift config from recently active git repos, mounts the workspace into a container, and runs Nightshift in detached "yolo" mode using the Codex provider.

## What it does

- Scans the current working directory for top-level git repos with commit activity in the last 45 days.
- Generates a Nightshift config that targets only those active repos.
- Runs Nightshift inside Docker with Codex configured for bypass/approval-free execution.
- Mounts your local `~/.codex` auth and SSH agent into the container so Nightshift can authenticate and push branches or PRs.
- Installs a `nightshift-yolo` command that can start the detached runner from the current working directory.

## Install

Run from this repo:

```bash
./install.sh
```

If `~/.local/bin` is on your `PATH`, this installs `nightshift-yolo`.

## Usage

From the workspace root:

```bash
nightshift-yolo start
nightshift-yolo status
nightshift-yolo logs
nightshift-yolo stop
```

Useful options:

```bash
nightshift-yolo start --days 45 --interval 21600 --max-tasks 1
nightshift-yolo start --workspace /workspace --rebuild
nightshift-yolo config
nightshift-yolo start --dry-run
```

## Requirements

- Docker with a running daemon
- A valid Codex CLI login in `~/.codex`
- SSH agent access for git push operations when using SSH remotes

## Included snapshot

The repo includes a generated snapshot for `/workspace` on 2026-03-21. The dynamic generator is the source of truth for future runs.

