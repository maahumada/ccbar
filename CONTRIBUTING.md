# Contributing to ccbar

Thanks for taking a look! The most useful contributions are **new renderers**
(for other bars) and **new workspace resolvers** (for other compositors). Both
plug into the same on-disk contract, so neither touches the producer code.

Please read [`docs/cache-contract.md`](docs/cache-contract.md) first — it's the
whole interface.

## Adding a renderer

A renderer reads `$CCBAR_CACHE/agents/*` (+ optional `icons/`) and `usage.json`,
maps each terminal PID to a workspace via `lib/workspace-resolver/detect.sh`,
and draws whatever your bar expects.

1. Create `renderers/<bar>/` with one script per module (`agents`, `usage`).
2. Reap dead sessions: skip/clean entries whose `<terminal_pid>` is gone from
   `/proc` (see the reference polybar renderer).
3. Derive `idle` and collapse multiple sessions per workspace by priority
   (`blocked` > `working` > `done` > `idle`).
4. Add a short setup snippet to the README.

Look at `renderers/polybar/` as the reference implementation.

## Adding a workspace resolver

A resolver is a script that prints `"<pid>\t<workspace>"` for every managed
window, one per line. That's the entire contract.

1. Add `lib/workspace-resolver/<wm>.sh`.
2. Wire detection into `lib/workspace-resolver/detect.sh` (env var + autodetect).
3. Keep it dependency-light and exit 0 silently if its CLI isn't present.

## Conventions

- POSIX-friendly `bash`; no non-portable GNU-isms where avoidable.
- Run `shellcheck` on changed scripts (`shellcheck **/*.sh`).
- `bash -n` must pass.
- Keep producers free of any bar/WM specifics — that's what renderers and
  resolvers are for.

## Commit / PR

- Small, focused PRs. Describe what bar/WM you tested on.
- By contributing you agree your work is licensed under the project's
  [MIT license](LICENSE).
