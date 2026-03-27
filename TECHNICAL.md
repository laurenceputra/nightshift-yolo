# Technical Notes

## Runtime model

The launcher keeps Nightshift CLI concerns on the host side and runs Nightshift itself inside Docker.

`start` does this:

1. Resolves the workspace root.
2. Builds the effective launcher settings from CLI flags, environment variables, and built-in defaults.
3. Renders a Nightshift config through `scripts/generate-config.sh`.
4. Runs preflight checks before detached startup.
5. Persists the generated config and launch metadata for successful non-dry-run starts.
6. Starts the `nightshift-yolo-loop` container entrypoint.

`config`, `preflight`, and `start --dry-run` render the same effective config, but they do so into temporary files and do not write the normal generated-config path.

When native image validation is needed, the launcher also creates a temporary container home directory, mounts the rendered config there, and runs Nightshift against that temporary home instead of the persisted launcher state path.

## Budget settings flow

Budget settings follow this precedence order:

1. CLI flags
2. environment variables
3. built-in defaults

Current first-pass defaults are:

- `budget.mode: daily`
- `budget.max_percent: 80`
- `budget.reserve_percent: 20`
- `budget.billing_mode: subscription`
- `budget.calibrate_enabled: true`
- `budget.snapshot_interval: 30m`

The launcher passes those values into `scripts/generate-config.sh`, which is the single source of truth for rendering:

- the `budget` block
- provider preference and enabled provider blocks
- the final filtered `projects` list
- summary metadata used by `config`, `preflight`, `start --dry-run`, `start`, and `status`

## Project filtering model

Project resolution happens entirely inside `scripts/generate-config.sh`.

Base project set:

- default: top-level child repos with a commit in the last `--days` window
- override: `--projects-file`, which replaces activity-based discovery for that run

Then the generator applies explicit filters in this order:

1. add validated `--include` repos
2. deduplicate normalized repo roots
3. remove validated `--exclude` repos, with exclude winning over include

Path handling rules:

- CLI include/exclude paths may be workspace-relative or absolute
- include/exclude subdirectories resolve to their containing repo root
- user-facing project lists are written as workspace-relative paths
- generated Nightshift config still uses absolute repo paths
- `--projects-file` may be absolute or current-working-directory-relative, but its entries must be workspace-relative
- blank lines and `#` comments in project manifests are ignored

## Preflight checks

`preflight` and the internal preflight step run by `start` validate:

- Docker CLI availability
- Docker daemon reachability
- workspace existence
- at least one resolved project after filtering
- successful config rendering without persisting the normal generated-config path
- successful runtime resolution of concrete Nightshift, Codex, and Copilot versions for the Docker image
- a Docker image refresh/build when the selected image is missing or its embedded tool-version labels do not match the newly resolved versions
- `nightshift doctor` and `nightshift run --dry-run --yes --max-projects 1 --max-tasks 1` inside the image against the rendered temporary config
- Codex auth material when Codex is enabled
- Copilot auth material when Copilot is enabled
- GitHub CLI auth when Copilot is enabled, otherwise informational only
- SSH agent availability when any resolved repo uses an SSH remote

Hard failures return exit code `1`. Warnings do not block `preflight`, and `start` continues when only warnings are present.

## Startup failure visibility

Detached `start` waits up to 10 seconds after `docker run -d` returns. If the container reaches `exited` or `dead` inside that window, the launcher treats startup as failed and prints the last 50 log lines.

Foreground runs skip that detached-health polling path and leave immediate debugging to Docker's direct output.

## Status and launch state

Successful detached starts persist a small launcher state file alongside the generated config. That state records:

- launch timestamp
- generated-config hash
- selected Docker image reference and image ID when available
- launch-time provider summary
- launch-time budget summary
- launch-time project count and project list

`status` compares the last successful launch state against a freshly rendered in-memory config for the workspace. Drift is reported for config, provider, budget, project, and image differences when they can be detected.

## State layout

Workspace-specific launcher state lives under:

```text
$XDG_STATE_HOME/nightshift-yolo/<workspace-hash>/
```

The launcher stores:

- `home/.config/nightshift/config.yaml` as the persisted generated config for real starts
- `active-projects.txt` as the latest launched project list
- `last-launch.env` as launch metadata
- `last-launch-projects.txt` as the launch-time project snapshot

## Version strategy

The Dockerfile no longer embeds `latest` for Nightshift, Codex, or Copilot. Instead, the launcher resolves concrete upstream versions at runtime and passes them into `docker build` as build args.

Current resolution sources are:

- Nightshift: GitHub releases API for `marcus/nightshift`
- Codex: npm registry `@openai/codex`
- Copilot: npm registry `@github/copilot`

Optional environment overrides are available for deterministic testing or manual pinning:

- `NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION`
- `NIGHTSHIFT_YOLO_CODEX_VERSION`
- `NIGHTSHIFT_YOLO_COPILOT_VERSION`

Image refresh behavior follows these rules:

- `docker build --pull` is always used when a build is needed
- the selected image carries labels for the embedded Nightshift, Codex, and Copilot versions
- when the runtime-resolved versions match the existing image labels, Docker can reuse cached install layers
- when any resolved version changes, the launcher rebuilds the image with the new concrete build args

Version reporting follows these rules:

- `version` always reports the launcher version and the selected image reference
- `version` reports runtime-resolved requested versions even before an image is available
- if the selected image is locally available and Docker is reachable, the launcher reports both image-label versions and effective binary versions from the image
- if the image is unavailable, image and effective versions are reported as unavailable

## Dependency risk scanner

`dependency-risk` delegates to `scripts/scan-dependency-risks.sh`, which intentionally stays static and offline. The command only inspects local runtime files shipped with the launcher install, so it remains deterministic and side-effect free.

Current heuristics inspect:

- `Dockerfile` for `FROM` lines that use mutable tags instead of digests
- `Dockerfile` for `apt-get install` packages that are not version-pinned
- `bin/nightshift-yolo` for runtime resolution of the latest Nightshift, Codex, and Copilot versions
- `bin/nightshift-yolo` for `docker build --pull`, which refreshes upstream layers during image rebuilds
- `bin/nightshift-yolo` for host-side `node -e` helpers that keep part of launcher behavior outside Docker

The scanner does not query live vulnerability databases, registry advisory APIs, or transitive dependency graphs. Findings are explanatory heuristics with source file references, evidence, and rationale so future maintenance can keep the implementation aligned with the documented scope.

## Host/runtime dependencies

The launcher still depends on some host-side tools even though Nightshift runs in Docker:

- Node.js for date/path helpers used during config generation
- Node.js HTTPS requests for runtime Nightshift/Codex/Copilot version resolution
- Git for repo discovery and SSH-remote inspection
- Docker for image/container lifecycle
- GitHub CLI and host auth material for Copilot-enabled preflight/start flows
