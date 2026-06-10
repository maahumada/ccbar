#!/usr/bin/env bash
# Workspace resolver — i3 / X11.
# Emits "<pid>\t<workspace_num>" for every managed window, one per line.
# Walks the i3 tree for (workspace number, window xid), then resolves each
# window's owning PID via _NET_WM_PID with xprop.
command -v i3-msg >/dev/null 2>&1 || exit 0
command -v jq     >/dev/null 2>&1 || exit 0
command -v xprop  >/dev/null 2>&1 || exit 0

mapfile -t rows < <(i3-msg -t get_tree 2>/dev/null | jq -r '
  recurse(.nodes[]?, .floating_nodes[]?) | select(.type=="workspace") as $ws
  | $ws | recurse(.nodes[]?, .floating_nodes[]?) | select(.window != null)
  | "\($ws.num)\t\(.window)"
')

for row in "${rows[@]}"; do
    IFS=$'\t' read -r wsnum win <<< "$row"
    [ -z "$win" ] && continue
    wmpid=$(xprop -id "$win" _NET_WM_PID 2>/dev/null | awk '{print $NF}')
    case "$wmpid" in ''|*[!0-9]*) continue ;; esac
    printf '%s\t%s\n' "$wmpid" "$wsnum"
done
