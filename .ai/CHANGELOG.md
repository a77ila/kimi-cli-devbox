# Agent Changelog

Technical history and maintenance tasks for AI coding agents working on
`kimi-cli-devbox`. Keep this file action-oriented: record changed contracts,
file-level implementation details, invariants, and scheduled cleanup work.
The human-facing release notes live in [`/CHANGELOG.md`](../CHANGELOG.md).

## [0.4.0] - 2026-12-11

### Scheduled cleanup: remove legacy session migration in `v0.6.0`

The `/workspace` -> `/workspace/<project-name>` migration shipped in `0.4.0` is
temporary. When preparing `v0.6.0`, delete all of the following together:

- [ ] Delete `.docker/migrate-workspace.sh`.
- [ ] In `.docker/entrypoint.sh`, remove the
      `if [ -n "${PROJECT_NAME:-}" ] && [ -x /usr/local/bin/migrate-workspace.sh ]; then ... fi`
      block and its comment.
- [ ] In `.docker/Dockerfile`, remove
      `COPY migrate-workspace.sh /usr/local/bin/migrate-workspace.sh` and drop
      `/usr/local/bin/migrate-workspace.sh` from the `chmod +x` line.
- [ ] In `.github/workflows/check.yml`, remove
      `test -x .docker/migrate-workspace.sh`,
      `.docker/migrate-workspace.sh` from the `shellcheck` command, the entire
      `Test legacy workspace session migration` step, and
      `&& test -x /usr/local/bin/migrate-workspace.sh` from `Verify image starts`.
- [ ] In `README.md` and `AGENTS.md`, remove the migration bullets and the
      `migrate-workspace.sh` entries in the layout trees.

### Implementation details

- **Workspace mounts** (`.docker/compose.yaml`): `PROJECT_ROOT_DIR` mounts at
  `/workspace/${PROJECT_NAME}` (`working_dir`) and `PROJECT_AGENTS_DIR` at
  `/workspace/${PROJECT_NAME}/.kimi-code`. Kimi displays `basename(workDir)`
  as the project name and computes the session bucket key as
  `wd_<slug>_<sha256(workDir)[0:12]>` (`encodeWorkDirKey`), e.g.
  `/workspace` -> `wd_workspace_c52ddf65534b`.
- **Session migration** (`.docker/migrate-workspace.sh`): runs as root from
  `entrypoint.sh` before the `/home/kimi` `chown` and privilege drop. Merges
  the legacy `/workspace` bucket into the new bucket even if Kimi already
  created the new bucket. Rewrites `session_index.jsonl`, per-session
  `state.json` (`cwd` and `agents.*.homedir`), `projects.json` /
  `workspaces.json`, `workspace-trust/<key>`, and `file-history/<key>`;
  deletes `sessions/.index-cache`; writes timestamped
  `*.pre-workdir-migration-*.bak` backups first. Historical `wire.jsonl`
  payloads are intentionally left untouched.
- **Automatic image rebuilds** (`run-kimi.sh`): `context_hash()` hashes all
  files in `.docker/` via `find ... -exec sha256sum {} + | LC_ALL=C sort |
  sha256sum`. Stored as image label `kimi-cli-devbox.context-hash`; images
  without the label rebuild once automatically. Host-side code must remain
  free of Node/Python/yq dependencies.
- **Skills layout**: canonical skills live at
  `.ai/skills/<category>/<skill-name>/SKILL.md`, registered in Kimi via
  `extra_skill_dirs = [".ai/skills"]` in `config.toml` (`.kimi-code` at the
  repo root is a Docker bind-mount target for `$PROJECT_AGENTS_DIR`). The
  stale `init-project` skill (which assumed the old template workflow) was
  deleted.
- **Validation**: `run-kimi.sh` rejects environment-supplied `PROJECT_NAME`
  values not matching `^[a-z0-9_-]+$`.
