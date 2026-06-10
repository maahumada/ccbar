#!/usr/bin/env bash
# ccbar renderer (waybar) — per-workspace Claude Code agent states.
# A waybar custom module with "return-type": "json". Emits one JSON object:
#   {"text": "<badge strip>", "tooltip": "<per-ws states>", "class": "<top state>"}
#
# Each badge alternates between the agent state glyph and the session topic
# icon. The module's `class` is the highest-priority state present (blocked >
# working > done > idle) so you can style it in CSS, e.g.:
#   #custom-claude_agents.blocked { color: #ff5555; }
#
# Use as a waybar custom module:
#   "custom/claude_agents": {
#     "exec": "~/.local/share/ccbar/renderers/waybar/agents.sh",
#     "return-type": "json",
#     "interval": 2
#   }

ALT_PERIOD=4   # seconds each face of the state/topic alternation is shown

empty='{"text":"","tooltip":""}'
command -v jq >/dev/null 2>&1 || { printf '%s\n' "$empty"; exit 0; }

_ccbar_root() {
    local d; d=$(dirname "$(readlink -f "$1")")
    while [ "$d" != "/" ]; do
        [ -f "$d/lib/common.sh" ] && { printf '%s\n' "$d"; return 0; }
        d=$(dirname "$d")
    done
    return 1
}
CCBAR_ROOT="${CCBAR_ROOT:-$(_ccbar_root "$0")}" || { printf '%s\n' "$empty"; exit 0; }
# shellcheck source=lib/common.sh
. "$CCBAR_ROOT/lib/common.sh"

declare -A glyph=( [working]="◐" [done]="●" [idle]="○" [blocked]="▲" )

now=$(date +%s)
phase=$(( (now / ALT_PERIOD) % 2 ))

text=""
tooltip=""
top=""
topprio=-1
while IFS=$'\t' read -r ws st ic; do
    [ -z "$ws" ] && continue
    if [ -n "$ic" ] && [ "$st" != "blocked" ] && [ "$phase" -eq 1 ]; then
        face="$ic"
    else
        face="${glyph[$st]}"
    fi
    text+="${ws} ${face}  "
    tooltip+="workspace ${ws}: ${st}"$'\n'
    pr=$(_ccbar_prio "$st")
    if [ "$pr" -gt "$topprio" ]; then topprio=$pr; top=$st; fi
done < <(ccbar_workspace_states)

text=${text%  }
tooltip=${tooltip%$'\n'}

if [ -z "$text" ]; then
    printf '%s\n' "$empty"
    exit 0
fi

jq -cn --arg t "$text" --arg tip "$tooltip" --arg cls "$top" \
    '{text: $t, tooltip: $tip, class: $cls}'
