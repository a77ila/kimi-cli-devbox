# Changelog

A human-readable history of notable changes to **kimi-cli-devbox**.
For internal technical details and maintenance tasks aimed at AI coding
agents, see [`.ai/CHANGELOG.md`](.ai/CHANGELOG.md).

## [0.4.0] - 2026-12-11

### What changed

- **Projects are now shown by name in Kimi Code.** Previously every project
  was mounted at `/workspace`, so Kimi labelled every session with the generic
  name `workspace`. Each project is now mounted at `/workspace/<project-name>`,
  and its AI instructions directory at `/workspace/<project-name>/.kimi-code`.
- **Automatic rebuilds when launcher scripts change.** If the Dockerfile or
  container startup scripts change, the next `./run-kimi.sh` run rebuilds the
  Docker image automatically — you no longer need to remember to run
  `./run-kimi.sh build` manually.
- **Safer project names.** Names supplied through `PROJECT_NAME` are now
  checked against the same rules as `projects.yaml` (lowercase letters,
  digits, underscores, and hyphens).
- **Skills moved to `.ai/skills/`.** Skills now live in subject-based folders
  under `.ai/skills/<category>/` (registered with `extra_skill_dirs` in
  `config.toml`). The outdated `init-project` skill was removed.

### Added

- **One-time session migration.** The first time you start each project on
  this version, existing sessions from the old `/workspace` path are moved
  into the new `/workspace/<project-name>` path automatically, including any
  sessions you already started at the new path. Backup copies of the session
  index and project list are saved in
  `.docker_data/kimi-home/<project-name>/.kimi-code/` before any changes.

> **WARNING — Migrate your sessions before upgrading to 0.6.0**
>
> Kimi stores chat sessions separately for each folder path. This release
> includes a temporary migration tool that moves your old `/workspace`
> sessions to the new project folder. **Version 0.6.0 will remove that
> migration tool.**
>
> To keep your chat history visible under each project:
>
> 1. Close any running Kimi sessions for a project.
> 2. Start each of your projects at least once with **0.4.0** (or **0.5.0**)
>    and confirm your previous sessions appear in the sidebar under the
>    project name.
> 3. Only then upgrade to **0.6.0** or later.
>
> If you skip straight from **0.3.0** (or earlier) to **0.6.0** or later, your
> old sessions are not deleted from disk, but they will stay grouped under
> `workspace` instead of appearing under your project.

## [0.3.0] - 2026-11-24

### Added

- Projects can choose their own Docker base image with an optional `image` key
  in `projects.yaml` (or the `PROJECT_IMAGE` environment variable). For
  example, `image: php:8.3-cli` gives you PHP, Composer, and PHPUnit out of
  the box, with Kimi Code and Node.js 22 installed on top. Alpine and
  Debian/Ubuntu base images are supported.
- Projects with a custom base image get their own Docker image
  (`kimi-cli-devbox-<name>:latest`), rebuilt automatically when the base image
  or `KIMI_VERSION` changes.

### Changed

- `./run-kimi.sh build` now builds the image for the selected project.
- `.docker/compose.yaml` uses the prebuilt image instead of building it.
- The container startup script drops root privileges using whichever tool the
  base image provides (`su-exec`, `gosu`, or `runuser`).

## [0.2.3] - 2026-09-22

### Changed

- Base image upgraded from `alpine:3.20` to `alpine:3.22`.
- Added `shellcheck` and `python3` to the container image.

### Removed

- Removed the bundled `init-project` skill.

## [0.2.2] - 2026-08-14

### Removed

- The launcher no longer creates `AGENTS.md` or `INSTRUCTIONS.md` symlinks in
  your project folder. If a project needs a root-level `AGENTS.md`, keep it in
  the project repository itself. Remove any leftover symlinks from earlier
  versions manually.

## [0.2.1] - 2026-08-05

### Added

- The terminal tab/window title now shows `kimi: <project-name>` so you can
  tell concurrent sessions apart.

### Changed

- All projects without a custom base image share one Docker image
  (`kimi-cli-devbox:latest`).
- Each project now has its own isolated Kimi data directory under
  `.docker_data/kimi-home/<project-name>` (sessions, config, credentials).
- The startup script no longer changes ownership of your project files; only
  the Kimi data directory is adjusted.

### Fixed

- `./run-kimi.sh build` no longer fails with "PROJECT_NAME is not set".
- Fixed duplicate image builds caused by mismatched image names.
- Fixed a startup crash when a leftover `AGENTS.md`/`INSTRUCTIONS.md` symlink
  pointed to a missing file.
- Corrected documentation about project-folder changes and custom-agent paths.

## [0.0.1]

### Added

- Initial release.
