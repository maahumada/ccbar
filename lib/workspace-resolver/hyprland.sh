#!/usr/bin/env bash
# Workspace resolver — Hyprland / Wayland.
# Emits "<pid>\t<workspace_id>" for every client window. `hyprctl clients`
# already reports each client's pid and workspace, so this is a direct map.
command -v hyprctl >/dev/null 2>&1 || exit 0
command -v jq      >/dev/null 2>&1 || exit 0

hyprctl clients -j 2>/dev/null | jq -r '
  .[] | select(.pid != null and .workspace.id != null)
  | "\(.pid)\t\(.workspace.id)"
'
