#!/usr/bin/env bash
# ccbar installer.
#   ./install.sh            generate a ready-to-merge Claude Code settings file
#   ./install.sh --merge    also merge it into ~/.claude/settings.json (backs up)
#
# Idempotent. Never deletes your config without a timestamped .bak.
set -euo pipefail

CCBAR_DIR=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
SETTINGS="$HOME/.claude/settings.json"
DIST="$CCBAR_DIR/dist/claude-settings.json"
DO_MERGE=0
[ "${1:-}" = "--merge" ] && DO_MERGE=1

say() { printf '\033[1;34m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }

# 1. Dependencies -----------------------------------------------------------
command -v jq >/dev/null 2>&1 || { warn "jq is required (apt install jq)."; exit 1; }

if   command -v hyprctl >/dev/null 2>&1; then wm="Hyprland"
elif command -v swaymsg >/dev/null 2>&1; then wm="Sway"
elif command -v i3-msg  >/dev/null 2>&1; then wm="i3"
else wm=""; fi
if [ -n "$wm" ]; then
    say "Detected window manager: $wm"
else
    warn "No supported WM CLI found (i3-msg/swaymsg/hyprctl). Agent badges need one."
fi

if command -v i3-msg >/dev/null 2>&1 && ! command -v xprop >/dev/null 2>&1; then
    warn "i3 detected but xprop is missing (apt install x11-utils) — the i3 resolver needs it."
fi
command -v claude >/dev/null 2>&1 || warn "Claude Code CLI not on PATH — the optional topic-icon feature needs it."

# 2. Make scripts executable -----------------------------------------------
say "Marking scripts executable"
find "$CCBAR_DIR/core" "$CCBAR_DIR/lib" "$CCBAR_DIR/renderers" -name '*.sh' -exec chmod +x {} +

# 3. Generate the Claude Code settings snippet with absolute paths ----------
say "Generating $DIST"
mkdir -p "$CCBAR_DIR/dist"
jq --arg dir "$CCBAR_DIR" 'del(._comment)
  | walk(if type == "string" then sub("CCBAR_DIR"; $dir) else . end)' \
  "$CCBAR_DIR/core/settings.example.json" > "$DIST"

# 4. Optionally merge into ~/.claude/settings.json --------------------------
if [ "$DO_MERGE" -eq 1 ]; then
    mkdir -p "$(dirname "$SETTINGS")"
    if [ -f "$SETTINGS" ]; then
        bak="$SETTINGS.bak.$(date +%Y%m%d%H%M%S)"
        cp "$SETTINGS" "$bak"
        say "Backed up existing settings to $bak"
        warn "Hooks for the same events are replaced by ccbar's; other keys are kept."
    else
        echo '{}' > "$SETTINGS"
    fi
    tmp=$(mktemp)
    # Recursive merge: existing settings win on unrelated keys; ccbar's hooks
    # and statusLine are applied. ('*' replaces same-key arrays.)
    jq -s '.[0] * .[1]' "$SETTINGS" "$DIST" > "$tmp" && mv "$tmp" "$SETTINGS"
    say "Merged ccbar hooks + statusLine into $SETTINGS"
else
    say "Wrote $DIST"
    echo
    echo "Next steps:"
    echo "  1. Merge the hooks + statusLine from the file above into $SETTINGS"
    echo "     (or re-run: ./install.sh --merge to do it automatically, with a backup)."
    echo "  2. Wire a renderer into your bar — see renderers/<your-bar>/."
    echo "  3. The topic-icon hook (core/icon.sh) is optional; remove it to keep"
    echo "     state-only badges, or set CCBAR_DISABLE_ICONS=1."
fi

say "Done."
