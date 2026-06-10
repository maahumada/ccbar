#!/usr/bin/env bash
# ccbar — agent-state producer. Wired to Claude Code hooks with a state arg:
#   working | done | blocked | end
#
# Resolves the owning terminal PID (the window the WM places on a workspace)
# and records "<state>\t<epoch>" so a renderer can map terminal-PID -> workspace
# at render time. See docs/cache-contract.md.
#
#   working  -> UserPromptSubmit / PostToolUse
#   done     -> Stop
#   blocked  -> Notification (permission/elicitation)
#   end      -> SessionEnd (clears the session's state + icon)

STATE="${1:-done}"

# Ignore hook events fired by icon.sh's inner `claude -p` run: it lives in the
# same terminal and would otherwise clobber the real agent's state.
[ -n "$CCBAR_ICON_RUN" ] && { cat >/dev/null 2>&1; exit 0; }

# Locate the repo root (the dir containing lib/common.sh) regardless of where
# this script is invoked from or symlinked to, then source the shared helpers.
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

# Drain stdin (hooks pipe JSON we don't need here).
cat >/dev/null 2>&1

term_pid=$(ccbar_resolve_terminal_pid) || exit 0

dir="$CCBAR_CACHE/agents"
file="$dir/$term_pid"

if [ "$STATE" = "end" ]; then
    rm -f "$file" "$dir/icons/$term_pid"
    exit 0
fi

mkdir -p "$dir"
printf '%s\t%s\n' "$STATE" "$(date +%s)" > "$file"
exit 0
