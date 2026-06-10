#!/usr/bin/env bash
# Workspace resolver — Sway / Wayland.
# Emits "<pid>\t<workspace>" for every managed window. Wayland tree nodes
# carry the client .pid directly, so no xprop dance is needed.
command -v swaymsg >/dev/null 2>&1 || exit 0
command -v jq      >/dev/null 2>&1 || exit 0

swaymsg -t get_tree 2>/dev/null | jq -r '
  recurse(.nodes[]?, .floating_nodes[]?) | select(.type=="workspace") as $ws
  | $ws | recurse(.nodes[]?, .floating_nodes[]?) | select(.pid != null)
  | "\(.pid)\t\(if ($ws.num // -1) >= 0 then $ws.num else $ws.name end)"
'
