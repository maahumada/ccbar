#!/usr/bin/env bash
# ccbar renderer (waybar) — Claude Code rate-limit usage.
# A waybar custom module with "return-type": "json". Emits:
#   {"text": "▰▰▰▱… 43%", "tooltip": "...", "percentage": 43, "class": "low|mid|high"}
#
# Uses Unicode block glyphs (no Nerd Font required for the bar). Style the
# `class` buckets in CSS, e.g.:
#   #custom-claude_usage.high { color: #ff5555; }
#
# Use as a waybar custom module:
#   "custom/claude_usage": {
#     "exec": "~/.local/share/ccbar/renderers/waybar/usage.sh",
#     "return-type": "json",
#     "interval": 5
#   }

: "${CCBAR_CACHE:=${XDG_CACHE_HOME:-$HOME/.cache}/ccbar}"
CACHE="$CCBAR_CACHE/usage.json"
STALE_AFTER=900

none='{"text":"claude --","tooltip":"No Claude Code usage data yet."}'
{ [ -f "$CACHE" ] && command -v jq >/dev/null 2>&1; } || { printf '%s\n' "$none"; exit 0; }

read -r five captured < <(jq -r '
    "\(.rate_limits.five_hour.used_percentage // 0) \(.captured_at // 0)"
' "$CACHE" 2>/dev/null)

if [ -z "$five" ] || [ "$captured" = "0" ]; then
    printf '%s\n' "$none"
    exit 0
fi

five_int=$(printf "%.0f" "$five")
clamped=$five_int
[ "$clamped" -lt 0 ]   && clamped=0
[ "$clamped" -gt 100 ] && clamped=100

width=10
filled=$(( (clamped * width + 50) / 100 ))   # rounded
bar=""
for ((i=0; i<width; i++)); do
    if [ "$i" -lt "$filled" ]; then bar="${bar}▰"; else bar="${bar}▱"; fi
done

cls="low"
[ "$clamped" -ge 60 ] && cls="mid"
[ "$clamped" -ge 85 ] && cls="high"

age=$(( $(date +%s) - captured ))
stale=""
[ "$age" -gt "$STALE_AFTER" ] && stale=" (stale)"

text=$(printf '%s %d%%' "$bar" "$five_int")
tooltip=$(printf '5h rate limit: %d%% used%s' "$five_int" "$stale")

jq -cn --arg t "$text" --arg tip "$tooltip" --argjson p "$clamped" --arg cls "$cls" \
    '{text: $t, tooltip: $tip, percentage: $p, class: $cls}'
