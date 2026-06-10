#!/usr/bin/env bash
# Workspace resolver — autodetect the compositor and delegate.
# Override detection with $CCBAR_WM = i3 | sway | hyprland.
# Output contract (stdout): "<pid>\t<workspace>" lines, one per managed window.
here=$(dirname "$(readlink -f "$0")")

case "${CCBAR_WM:-}" in
    i3)       exec "$here/i3.sh" ;;
    sway)     exec "$here/sway.sh" ;;
    hyprland) exec "$here/hyprland.sh" ;;
esac

[ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && exec "$here/hyprland.sh"
[ -n "$SWAYSOCK" ]                    && exec "$here/sway.sh"
{ [ -n "$I3SOCK" ] || command -v i3-msg >/dev/null 2>&1; } && exec "$here/i3.sh"
exit 0
