#!/usr/bin/env bash
# ccbar — shared helpers for the producer hooks and the renderers.
#
# This file is meant to be *sourced*, not executed. It defines the cache
# location (the public contract between producers and renderers, see
# docs/cache-contract.md) and the process-tree walk that maps a running
# process to the terminal window an X11/Wayland WM places on a workspace.

# Cache root. Override with $CCBAR_CACHE to relocate the whole contract.
: "${CCBAR_CACHE:=${XDG_CACHE_HOME:-$HOME/.cache}/ccbar}"

# Terminals to stop at when walking up the process tree. Colon-separated list
# of process comm names (as in /proc/<pid>/comm). Override with $CCBAR_TERMINALS
# if your terminal isn't covered. The walk stops at the first ancestor whose
# comm matches — that PID is the X client / Wayland client the WM tracks.
: "${CCBAR_TERMINALS:=alacritty:kitty:wezterm-gui:foot:ghostty:st:xterm:konsole:gnome-terminal-}"

# Resolve the terminal-emulator PID owning the current process by walking up
# /proc. Prints the PID and returns 0 on success; returns 1 if no known
# terminal is found within the hop budget.
ccbar_resolve_terminal_pid() {
    local pid=$$ comm stat rest hops=0
    while [ "$hops" -lt 20 ]; do
        hops=$((hops + 1))
        [ -r "/proc/$pid/comm" ] || return 1
        comm=$(<"/proc/$pid/comm")
        case ":$CCBAR_TERMINALS:" in
            *":$comm:"*) printf '%s\n' "$pid"; return 0 ;;
        esac
        # Parse PPID robustly: comm in /proc/<pid>/stat may contain spaces/parens,
        # so split after the closing paren. Fields after it: state ppid ...
        stat=$(<"/proc/$pid/stat") || return 1
        rest=${stat#*) }
        # shellcheck disable=SC2086
        set -- $rest
        pid=$2
        { [ -z "$pid" ] || [ "$pid" -le 1 ]; } 2>/dev/null && return 1
    done
    return 1
}

# State priority: which state wins when several agents share a workspace.
_ccbar_prio() { case "$1" in blocked) echo 3;; working) echo 2;; done) echo 1;; *) echo 0;; esac; }

# Read the cache and emit one line per workspace that has an active agent:
#
#     <workspace>\t<state>\t<topic_glyph>
#
# ...with dead sessions reaped, `idle` derived from `done` age, sessions mapped
# to workspaces via the resolver, and same-workspace sessions collapsed to the
# highest-priority state. Sorted by workspace. This is the shared core every
# bash renderer builds on; renderers only add bar-specific markup on top.
#
# Requires `jq` and $CCBAR_ROOT (to locate the resolver). Honors
# $CCBAR_IDLE_AFTER (seconds, default 600) for the done->idle decay.
ccbar_workspace_states() {
    local dir="$CCBAR_CACHE/agents" icondir="$CCBAR_CACHE/agents/icons"
    local resolver="$CCBAR_ROOT/lib/workspace-resolver/detect.sh"
    local idle_after="${CCBAR_IDLE_AFTER:-600}"
    [ -d "$dir" ] || return 0

    local now f g p w pid st ts ic cur
    now=$(date +%s)

    # Reap topic icons whose terminal died without a clean SessionEnd.
    for g in "$icondir"/*; do
        [ -e "$g" ] || continue
        pid=${g##*/}
        case "$pid" in ''|*[!0-9]*) continue;; esac
        [ -d "/proc/$pid" ] || rm -f "$g"
    done

    # state_of[terminal_pid] = resolved state; clean up dead terminals.
    local -A state_of
    for f in "$dir"/*; do
        [ -f "$f" ] || continue
        pid=${f##*/}
        case "$pid" in ''|*[!0-9]*) continue;; esac
        if [ ! -d "/proc/$pid" ]; then rm -f "$f"; continue; fi
        IFS=$'\t' read -r st ts < "$f"
        [ -z "$st" ] && continue
        if [ "$st" = "done" ] && [ -n "$ts" ] && [ $((now - ts)) -gt "$idle_after" ]; then
            st="idle"
        fi
        state_of[$pid]=$st
    done
    [ ${#state_of[@]} -eq 0 ] && return 0

    # Map terminal PID -> workspace via the pluggable resolver.
    local -A ws_of_pid
    while IFS=$'\t' read -r p w; do
        case "$p" in ''|*[!0-9]*) continue;; esac
        ws_of_pid[$p]=$w
    done < <("$resolver" 2>/dev/null)

    # Collapse to ws -> (state, winning pid) by priority.
    local -A ws_state ws_pid
    for pid in "${!state_of[@]}"; do
        w=${ws_of_pid[$pid]}
        [ -z "$w" ] && continue
        cur=${ws_state[$w]}
        if [ -z "$cur" ] || [ "$(_ccbar_prio "${state_of[$pid]}")" -gt "$(_ccbar_prio "$cur")" ]; then
            ws_state[$w]=${state_of[$pid]}
            ws_pid[$w]=$pid
        fi
    done
    [ ${#ws_state[@]} -eq 0 ] && return 0

    for w in $(printf '%s\n' "${!ws_state[@]}" | sort -n); do
        ic=""
        [ -r "$icondir/${ws_pid[$w]}" ] && IFS=$'\t' read -r ic _ < "$icondir/${ws_pid[$w]}"
        printf '%s\t%s\t%s\n' "$w" "${ws_state[$w]}" "$ic"
    done
}
