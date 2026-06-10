#!/usr/bin/env bash
# ccbar renderer (polybar) — per-workspace Claude Code agent states.
#
# Builds a compact badge strip from ccbar_workspace_states (see lib/common.sh),
# where each badge alternates between the agent state and the session's topic
# icon:  3 ●   5 ◐  <->  3    5
#
# States are differentiated by SHAPE (text is plain white):
#   working ◐   |   done ●   |   idle ○   |   blocked ▲
# A "blocked" agent always shows the triangle — the one signal that must never
# be hidden behind the topic face.
#
# Use as a polybar custom/script module, e.g.:
#   [module/claude_agents]
#   type = custom/script
#   exec = ~/.local/share/ccbar/renderers/polybar/agents.sh
#   interval = 2

ALT_PERIOD=4     # seconds each face of the state/topic alternation is shown

command -v jq >/dev/null 2>&1 || exit 0

# Locate the repo root (dir containing lib/common.sh) and source helpers.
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

declare -A glyph=( [working]="◐" [done]="●" [idle]="○" [blocked]="▲" )

# Glyphs render in a larger font (declared in your polybar config) so the icon
# reads bigger than its workspace number. Each geometric glyph sits at a
# different height in the font, so each is pinned to a font whose vertical
# offset recentres it on the digits. %{T4}=font-3 fits ◐/○; %{T5}=font-4 fits
# ●/▲. Adjust these indices to match the fonts in your config.ini.
declare -A gfont=( [working]="4" [done]="5" [idle]="4" [blocked]="5" )

now=$(date +%s)
phase=$(( (now / ALT_PERIOD) % 2 ))

out=""
while IFS=$'\t' read -r ws st ic; do
    [ -z "$ws" ] && continue
    if [ -n "$ic" ] && [ "$st" != "blocked" ] && [ "$phase" -eq 1 ]; then
        badge="${ws} ${ic}"
    else
        badge="${ws} %{T${gfont[$st]}}${glyph[$st]}%{T-}"
    fi
    # Click a badge to jump to that workspace.
    out+="%{A1:i3-msg workspace number $ws >/dev/null:}${badge}%{A}  "
done < <(ccbar_workspace_states)

[ -z "$out" ] && exit 0
printf '%s\n' "${out%  }"
exit 0
