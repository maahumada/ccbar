#!/usr/bin/env bash
# ccbar renderer (polybar) — Claude Code rate-limit usage.
# Renders the 5h rate-limit as a 10-cell Nerd Font bar + percentage, reading
# $CCBAR_CACHE/usage.json (written by core/usage-tap.sh).
#
# Use as a polybar custom/script module, e.g.:
#   [module/claude_usage]
#   type = custom/script
#   exec = ~/path/to/ccbar/renderers/polybar/usage.sh
#   interval = 5

: "${CCBAR_CACHE:=${XDG_CACHE_HOME:-$HOME/.cache}/ccbar}"
CACHE="$CCBAR_CACHE/usage.json"
STALE_AFTER=900  # seconds; append " ~" marker if the cache is older than this

if [ ! -f "$CACHE" ] || ! command -v jq >/dev/null 2>&1; then
    echo "claude --"
    exit 0
fi

read -r five captured < <(jq -r '
    "\(.rate_limits.five_hour.used_percentage // 0) \(.captured_at // 0)"
' "$CACHE" 2>/dev/null)

if [ -z "$five" ] || [ "$captured" = "0" ]; then
    echo "claude --"
    exit 0
fi

five_int=$(printf "%.0f" "$five")

# 10 Nerd Font track glyphs with a moving indicator at the position matching
# the percentage. Glyphs: U+F678 (track) and U+23FD (indicator).
glyph=$'\xef\x99\xb8'   # U+F678
ind=$'\xe2\x8f\xbd'     # U+23FD
width=10

clamped=$five_int
[ "$clamped" -lt 0 ]   && clamped=0
[ "$clamped" -gt 100 ] && clamped=100
pos=$(( clamped * (width - 1) / 100 ))

bar=""
for ((i=0; i<width; i++)); do
    if [ "$i" -eq "$pos" ]; then bar="${bar}${ind}"
    else                          bar="${bar}${glyph}"
    fi
done

age=$(( $(date +%s) - captured ))
marker=""
[ "$age" -gt "$STALE_AFTER" ] && marker=" ~"

printf "%s %d%%%s" "$bar" "$five_int" "$marker"
