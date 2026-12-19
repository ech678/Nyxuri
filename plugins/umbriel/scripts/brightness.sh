#!/usr/bin/env bash
# Brightness keys for Umbriel: internal backlight via brightnessctl, external DDC via ddcutil.
set -uo pipefail

dir="${1:-}"
case "$dir" in
    up|down) ;;
    *)
        printf 'usage: brightness.sh up|down\n' >&2
        exit 2
        ;;
esac

connector=""
if command -v umbriel >/dev/null 2>&1; then
    connector="$(umbriel outputs --json 2>/dev/null | python3 -c '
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

backlight_dir="${NYXURI_BACKLIGHT_DIR:-/sys/class/backlight}"
has_backlight=false
if [ -d "$backlight_dir" ]; then
    for dev in "$backlight_dir"/*; do
        if [ -e "$dev" ]; then
            has_backlight=true
            break
        fi
    done
fi

is_internal=false
case "$connector" in
    eDP-*|LVDS-*|DSI-*)
        is_internal=true
        ;;
    "")
        if [ "$has_backlight" = true ]; then
            is_internal=true
        fi
        ;;
esac

if [ "$is_internal" = true ]; then
    if command -v brightnessctl >/dev/null 2>&1; then
        if [ "$dir" = up ]; then
            brightnessctl set 5%+ >/dev/null 2>&1 || true
        else
            brightnessctl set 5%- >/dev/null 2>&1 || true
        fi
    fi
    exit 0
fi

if command -v ddcutil >/dev/null 2>&1; then
    if [ "$dir" = up ]; then
        ddcutil setvcp 10 + 10 >/dev/null 2>&1 || true
    else
        ddcutil setvcp 10 - 10 >/dev/null 2>&1 || true
    fi
fi
