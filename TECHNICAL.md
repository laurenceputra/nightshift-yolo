# Technical Notes

## Runtime model

The launcher builds a local image containing:

- `nightshift`
- `codex`
- `git`, `gh`, and SSH tooling

The `start` command:

1. Resolves a workspace root, defaulting to the current working directory.
2. Scans top-level child directories for git repos with a commit in the last N days.
3. Writes a generated Nightshift config into a workspace-specific state directory.
4. Starts a detached Docker container that loops `nightshift run --yes`.

Provider activation is controlled at launcher time:

- No provider flags: enable both Codex and Copilot, preferring Codex first
- `--codex`: enable only Codex
- `--copilot`: enable only Copilot

## State layout

State is stored under:

`$XDG_STATE_HOME/nightshift-yolo/<workspace-hash>/`

This keeps generated configs and container home state outside all managed repos.

## Security posture

This repo is intentionally "yolo":

- Nightshift config enables Codex with `dangerously_bypass_approvals_and_sandbox: true`.
- Nightshift config enables Copilot with `dangerously_skip_permissions: true`.
- The container can push branches/PRs using your mounted SSH agent.

This is broad write capability by design. Use it only for workspaces you trust.
