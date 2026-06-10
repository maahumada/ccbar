#!/usr/bin/env bash
# Maintainer helper: record the README demo GIF of the ccbar badges.
#
#   tools/record-demo.sh [seconds]      # default 12s
#
# Storyboard (what to capture — set this up first, then run):
#   1. Have 3 terminals open across 3 workspaces, each running `claude`.
#   2. Frame the recording on the polybar/waybar strip (the script lets you
#      drag-select the region, so just the bar — not the whole screen).
#   3. While recording: submit a prompt in ws A (badge -> ◐ working), let
#      another finish (● done), trigger a permission prompt in a third (▲
#      blocked). Wait ~4s so a badge flips state <-> topic icon.
#   4. Result lands in docs/media/demo.gif, sized for the README (640px wide).
#
# Works on X11 (ffmpeg x11grab) and Wayland (wf-recorder). Converts with gifski
# if present (best quality), else ffmpeg's palette pipeline.
set -euo pipefail

DUR="${1:-12}"
ROOT="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
OUT="$ROOT/docs/media/demo.gif"
TMP="$(mktemp -d)"
MP4="$TMP/cap.mp4"
FPS=18
WIDTH=640
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$(dirname "$OUT")"

need() { command -v "$1" >/dev/null 2>&1 || { echo "Missing: $1 — $2" >&2; exit 1; }; }

echo ":: Recording ${DUR}s. Get your workspaces + agents ready."

if [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
    # --- Wayland ---
    need wf-recorder "install wf-recorder (records a screen region on wlroots)"
    if command -v slurp >/dev/null 2>&1; then
        echo ":: Drag-select the bar region…"
        region=$(slurp)
        echo ":: 3…2…1"; sleep 1
        wf-recorder -g "$region" -f "$MP4" & rec=$!
    else
        echo ":: slurp not found — recording the full output. 3…2…1"; sleep 1
        wf-recorder -f "$MP4" & rec=$!
    fi
    sleep "$DUR"; kill -INT "$rec" 2>/dev/null || true; wait "$rec" 2>/dev/null || true
else
    # --- X11 ---
    need ffmpeg "install ffmpeg (x11grab capture)"
    geo="$(xdpyinfo 2>/dev/null | awk '/dimensions/{print $2; exit}')"; geo="${geo:-1920x1080}"
    x=0; y=0; w="${geo%x*}"; h="${geo#*x}"
    if command -v slop >/dev/null 2>&1; then
        echo ":: Drag-select the bar region…"
        read -r x y w h < <(slop -f '%x %y %w %h')
    else
        echo ":: slop not found — capturing the full screen ($geo). (apt install slop for a region.)"
    fi
    # x11grab needs even dimensions.
    w=$(( w - w % 2 )); h=$(( h - h % 2 ))
    echo ":: 3…2…1"; sleep 1
    ffmpeg -hide_banner -loglevel error -y \
        -f x11grab -framerate "$FPS" -video_size "${w}x${h}" -i "${DISPLAY}+${x},${y}" \
        -t "$DUR" -pix_fmt yuv420p "$MP4"
fi

[ -s "$MP4" ] || { echo "Capture failed (empty file)." >&2; exit 1; }

echo ":: Converting to GIF…"
if command -v gifski >/dev/null 2>&1; then
    ffmpeg -hide_banner -loglevel error -y -i "$MP4" -vf "fps=$FPS,scale=$WIDTH:-1:flags=lanczos" "$TMP/f%04d.png"
    gifski --fps "$FPS" --width "$WIDTH" -o "$OUT" "$TMP"/f*.png
else
    echo ":: gifski not found — using ffmpeg palette (install gifski for smaller/sharper GIFs)."
    ffmpeg -hide_banner -loglevel error -y -i "$MP4" \
        -vf "fps=$FPS,scale=$WIDTH:-1:flags=lanczos,palettegen=stats_mode=diff" "$TMP/pal.png"
    ffmpeg -hide_banner -loglevel error -y -i "$MP4" -i "$TMP/pal.png" \
        -lavfi "fps=$FPS,scale=$WIDTH:-1:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=3" "$OUT"
fi

echo ":: Wrote $OUT ($(du -h "$OUT" | cut -f1))"
echo ":: Preview it, then uncomment the <img> line in README.md and commit docs/media/demo.gif."
