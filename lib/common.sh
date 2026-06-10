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
