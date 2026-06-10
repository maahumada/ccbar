#!/usr/bin/env bash
# ccbar — rate-limit producer. Wired as a Claude Code statusLine command.
# Receives the statusLine JSON on stdin each turn, persists rate_limits +
# a capture timestamp to the cache a renderer reads. Prints nothing, so the
# statusLine stays empty (the bar is the UI, not the prompt).
# See docs/cache-contract.md.

: "${CCBAR_CACHE:=${XDG_CACHE_HOME:-$HOME/.cache}/ccbar}"
CACHE="$CCBAR_CACHE/usage.json"
mkdir -p "$CCBAR_CACHE"

payload=$(cat)

if command -v jq >/dev/null 2>&1; then
    printf '%s' "$payload" | jq --arg ts "$(date +%s)" \
        '{rate_limits: .rate_limits, captured_at: ($ts | tonumber)}' \
        > "$CACHE.tmp" 2>/dev/null && mv "$CACHE.tmp" "$CACHE"
fi

exit 0
