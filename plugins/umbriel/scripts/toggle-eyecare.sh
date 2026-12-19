#!/usr/bin/env bash
# Nyxuri EyeCare toggle and startup sync for Umbriel.
# Writes ~/.config/umbriel/eyecare.toml (no symlinks) and reconciles wlsunset.
#
# shellcheck disable=SC2317
set -uo pipefail

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/nyxuri-${UID}-umbriel-eyecare.lock"
flock -w 5 9 || exit 1

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/umbriel"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/nyxuri"
EYECARE_FILE="$CONFIG_DIR/eyecare.toml"
TEMP_FILE="$STATE_DIR/eyecare_temp"
NIRI_TEMP_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/niri/eyecare_temp"
LOG_FILE="${XDG_RUNTIME_DIR:-/tmp}/nyxuri-eyecare.log"

mkdir -p "$CONFIG_DIR" "$STATE_DIR" 2>/dev/null || true

EYECARE_TEMP="${NYXURI_EYECARE_TEMP:-5500}"
if [ -f "$TEMP_FILE" ]; then
    read -r file_temp <"$TEMP_FILE" 2>/dev/null || true
    if [[ "${file_temp:-}" =~ ^[0-9]+$ ]]; then
        EYECARE_TEMP="$file_temp"
    fi
elif [ -f "$NIRI_TEMP_FILE" ]; then
    read -r file_temp <"$NIRI_TEMP_FILE" 2>/dev/null || true
    if [[ "${file_temp:-}" =~ ^[0-9]+$ ]]; then
        EYECARE_TEMP="$file_temp"
    fi
fi

is_eyecare_on() {
    [ -f "$EYECARE_FILE" ] && grep -Eq '^[[:space:]]*enabled[[:space:]]*=[[:space:]]*false\b' "$EYECARE_FILE"
}

write_eyecare_file() {
    local mode="$1"
    local tmp
    tmp=$(mktemp "$CONFIG_DIR/.eyecare.toml.XXXXXX") || return 1
    if [ "$mode" = "on" ]; then
        cat >"$tmp" <<'EOF'
# EyeCare runtime override (managed by scripts/toggle-eyecare.sh)
[appearance.blur]
enabled = false

[[window_rule]]
opacity = 1.0
blur = false

# Keep hidden Wine system tray placeholders invisible after the global opacity override
[[window_rule]]
match.app_id = "^[Ee]xplorer\\.exe$"
match.title = ["^$", "^[Ww]ine [Ss]ystem [Tt]ray$", "^Wine$"]
opacity = 0.0

[[window_rule]]
match.app_id = "^([Ww]ineboot|[Ss]ervices)\\.exe$"
opacity = 0.0

[[window_rule]]
match.title = "^[Ww]ine [Ss]ystem [Tt]ray$"
opacity = 0.0
EOF
    else
        printf '# EyeCare: off\n' >"$tmp"
    fi
    mv -f "$tmp" "$EYECARE_FILE"
}

reload_umbriel() {
    if command -v umbriel >/dev/null 2>&1 && [ -n "${UMBRIEL_SOCKET:-}${WAYLAND_DISPLAY:-}" ]; then
        if ! umbriel msg config-reload >>"$LOG_FILE" 2>&1; then
            sleep 0.2
            umbriel msg config-reload >>"$LOG_FILE" 2>&1 || true
        fi
    fi
}

stop_wlsunset() {
    pkill -x wlsunset 2>/dev/null || true
}

start_wlsunset() {
    if command -v wlsunset >/dev/null 2>&1; then
        nohup wlsunset -T 6500 -t "$EYECARE_TEMP" -d 0.3 -S 00:00 -s 00:00 >/dev/null 2>&1 9>&- &
    fi
}

CURRENTLY_ON=false
if is_eyecare_on; then
    CURRENTLY_ON=true
fi

ACTION="${1:-toggle}"

if [ "$ACTION" = "--sync" ]; then
    if [ ! -f "$EYECARE_FILE" ]; then
        write_eyecare_file off || true
        CURRENTLY_ON=false
    fi
    sleep 1
    if command -v noctalia >/dev/null 2>&1; then
        noctalia msg nightlight-disable 2>/dev/null || true
    fi
    stop_wlsunset
    if [ "$CURRENTLY_ON" = "true" ]; then
        start_wlsunset
    fi
    exit 0
fi

if command -v noctalia >/dev/null 2>&1; then
    noctalia msg nightlight-disable 2>/dev/null || true
fi

case "$ACTION" in
    set-temp)
        new_temp="${2:-}"
        if [[ ! "$new_temp" =~ ^[0-9]+$ ]] || [ "$new_temp" -lt 1000 ] || [ "$new_temp" -gt 10000 ]; then
            echo "Usage: $0 set-temp <1000-10000>" >&2
            exit 2
        fi
        printf '%s\n' "$new_temp" >"$TEMP_FILE"
        EYECARE_TEMP="$new_temp"
        if [ "$CURRENTLY_ON" = "true" ]; then
            stop_wlsunset
            start_wlsunset
        fi
        exit 0
        ;;
    on)
        stop_wlsunset
        write_eyecare_file on
        reload_umbriel
        sleep 0.05
        start_wlsunset
        IS_TURNING_ON=true
        ;;
    off)
        stop_wlsunset
        write_eyecare_file off
        reload_umbriel
        IS_TURNING_ON=false
        ;;
    toggle|*)
        stop_wlsunset
        if [ "$CURRENTLY_ON" = "true" ]; then
            write_eyecare_file off
            reload_umbriel
            IS_TURNING_ON=false
        else
            write_eyecare_file on
            reload_umbriel
            sleep 0.05
            start_wlsunset
            IS_TURNING_ON=true
        fi
        ;;
esac

if command -v notify-send >/dev/null 2>&1; then
    if [ "$IS_TURNING_ON" = "true" ]; then
        notify-send -t 2000 "Eye Care : On"
    else
        notify-send -t 2000 "Eye Care : Off"
    fi
fi
