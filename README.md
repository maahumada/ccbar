# ccbar

[![CI](https://github.com/maahumada/ccbar/actions/workflows/ci.yml/badge.svg)](https://github.com/maahumada/ccbar/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Bars: polybar · waybar](https://img.shields.io/badge/bars-polybar%20%C2%B7%20waybar-informational)
![WMs: i3 · sway · hyprland](https://img.shields.io/badge/wm-i3%20%C2%B7%20sway%20%C2%B7%20hyprland-informational)

**See your parallel [Claude Code](https://claude.com/claude-code) agents — their
state and your rate-limit usage — right in your status bar.**

Run several Claude Code sessions across your workspaces and ccbar gives you, at a
glance: who's working, who's done, who's **blocked waiting on you**, plus how
much of your 5-hour rate limit you've burned. Each badge can also show a topic
icon that [Haiku](https://claude.com/claude-code) picks for the session.

> ⚠️ **Pre-release (v0.x).** Ships renderers for **polybar** (i3/X11) and
> **waybar** (Hyprland/Sway). The core is bar-agnostic — see
> [the cache contract](docs/cache-contract.md) to wire your own.

<!-- demo.gif goes here once recorded: 3 agents across workspaces, badges
     flipping between state and the Haiku-picked topic icon, usage bar filling.
     <p align="center"><img src="docs/media/demo.gif" alt="ccbar demo" width="640"></p> -->


## How it works

ccbar splits cleanly into **producers** and **consumers**, coupled only by a
small on-disk contract:

```
Claude Code hooks ─► core/ (producers) ─► ~/.cache/ccbar/ ─► renderers/ (your bar)
                                          (the contract)      └─ workspace resolver
                                                                 (i3 / sway / hyprland)
```

- **`core/`** — tiny scripts wired to Claude Code hooks + statusLine. They write
  agent state, an optional topic glyph, and your rate-limit snapshot to
  `~/.cache/ccbar/`. Nothing bar-specific.
- **`renderers/`** — read that cache and draw a badge strip for your bar.
- **`lib/workspace-resolver/`** — the only WM-specific part: maps a session's
  terminal to its workspace (i3, Sway, Hyprland).

Anything that respects [`docs/cache-contract.md`](docs/cache-contract.md) can
render ccbar — in any language, for any bar.

## States

| Glyph | State   | When                                                        |
|-------|---------|-------------------------------------------------------------|
| ◐     | working | between a prompt/tool-use and the next stop                 |
| ●     | done    | finished, waiting for your next prompt                      |
| ○     | idle    | done for a while (decays after ~10 min)                     |
| ▲     | blocked | waiting on a permission/elicitation prompt — **never hidden** |

## Quick start

Requires `bash`, `jq`, a [Nerd Font](https://www.nerdfonts.com/) for the glyphs,
Claude Code, and one of: i3 (`i3-msg` + `xprop`), Sway (`swaymsg`), or Hyprland
(`hyprctl`).

```bash
git clone https://github.com/maahumada/ccbar ~/.local/share/ccbar
cd ~/.local/share/ccbar
./install.sh --merge          # wires the hooks/statusLine into ~/.claude/settings.json (backs up)
```

Then add a module to your bar. **polybar:**

```ini
[module/claude_usage]
type = custom/script
exec = ~/.local/share/ccbar/renderers/polybar/usage.sh
interval = 5

[module/claude_agents]
type = custom/script
exec = ~/.local/share/ccbar/renderers/polybar/agents.sh
interval = 2
```

Add `claude_usage` / `claude_agents` to a bar's `modules-*`, restart polybar,
and open `claude` in a couple of workspaces.

**waybar** (Hyprland/Sway) — merge the snippets from
[`renderers/waybar/config.jsonc`](renderers/waybar/config.jsonc) and
[`style.css`](renderers/waybar/style.css), then add the modules to a
`modules-*` array:

```jsonc
"custom/claude_usage":  { "exec": "~/.local/share/ccbar/renderers/waybar/usage.sh",  "return-type": "json", "interval": 5 },
"custom/claude_agents": { "exec": "~/.local/share/ccbar/renderers/waybar/agents.sh", "return-type": "json", "interval": 2 }
```

Each module exposes a `class` (agent: the top state; usage: `low`/`mid`/`high`)
you can color in CSS — see the example stylesheet.

## Privacy & cost

The **topic-icon** feature (`core/icon.sh`) is **opt-in**. When enabled it makes
one small Haiku call per session that sends the repo name, a README excerpt, and
your first prompt to the model, and spends **your own** Claude tokens. The state
and rate-limit features do **not** call any model and send nothing anywhere.

Turn icons off any time with `CCBAR_DISABLE_ICONS=1`, or just don't wire the
`icon.sh` hook. Edit the topic taxonomy directly in `core/icon.sh`.

## Configuration

| Variable             | Default                              | Purpose                                   |
|----------------------|--------------------------------------|-------------------------------------------|
| `CCBAR_CACHE`        | `${XDG_CACHE_HOME:-~/.cache}/ccbar`  | Cache location (shared by all components). |
| `CCBAR_TERMINALS`    | `alacritty:kitty:wezterm-gui:foot:…` | Terminal comm names to detect.             |
| `CCBAR_WM`           | autodetected                         | Force resolver: `i3` \| `sway` \| `hyprland`. |
| `CCBAR_DISABLE_ICONS`| `0`                                  | `1` disables the Haiku topic-icon call.    |

## Contributing

New renderers (waybar, tmux, i3blocks…) and resolvers are very welcome — they
only need to honor the [cache contract](docs/cache-contract.md). See
[CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
