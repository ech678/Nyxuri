#!/usr/bin/env bash
# ==============================================================================
# Canonical compositor brightness handler (compositor-brightness.sh)
# Usage: compositor-brightness.sh <niri|mango|umbriel> <up|down>
# Laptop panel via Noctalia/brightnessctl; external DDC panel via ddcutil.
# ==============================================================================

set -uo pipefail

compositor="${1:-}"
dir="${2:-}"
case "$compositor" in
    niri|mango|umbriel) ;;
    *)
        printf 'usage: compositor-brightness.sh <niri|mango|umbriel> <up|down>\n' >&2
        exit 2
        ;;
esac
case "$dir" in
    up|down) ;;
    *)
        printf 'usage: compositor-brightness.sh <niri|mango|umbriel> <up|down>\n' >&2
        exit 2
        ;;
esac

noctalia_ok=false
if [ "$compositor" != "umbriel" ] && command -v noctalia >/dev/null 2>&1; then
    if noctalia msg "brightness-${dir}" 2>/dev/null; then
        noctalia_ok=true
    fi
fi

connector=""
case "$compositor" in
    niri)
        if command -v niri >/dev/null 2>&1; then
            connector="$(niri msg focused-output 2>/dev/null | sed -n '1s/.*(\([^)]*\))$/\1/p')"
        fi
        ;;
    mango)
        if command -v mmsg >/dev/null 2>&1; then
            connector="$(mmsg get cursorpos 2>/dev/null | jq -r '.monitor' 2>/dev/null || true)"
        fi
        ;;
    umbriel)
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
        ;;
esac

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
    if [ "$noctalia_ok" = false ]; then
        if ! command -v brightnessctl >/dev/null 2>&1; then
            printf 'error: brightnessctl not found; cannot adjust internal backlight\n' >&2
            exit 1
        fi
        step="${NYXURI_BRIGHTNESS_STEP:-5%}"
        if [ "$compositor" = "mango" ]; then
            if [ "$dir" = "up" ]; then
                brightnessctl -q set "+${step}"
            else
                brightnessctl -q -n 2 set "${step}-"
            fi
        else
            if [ "$dir" = "up" ]; then
                brightnessctl set "${step}+" >/dev/null
            else
                brightnessctl set "${step}-" >/dev/null
            fi
        fi
    fi
    exit 0
fi

if [ "$compositor" != "umbriel" ]; then
    if [ -z "$connector" ] && [ "$has_backlight" = true ]; then
        exit 0
    fi
    noctalia_ddc=false
    conf="$HOME/.config/noctalia/noctalia-config.toml"
    if [ -f "$conf" ] && grep -E '^[[:space:]]*enable_ddcutil[[:space:]]*=[[:space:]]*true\b' "$conf" >/dev/null 2>&1; then
        noctalia_ddc=true
    fi
    if [ "$noctalia_ddc" = true ]; then
        exit 0
    fi
fi

if ! command -v ddcutil >/dev/null 2>&1; then
    printf 'error: ddcutil not found; cannot adjust external monitor brightness\n' >&2
    exit 1
fi

ddc_step="${NYXURI_DDC_STEP:-10}"
if [ "$dir" = "up" ]; then
    if [ "$compositor" = "mango" ]; then
        ddcutil --noverify setvcp 10 "+${ddc_step}"
    else
        ddcutil setvcp 10 + "$ddc_step" >/dev/null
    fi
else
    if [ "$compositor" = "mango" ]; then
        ddcutil --noverify setvcp 10 "-${ddc_step}"
    else
        ddcutil setvcp 10 - "$ddc_step" >/dev/null
    fi
fi
