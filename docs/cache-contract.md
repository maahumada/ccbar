# Cache contract

This is the only coupling between **producers** (the Claude Code hooks in
`core/`) and **consumers** (the renderers in `renderers/`). Anything that
respects this contract — a polybar module, a waybar custom module, a tmux
statusline, your own script in any language — can render ccbar without touching
the producer code.

## Location

```
$CCBAR_CACHE/            # default: ${XDG_CACHE_HOME:-$HOME/.cache}/ccbar
├── usage.json           # rate-limit snapshot
└── agents/
    ├── <terminal_pid>   # one file per active session, keyed by terminal PID
    └── icons/
        └── <terminal_pid>   # optional topic glyph for that session
```

`$CCBAR_CACHE` can be overridden in the environment; producers and renderers
read the same variable, so they stay in sync.

`<terminal_pid>` is the PID of the **terminal-emulator process** that the window
manager places on a workspace (resolved by walking up `/proc` from the hook
process until a known terminal is hit — see `lib/common.sh`). Keying on the
terminal, not the `claude` process, is what lets a renderer map a session to a
live workspace and follow it if you move the window.

## `usage.json`

Written by `core/usage-tap.sh` (a Claude Code `statusLine` command) on every
turn. Shape:

```json
{
  "rate_limits": { "five_hour": { "used_percentage": 42.7 } },
  "captured_at": 1781100000
}
```

- `rate_limits` is passed through verbatim from the statusLine payload, so any
  field Claude Code exposes there is available (e.g. weekly windows). Renderers
  should treat missing fields as absent and degrade gracefully.
- `captured_at` is a Unix epoch (seconds). Renderers use it to detect a stale
  cache (Claude Code not running) and mark the reading accordingly.

> The exact `rate_limits` schema is owned by Claude Code and may change between
> versions. Producers copy it as-is; renderers must not assume fields exist.

## `agents/<terminal_pid>`

Written by `core/state.sh`, one file per session. Tab-separated:

```
<state>\t<epoch>
```

- `state` ∈ `working` | `done` | `blocked`. (`idle` is **not** stored — it is
  derived by a renderer from `done` + an age threshold.)
- `epoch` is when the state was last written (Unix seconds).

State transitions (driven by Claude Code hook events):

| Event                         | State     |
|-------------------------------|-----------|
| `UserPromptSubmit`            | `working` |
| `PostToolUse`                 | `working` |
| `Stop`                        | `done`    |
| `Notification` (permission)   | `blocked` |
| `SessionEnd`                  | file removed (+ its icon) |

`PostToolUse → working` is what clears a `blocked` badge: after you answer a
permission prompt and the agent runs its next tool, it leaves `blocked` instead
of staying stuck until the next `Stop`.

### Renderer-side derived states

- **`idle`** — a `done` file whose `epoch` is older than the renderer's
  threshold (the reference renderers use 600s). Lets a finished-long-ago session
  visually recede.
- **Per-workspace collapse** — if two sessions share a workspace, a renderer
  picks the highest-priority state: `blocked` > `working` > `done` > `idle`.

### Lifecycle / cleanup

Producers only ever write or delete-on-`SessionEnd`. Renderers are expected to
**reap** entries whose `<terminal_pid>` no longer exists in `/proc` (covers
sessions whose terminal was killed without a clean `SessionEnd`). The reference
renderers do this on every tick.

## `agents/icons/<terminal_pid>` (optional)

Written by `core/icon.sh` (opt-in; see its privacy note). Tab-separated:

```
<glyph>\t<session_id>
```

- `glyph` is a single Nerd Font glyph classifying the session's topic.
- `session_id` lets a producer detect that the cached icon belongs to the
  current session vs. a recycled PID; a renderer can ignore it and just show
  the glyph.

If the file is absent (icons disabled, or the classification hasn't completed
yet), renderers simply show the state with no topic glyph.

## Workspace resolution

Mapping `<terminal_pid> → workspace` is WM-specific and lives behind
`lib/workspace-resolver/`. Each resolver prints `"<pid>\t<workspace>"` for every
managed window; `detect.sh` autodetects the compositor (override with
`$CCBAR_WM`). Supported: i3 (X11), Sway, Hyprland. Add another by dropping a
script with the same output contract.
