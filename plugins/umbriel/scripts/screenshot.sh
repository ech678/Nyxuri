#!/usr/bin/env bash
# Nyxuri screenshot helper for Umbriel (region | screen | window).
set -euo pipefail

mode="${1:-region}"
out_dir="${NYXURI_SCREENSHOT_DIR:-$HOME/Pictures/Screenshots}"
mkdir -p "$out_dir"
file="$out_dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -t 2500 "$@" || true
    fi
}

if ! command -v grim >/dev/null 2>&1; then
    echo "screenshot.sh: grim is not installed (sudo pacman -S --needed grim slurp)" >&2
    notify "Screenshot" "Install grim and slurp to capture screenshots."
    exit 1
fi

case "$mode" in
    region)
        if ! command -v slurp >/dev/null 2>&1; then
            echo "screenshot.sh: slurp is not installed (sudo pacman -S --needed grim slurp)" >&2
            notify "Screenshot" "Install slurp to capture a screen region."
            exit 1
        fi
        geom="$(slurp 2>/dev/null || true)"
        [ -n "$geom" ] || exit 0
        grim -g "$geom" "$file"
        ;;
    screen)
        output=""
        if command -v umbriel >/dev/null 2>&1; then
            output="$(umbriel outputs --json 2>/dev/null | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    sys.exit(0)
items = data if isinstance(data, list) else data.get("outputs", [])
for o in items:
    if o.get("focused"):
        print(o.get("name", ""))
        break
' || true)"
        fi
        if [ -n "$output" ]; then
            grim -o "$output" "$file"
        else
            grim "$file"
        fi
        ;;
    window)
        geom=""
        if command -v umbriel >/dev/null 2>&1; then
            geom="$(umbriel focused-window --json 2>/dev/null | python3 -c '
import json, sys
try:
    w = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if isinstance(w, dict) and all(k in w for k in ("x", "y", "w", "h")):
    x, y, ww, hh = int(w["x"]), int(w["y"]), int(w["w"]), int(w["h"])
    print(f"{x},{y} {ww}x{hh}")
' || true)"
        fi
        if [ -z "$geom" ]; then
            notify "Screenshot" "No focused window to capture."
            exit 1
        fi
        grim -g "$geom" "$file"
        ;;
    *)
        echo "Usage: screenshot.sh {region|screen|window}" >&2
        exit 2
        ;;
esac

if command -v wl-copy >/dev/null 2>&1; then
    wl-copy <"$file" || true
fi
notify "Screenshot saved" "$(basename "$file")"
