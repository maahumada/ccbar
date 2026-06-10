# Changelog

All notable changes to this project are documented here. Format based on
[Keep a Changelog](https://keepachangelog.com/); this project aims to follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0]

Initial public release.

### Added
- Producer/consumer architecture coupled only by an on-disk cache contract
  (`docs/cache-contract.md`).
- `core/` — Claude Code hook + statusLine producers: agent state, optional
  Haiku-picked topic icon (opt-in), and rate-limit usage.
- `lib/common.sh` — terminal-PID resolution and the shared
  `ccbar_workspace_states` collection pipeline (reap, idle decay, resolve,
  priority collapse).
- `lib/workspace-resolver/` — pluggable, autodetected resolvers for i3 (X11),
  Sway, and Hyprland.
- `renderers/polybar/` and `renderers/waybar/` — agent + usage modules.
- `install.sh` — generates and optionally merges the Claude Code settings.
- shellcheck + bats CI; test suite under `test/`.
