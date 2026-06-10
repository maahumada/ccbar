#!/usr/bin/env bash
# ccbar renderer (polybar) — per-workspace Claude Code agent states.
#
# Reads $CCBAR_CACHE/agents/<terminal_pid> (state, written by core/state.sh)
# and $CCBAR_CACHE/agents/icons/<terminal_pid> (topic glyph, written by
# core/icon.sh), maps each terminal PID to its workspace via the pluggable
# workspace resolver, and renders a compact strip where each badge alternates
# between the agent state and the topic icon:  3 ●   5 ◐  <->  3    5
#
# States are differentiated by SHAPE (text is plain white):
#   working ◐   |   done ●   |   idle ○   |   blocked ▲
# idle = a "done" agent that has been waiting longer than IDLE_AFTER seconds.
#
# Use as a polybar custom/script module, e.g.:
#   [module/claude_agents]
#   type = custom/script
#   exec = ~/path/to/ccbar/renderers/polybar/agents.sh
#   interval = 2

IDLE_AFTER=600   # seconds since Stop before "done" decays to "idle"
ALT_PERIOD=4     # seconds each face of the state/topic alternation is shown

command -v jq >/dev/null 2>&1 || exit 0

# Locate the repo root (dir containing lib/common.sh) to source helpers and
# find the workspace resolver, regardless of where this is symlinked from.
_ccbar_root() {
    local d; d=$(dirname "$(readlink -f "$1")")
    while [ "$d" != "/" ]; do
        [ -f "$d/lib/common.sh" ] && { printf '%s\n' "$d"; return 0; }
        d=$(dirname "$d")
    done
    return 1
}
CCBAR_ROOT="${CCBAR_ROOT:-$(_ccbar_root "$0")}" || exit 0
# shellcheck source=lib/common.sh
. "$CCBAR_ROOT/lib/common.sh"

DIR="$CCBAR_CACHE/agents"
ICONDIR="$DIR/icons"
RESOLVER="$CCBAR_ROOT/lib/workspace-resolver/detect.sh"
[ -d "$DIR" ] || exit 0

shopt -s nullglob
files=("$DIR"/*)
[ ${#files[@]} -eq 0 ] && exit 0

# Reap icons whose terminal died without a SessionEnd (e.g. killed window).
for f in "$ICONDIR"/*; do
    pid=${f##*/}
    case "$pid" in ''|*[!0-9]*) continue;; esac
    [ -d "/proc/$pid" ] || rm -f "$f"
done

now=$(date +%s)

# state_of[terminal_pid] = resolved state; clean up dead terminals on the way.
declare -A state_of
for f in "${files[@]}"; do
    pid=${f##*/}
    case "$pid" in ''|*[!0-9]*) continue;; esac
    if [ ! -d "/proc/$pid" ]; then rm -f "$f"; continue; fi
    IFS=$'\t' read -r st ts < "$f"
    [ -z "$st" ] && continue
    if [ "$st" = "done" ] && [ -n "$ts" ] && [ $((now - ts)) -gt "$IDLE_AFTER" ]; then
        st="idle"
    fi
    state_of[$pid]=$st
done
[ ${#state_of[@]} -eq 0 ] && exit 0

# Map terminal PID -> workspace via the pluggable resolver (i3/sway/hyprland).
declare -A ws_of_pid
while IFS=$'\t' read -r p w; do
    case "$p" in ''|*[!0-9]*) continue;; esac
    ws_of_pid[$p]=$w
done < <("$RESOLVER" 2>/dev/null)

# Collapse to ws -> state, keeping the highest-priority state if a workspace
# holds more than one agent (e.g. a split). ws_pid remembers the winning
# terminal so the badge shows that agent's topic icon.
prio() { case "$1" in blocked) echo 3;; working) echo 2;; done) echo 1;; *) echo 0;; esac; }
declare -A ws_state ws_pid
for pid in "${!state_of[@]}"; do
    ws=${ws_of_pid[$pid]}
    [ -z "$ws" ] && continue
    cur=${ws_state[$ws]}
    if [ -z "$cur" ] || [ "$(prio "${state_of[$pid]}")" -gt "$(prio "$cur")" ]; then
        ws_state[$ws]=${state_of[$pid]}
        ws_pid[$ws]=$pid
    fi
done
[ ${#ws_state[@]} -eq 0 ] && exit 0

declare -A glyph=( [working]="◐" [done]="●" [idle]="○" [blocked]="▲" )

# Glyphs render in a larger font (see your polybar config) so the icon reads
# bigger than its number. Each geometric glyph sits at a different height in
# the font, so each is pinned to a font whose vertical offset recentres it on
# the digits. %{T4}=font-3 fits ◐/○; %{T5}=font-4 fits ●/▲. Adjust the font
# indices to match the fonts you declare in polybar's config.ini.
declare -A gfont=( [working]="4" [done]="5" [idle]="4" [blocked]="5" )

# One glyph per badge: it alternates (epoch-synced, ALT_PERIOD per face)
# between the agent state and the session's topic icon (picked by Haiku), so
# the strip stays narrow. A "blocked" agent always shows the triangle — that's
# the signal that must never be hidden by the topic face.
phase=$(( (now / ALT_PERIOD) % 2 ))
out=""
for ws in $(printf '%s\n' "${!ws_state[@]}" | sort -n); do
    st=${ws_state[$ws]}
    ic=""
    [ -r "$ICONDIR/${ws_pid[$ws]}" ] && IFS=$'\t' read -r ic _ < "$ICONDIR/${ws_pid[$ws]}"
    if [ -n "$ic" ] && [ "$st" != "blocked" ] && [ "$phase" -eq 1 ]; then
        badge="${ws} ${ic}"
    else
        badge="${ws} %{T${gfont[$st]}}${glyph[$st]}%{T-}"
    fi
    out+="%{A1:i3-msg workspace number $ws >/dev/null:}${badge}%{A}  "
done

printf '%s\n' "${out%  }"
exit 0
