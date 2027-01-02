#!/usr/bin/env bash
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$here/../../.." && pwd)
shell_root="$repo_root/shell"
fixtures="$here/probe-thirdparty"
source_home="${NYXURI_PROBE_SOURCE_HOME:-$HOME}"
keep="${KEEP_ALIVE:-0}"
sway_pid=""
shell_pid=""
bus_pid=""
work=""

usage() {
    cat <<'EOF'
Usage: probe-thirdparty.sh [--plugin-dir <dir>]... [<dir>...]

No arguments runs the fixed fixture regression probe (overlay / bar-widget /
compositor / host-contract conflict / i18n / action / anchor search / bar options)
against shell/scripts/dev/probe-thirdparty.

With one or more plugin directories, runs the generic external-plugin smoke
probe instead: each directory must contain manifest.toml and is copied into the
isolated HOME before being enabled through the ledger. Both modes boot a private
headless Sway + session D-Bus with isolated HOME/XDG/runtime paths and fail on
QML TypeError/ReferenceError/compiled empty/is not a type lines in the shell log.

Exit codes: 0 pass, 1 probe failure, 2 missing tool or invalid invocation.
EOF
}

raw_plugin_dirs=()
while [ $# -gt 0 ]; do
    case "$1" in
        --plugin-dir)
            if [ $# -lt 2 ] || [ -z "$2" ]; then
                echo "error: --plugin-dir requires a directory" >&2
                exit 2
            fi
            raw_plugin_dirs+=("$2")
            shift 2
            ;;
        --plugin-dir=*)
            value="${1#*=}"
            if [ -z "$value" ]; then
                echo "error: --plugin-dir requires a directory" >&2
                exit 2
            fi
            raw_plugin_dirs+=("$value")
            shift 1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            while [ $# -gt 0 ]; do
                raw_plugin_dirs+=("$1")
                shift 1
            done
            ;;
        -*)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            raw_plugin_dirs+=("$1")
            shift 1
            ;;
    esac
done

plugin_dirs=()
plugin_ids=()
plugin_page_routes=()

first_settings_page() {
    awk '
        function check() {
            if (in_settings && !is_anchor && id != "") {
                print id
                printed = 1
            }
        }
        /^[[:space:]]*\[\[settings\]\][[:space:]]*$/ {
            check()
            if (printed) exit
            in_settings = 1
            is_anchor = 0
            id = ""
            next
        }
        /^[[:space:]]*\[/ {
            check()
            if (printed) exit
            in_settings = 0
            next
        }
        in_settings && /^[[:space:]]*route[[:space:]]*=/ { is_anchor = 1; next }
        in_settings && /^[[:space:]]*id[[:space:]]*=/ {
            line = $0
            sub(/^[[:space:]]*id[[:space:]]*=[[:space:]]*"/, "", line)
            sub(/".*$/, "", line)
            id = line
        }
        END { if (!printed) check() }
    ' "$1"
}

for dir in "${raw_plugin_dirs[@]}"; do
    if [ ! -d "$dir" ]; then
        echo "error: plugin directory not found: $dir" >&2
        exit 2
    fi
    abs=$(cd -- "$dir" && pwd)
    if [ ! -f "$abs/manifest.toml" ]; then
        echo "error: plugin directory has no manifest.toml: $abs" >&2
        exit 2
    fi
    id=$(sed -n 's/^[[:space:]]*id[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$abs/manifest.toml" | head -n 1)
    id="${id:-$(basename -- "$abs")}"
    case "$id" in
        ""|*/*|*\\*|.|..)
            echo "error: unsafe plugin id '$id' from $abs/manifest.toml" >&2
            exit 2
            ;;
    esac
    for existing in "${plugin_ids[@]}"; do
        if [ "$existing" = "$id" ]; then
            echo "error: duplicate plugin id '$id' in external plugin directories" >&2
            exit 2
        fi
    done
    plugin_dirs+=("$abs")
    plugin_ids+=("$id")
    plugin_page_routes+=("$(first_settings_page "$abs/manifest.toml")")
done
fixture_mode=1
if [ ${#plugin_dirs[@]} -gt 0 ]; then
    fixture_mode=0
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/nyxuri-thirdparty-probe.XXXXXX")

# shellcheck disable=SC2329
cleanup() {
    [ -n "$shell_pid" ] && kill "$shell_pid" 2>/dev/null || true
    [ -n "$bus_pid" ] && kill "$bus_pid" 2>/dev/null || true
    [ -n "$sway_pid" ] && kill "$sway_pid" 2>/dev/null || true
    if [ "$keep" = "1" ]; then
        echo "KEEP_ALIVE=1: workdir=$work"
    else
        rm -rf "$work"
    fi
}
trap cleanup EXIT

resolve_qs_bin() {
    if [ -n "${QS_BIN:-}" ] && [ -x "${QS_BIN}" ]; then
        printf '%s' "${QS_BIN}"
        return 0
    fi
    if [ -x /opt/qs-rs/bin/qs ]; then
        printf '%s' /opt/qs-rs/bin/qs
        return 0
    fi
    if command -v qs-rs >/dev/null 2>&1; then
        command -v qs-rs
        return 0
    fi
    if command -v qs >/dev/null 2>&1; then
        command -v qs
        return 0
    fi
    return 1
}

for tool in sway dbus-daemon; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "skip: $tool not available" >&2
        exit 2
    fi
done
QS_BIN="$(resolve_qs_bin)" || {
    echo "skip: qs-rs/qs not available" >&2
    exit 2
}
export QS_BIN

export HOME="$work/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"
export XDG_RUNTIME_DIR="$work/rt"
export WAYLAND_DISPLAY=wayland-1
export WLR_BACKENDS=headless
export WLR_RENDERER=pixman
export WLR_LIBINPUT_NO_DEVICES=1
export WLR_HEADLESS_OUTPUTS=1
export LIBGL_ALWAYS_SOFTWARE=1
if [ "$fixture_mode" = "1" ]; then
    export LANG=zh_CN.UTF-8
else
    export LANG=C.UTF-8
fi
export LC_ALL=C.UTF-8
export QT_QPA_PLATFORM=wayland

mkdir -p "$HOME/.config" "$HOME/.local/share/nyxuri/plugins" "$XDG_STATE_HOME/nyxuri" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
if [ -d "$source_home/.config/nyxuri" ]; then
    cp -a "$source_home/.config/nyxuri" "$HOME/.config/"
fi
plugins_home="$HOME/.local/share/nyxuri/plugins"
if [ "$fixture_mode" = "1" ]; then
    cp -a "$fixtures" "$plugins_home/probe-thirdparty"
    cp -a "$fixtures/probe.thirdparty" "$plugins_home/probe.thirdparty"
    cp -a "$fixtures/probe.compositor" "$plugins_home/probe.compositor"
    cp -a "$fixtures/probe.conflict" "$plugins_home/probe.conflict"
    cp -a "$fixtures/probe.sidebar" "$plugins_home/probe.sidebar"
else
    for index in "${!plugin_dirs[@]}"; do
        cp -a "${plugin_dirs[$index]}" "$plugins_home/${plugin_ids[$index]}"
    done
fi
mkdir -p "$HOME/.config/nyxuri"
if [ ! -f "$HOME/.config/nyxuri/config.toml" ]; then
    printf 'configVersion = 5\n' > "$HOME/.config/nyxuri/config.toml"
fi
if [ "$fixture_mode" = "1" ]; then
    mkdir -p "$HOME/.config/nyxuri/conf.d"
    printf '[preferences]\nlanguage = "zh_CN"\n' > "$HOME/.config/nyxuri/conf.d/99-probe-language.toml"
    cat >> "$HOME/.config/nyxuri/config.toml" <<'EOF'

[[bar.configs]]
id = "default"
name = "Bar"
enabled = true

[bar.configs.lanes]
left = ["workspaces", "media"]
middle = ["island"]
right = ["tray", "capsuleGroup", "powerButton", "probe.thirdparty"]
EOF
fi
printf '{"plugins":{}}' > "$XDG_STATE_HOME/nyxuri/state.json"

cat > "$work/sway.conf" <<EOF
xwayland disable
output * mode 1280x800@60Hz
default_border none
focus_follows_mouse no
EOF
sway -c "$work/sway.conf" > "$work/sway.log" 2>&1 &
sway_pid=$!
for _ in $(seq 1 100); do
    [ -S "$XDG_RUNTIME_DIR/wayland-1" ] && break
    sleep 0.1
done
SWAYSOCK="$XDG_RUNTIME_DIR/sway-ipc.$(id -u).$sway_pid.sock"
export SWAYSOCK
for _ in $(seq 1 100); do
    swaymsg -t get_version >/dev/null 2>&1 && break
    sleep 0.1
done
mapfile -t DBUS_FIELDS < <(dbus-daemon --session --fork --print-address=1 --print-pid=1)
export DBUS_SESSION_BUS_ADDRESS="${DBUS_FIELDS[0]}"
bus_pid="${DBUS_FIELDS[1]:-}"

export NYXURI_PROBE_MOUNT_MARKER="$work/mount-state"
export NYXURI_PROBE_PAGE_MARKER="$work/page-state"
export NYXURI_PROBE_ACTION_MARKER="$work/action-state"
export NYXURI_PROBE_BAR_MARKER="$work/bar-state"
export NYXURI_PROBE_COMPOSITOR_MARKER="$work/compositor-state"
export NYXURI_PROBE_CONFLICT_MARKER="$work/conflict-state"
export NYXURI_PROBE_SIDEBAR_MARKER="$work/sidebar-state"
if [ "$fixture_mode" = "1" ]; then
    export NYXURI_PROBE_COMPOSITOR=1
fi

(cd "$shell_root" && exec ./nyxuri-shell) > "$work/shell.log" 2>&1 &
shell_pid=$!
ready=0
for _ in $(seq 1 240); do
    if [ "$("$QS_BIN" -p "$shell_root" ipc call shell isReady 2>/dev/null | tail -1)" = "true" ]; then
        ready=1
        break
    fi
    kill -0 "$shell_pid" 2>/dev/null || break
    sleep 0.5
done
if [ "$ready" != "1" ]; then
    echo "FAIL: shell not ready" >&2
    tail -30 "$work/shell.log" >&2 || true
    exit 1
fi
for _ in $(seq 1 160); do
    grep -q "REAL_FIRST_FRAME" "$work/shell.log" && break
    sleep 0.5
done
sleep 3

diagnostics_flat() {
    "$QS_BIN" -p "$shell_root" ipc call shell diagnostics 2>/dev/null | tr -d ' \n\t' | sed 's/\\n//g' || true
}

module_entry() {
    local unit="$1" diag
    diag=$(diagnostics_flat)
    printf '%s' "$diag" | grep -oE "\"(unit|id)\":\"$unit\",\"enabled\":(true|false),\"state\":\"[a-z]+\"" | head -n 1 || true
}

module_has_error() {
    local id="$1" diag
    diag=$(diagnostics_flat)
    grep -qF "\"source\":\"plugin:$id\"" <<< "$diag" && return 0
    return 1
}

external_state() {
    local state="$1"
    local out='{"plugins":{'
    local first=1
    local id
    for id in "${plugin_ids[@]}"; do
        [ "$first" = "1" ] || out+=','
        out+="\"$id\":{\"state\":\"$state\"}"
        first=0
    done
    out+='}}'
    printf '%s' "$out"
}

fail=0
if [ "$fixture_mode" = "0" ]; then
    for id in "${plugin_ids[@]}"; do
        entry=""
        for _ in $(seq 1 40); do
            entry=$(module_entry "$id")
            [ -n "$entry" ] && break
            sleep 0.25
        done
        if [ -z "$entry" ]; then
            echo "FAIL: external plugin $id not registered by PluginRegistry" >&2
            fail=1
        elif ! grep -q '"enabled":false' <<< "$entry"; then
            echo "FAIL: external plugin $id enabled by default: $entry" >&2
            fail=1
        elif module_has_error "$id"; then
            echo "FAIL: external plugin $id reported a registry/host error" >&2
            fail=1
        else
            echo "PASS: external plugin $id registered and disabled by default"
        fi
    done

    external_state enabled > "$XDG_STATE_HOME/nyxuri/state.json"
    "$QS_BIN" -p "$shell_root" ipc call unit reload >/dev/null 2>&1 || true
    for id in "${plugin_ids[@]}"; do
        entry=""
        for _ in $(seq 1 80); do
            entry=$(module_entry "$id")
            if grep -qE '"enabled":true,"state":"(loaded|inactive)"' <<< "$entry"; then
                break
            fi
            sleep 0.25
        done
        if grep -qE '"enabled":true,"state":"(loaded|inactive)"' <<< "$entry" && ! module_has_error "$id"; then
            echo "PASS: external plugin $id enabled without runtime errors"
        else
            echo "FAIL: external plugin $id did not enable cleanly: ${entry:-<missing>}" >&2
            fail=1
        fi
    done
    sleep 2

    for index in "${!plugin_ids[@]}"; do
        page_route="${plugin_page_routes[$index]:-}"
        [ -n "$page_route" ] || continue
        id="${plugin_ids[$index]}"
        open_result=$("$QS_BIN" -p "$shell_root" ipc call settings open "$page_route" 2>/dev/null | tail -1 || true)
        page_ok=0
        state=""
        if [ "$open_result" = "OK" ]; then
            for _ in $(seq 1 80); do
                state=$("$QS_BIN" -p "$shell_root" ipc call control-center state 2>/dev/null | tr -d ' \n\t' || true)
                if grep -qF '"visible":true' <<< "$state" \
                    && grep -qF "\"route\":\"$page_route\"" <<< "$state"; then
                    page_ok=1
                    break
                fi
                sleep 0.25
            done
        fi
        if [ "$page_ok" = "1" ]; then
            echo "PASS: external plugin $id settings page opens"
        else
            echo "FAIL: external plugin $id settings page did not open (open='${open_result:-}', state='${state:-}')" >&2
            fail=1
        fi
        "$QS_BIN" -p "$shell_root" ipc call settings close >/dev/null 2>&1 || true
        sleep 1
    done

    external_state disabled > "$XDG_STATE_HOME/nyxuri/state.json"
    "$QS_BIN" -p "$shell_root" ipc call unit reload >/dev/null 2>&1 || true
    for id in "${plugin_ids[@]}"; do
        entry=""
        for _ in $(seq 1 80); do
            entry=$(module_entry "$id")
            if grep -q '"enabled":false' <<< "$entry"; then
                break
            fi
            sleep 0.25
        done
        if grep -q '"enabled":false' <<< "$entry"; then
            echo "PASS: external plugin $id disabled again"
        else
            echo "FAIL: external plugin $id stayed enabled after disable: ${entry:-<missing>}" >&2
            fail=1
        fi
    done
else
    if [ -e "$NYXURI_PROBE_MOUNT_MARKER" ]; then
        echo "FAIL: third-party plugin mounted while disabled" >&2
        fail=1
    else
        echo "PASS: third-party plugin default off (no marker)"
    fi
    if [ -e "$NYXURI_PROBE_BAR_MARKER" ]; then
        echo "FAIL: third-party bar widget mounted while disabled" >&2
        fail=1
    else
        echo "PASS: third-party bar widget hidden while disabled"
    fi
    if [ -e "$NYXURI_PROBE_COMPOSITOR_MARKER" ]; then
        echo "FAIL: third-party compositor mounted while disabled" >&2
        fail=1
    else
        echo "PASS: third-party compositor inactive while disabled"
    fi
    if [ -e "$NYXURI_PROBE_SIDEBAR_MARKER" ]; then
        echo "FAIL: third-party sidebar panel mounted while disabled" >&2
        fail=1
    else
        echo "PASS: third-party sidebar panel inactive while disabled"
    fi
    sidebar_disabled_open=$("$QS_BIN" -p "$shell_root" ipc call sidebar open probe-notes 2>/dev/null | tail -1 || true)
    if [ "$sidebar_disabled_open" = "INVALID_SIDE" ]; then
        echo "PASS: disabled third-party sidebar refuses open"
    else
        echo "FAIL: disabled third-party sidebar open returned '$sidebar_disabled_open'" >&2
        fail=1
    fi

    printf '{"plugins":{"probe-thirdparty":{"state":"enabled"},"probe.thirdparty":{"state":"enabled"},"probe.compositor":{"state":"enabled"},"probe.conflict":{"state":"enabled"},"probe.sidebar":{"state":"enabled"}}}' > "$XDG_STATE_HOME/nyxuri/state.json"
    "$QS_BIN" -p "$shell_root" ipc call unit reload >/dev/null 2>&1 || true
    mounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_MOUNT_MARKER" ] && grep -q "mounted" "$NYXURI_PROBE_MOUNT_MARKER"; then
            mounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$mounted" = "1" ]; then
        echo "PASS: third-party overlay mounted after enable"
    else
        echo "FAIL: third-party overlay did not mount" >&2
        tail -30 "$work/shell.log" >&2 || true
        fail=1
    fi

    hot_reloaded=0
    hot_version=""
    sed -i 's/PROBE_QML_V1/PROBE_QML_V2/' \
        "$plugins_home/probe-thirdparty/ProbeOverlayState.qml"
    "$QS_BIN" -p "$shell_root" ipc call plugin rescan >/dev/null 2>&1 || true
    sleep 1
    for _ in $(seq 1 80); do
        hot_version=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty version 2>/dev/null | tail -1 || true)
        if [ "$hot_version" = "PROBE_QML_V2" ]; then
            hot_reloaded=1
            break
        fi
        sleep 0.25
    done
    if [ "$hot_reloaded" = "1" ]; then
        echo "PASS: third-party QML hot reload applied without shell restart"
    else
        echo "FAIL: third-party QML hot reload did not land (last version '${hot_version}')" >&2
        tail -20 "$work/shell.log" >&2 || true
        fail=1
    fi

    bar_mounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_BAR_MARKER" ] && grep -q "mounted" "$NYXURI_PROBE_BAR_MARKER"; then
            bar_mounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$bar_mounted" = "1" ]; then
        echo "PASS: third-party bar widget mounted after enable"
    else
        echo "FAIL: third-party bar widget did not mount" >&2
        tail -30 "$work/shell.log" >&2 || true
        fail=1
    fi

    compositor_mounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_COMPOSITOR_MARKER" ] && grep -q "mounted" "$NYXURI_PROBE_COMPOSITOR_MARKER"; then
            compositor_mounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$compositor_mounted" = "1" ]; then
        echo "PASS: third-party compositor selected and mounted after enable"
    else
        echo "FAIL: third-party compositor did not mount" >&2
        tail -30 "$work/shell.log" >&2 || true
        fail=1
    fi

    sidebar_mounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_SIDEBAR_MARKER" ] && grep -q "sidebar-mounted" "$NYXURI_PROBE_SIDEBAR_MARKER"; then
            sidebar_mounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$sidebar_mounted" = "1" ]; then
        echo "PASS: third-party sidebar panel mounted after enable"
    else
        echo "FAIL: third-party sidebar panel did not mount" >&2
        tail -30 "$work/shell.log" >&2 || true
        fail=1
    fi
    sidebar_opened=$("$QS_BIN" -p "$shell_root" ipc call sidebar open probe-notes 2>/dev/null | tail -1 || true)
    if [ "$sidebar_opened" = "PROBE.SIDEBAR.PANEL_OPEN" ]; then
        echo "PASS: third-party sidebar opens through manifest alias"
    else
        echo "FAIL: third-party sidebar open returned '$sidebar_opened'" >&2
        fail=1
    fi
    sidebar_closed=$("$QS_BIN" -p "$shell_root" ipc call sidebar close probe.sidebar.panel 2>/dev/null | tail -1 || true)
    case "$sidebar_closed" in
        *_CLOSED) echo "PASS: third-party sidebar closes through sidebar IPC" ;;
        *) echo "FAIL: third-party sidebar close returned '$sidebar_closed'" >&2; fail=1 ;;
    esac
    extra_opened=$("$QS_BIN" -p "$shell_root" ipc call sidebar open probe-extra 2>/dev/null | tail -1 || true)
    if [ "$extra_opened" = "PROBE.SIDEBAR.EXTRA_OPEN" ]; then
        echo "PASS: second third-party sidebar panel opens through manifest alias"
    else
        echo "FAIL: second third-party sidebar open returned '$extra_opened'" >&2
        fail=1
    fi
    extra_closed=$("$QS_BIN" -p "$shell_root" ipc call sidebar close probe.sidebar.extra 2>/dev/null | tail -1 || true)
    case "$extra_closed" in
        *_CLOSED) echo "PASS: second third-party sidebar panel closes through sidebar IPC" ;;
        *) echo "FAIL: second third-party sidebar close returned '$extra_closed'" >&2; fail=1 ;;
    esac

    sleep 2
    if [ -e "$NYXURI_PROBE_CONFLICT_MARKER" ] || ! grep -aq "host contract conflict" "$work/shell.log"; then
        echo "FAIL: third-party host contract conflict was not rejected at runtime" >&2
        fail=1
    else
        echo "PASS: third-party host contract conflict rejected at runtime"
    fi

    pong=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty ping 2>/dev/null | tail -1 || true)
    if [ "$pong" = "pong" ]; then
        echo "PASS: third-party IPC target answers ping"
    else
        echo "FAIL: third-party IPC ping returned '$pong'" >&2
        fail=1
    fi

    defaults=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty defaults 2>/dev/null | tail -1 || true)
    if [ "$defaults" = '[true,"first",1,"hello"]' ]; then
        echo "PASS: schema defaults resolved from manifest and derived types"
    else
        echo "FAIL: third-party schema defaults returned '$defaults'" >&2
        fail=1
    fi

    i18n_out=""
    for _ in $(seq 1 40); do
        i18n_out=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty i18n 2>/dev/null | tail -1 || true)
        if [ "$i18n_out" = '["ZH_PROBE_PING","ZH_PROBE_MARK","Conflict probe sentinel","zh_CN"]' ]; then
            break
        fi
        sleep 0.25
    done
    if [ "$i18n_out" = '["ZH_PROBE_PING","ZH_PROBE_MARK","Conflict probe sentinel","zh_CN"]' ]; then
        echo "PASS: third-party i18n merged from accepted plugin and conflict dictionary ignored"
    else
        echo "FAIL: third-party i18n lookup returned '${i18n_out:-<empty>}'" >&2
        fail=1
    fi

    action_ids=""
    for _ in $(seq 1 40); do
        action_ids=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty actions 2>/dev/null | tail -1 || true)
        if grep -qF '"nyxuri:probe-thirdparty:mark"' <<< "$action_ids"; then
            break
        fi
        sleep 0.25
    done
    execute_result=""
    action_ok=0
    if grep -qF '"nyxuri:probe-thirdparty:mark"' <<< "$action_ids"; then
        execute_result=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty execute "nyxuri:probe-thirdparty:mark" 2>/dev/null | tail -1 || true)
        if [ "$execute_result" = "ACCEPTED" ]; then
            for _ in $(seq 1 80); do
                if [ -f "$NYXURI_PROBE_ACTION_MARKER" ] && grep -q "executed" "$NYXURI_PROBE_ACTION_MARKER"; then
                    action_ok=1
                    break
                fi
                sleep 0.25
            done
        fi
    fi
    if [ "$action_ok" = "1" ]; then
        echo "PASS: third-party action executes through SpotlightCatalog and ActionGateway"
    else
        echo "FAIL: third-party action execution did not reach its IPC handler (actions='${action_ids:-}', result='${execute_result:-}')" >&2
        fail=1
    fi

    bar_options=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty barOptions 2>/dev/null | tail -1 || true)
    if grep -qF '[true,"file://' <<< "$bar_options" \
        && grep -qF 'ProbeBarOptions.qml"]' <<< "$bar_options"; then
        echo "PASS: third-party bar widget options registered in BarWidgetRegistry"
    else
        echo "FAIL: third-party bar widget options returned '${bar_options:-<empty>}'" >&2
        fail=1
    fi

    "$QS_BIN" -p "$shell_root" ipc call settings open probe-thirdparty >/dev/null 2>&1 || true
    page=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_PAGE_MARKER" ] && grep -q "page" "$NYXURI_PROBE_PAGE_MARKER"; then
            page=1
            break
        fi
        sleep 0.25
    done
    if [ "$page" = "1" ]; then
        echo "PASS: third-party settings page loaded"
    else
        echo "FAIL: third-party settings page did not load" >&2
        fail=1
    fi

    anchors_out=""
    for _ in $(seq 1 40); do
        anchors_out=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty anchors 2>/dev/null | tail -1 || true)
        if grep -qF '"probe-thirdparty.section.overlay"' <<< "$anchors_out"; then
            break
        fi
        sleep 0.25
    done
    search_index=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty searchIndex 2>/dev/null | tail -1 || true)
    if grep -qF '"probe-thirdparty.section.overlay"' <<< "$anchors_out" \
        && grep -qF '{"id":"probe-thirdparty.section.overlay","anchor":true}' <<< "$search_index"; then
        echo "PASS: third-party manifest anchor registered in SettingsSearch"
    else
        echo "FAIL: third-party manifest anchor not registered/indexed (anchors='${anchors_out:-}', index='${search_index:-}')" >&2
        fail=1
    fi
    owner_warn=0
    if grep -aqF "anchor 'shell.section.log' is owned by 'shell.settings', not 'probe-thirdparty'" "$work/shell.log"; then
        owner_warn=1
    fi
    if grep -qF '"shell.section.log"' <<< "$anchors_out" \
        || grep -qF '"probe-thirdparty.section.undeclared"' <<< "$anchors_out" \
        || [ "$owner_warn" != "1" ]; then
        echo "FAIL: third-party foreign/undeclared anchor was not refused by owner policy (anchors='${anchors_out:-}', owner_warn='$owner_warn')" >&2
        fail=1
    else
        echo "PASS: third-party foreign anchor refused by owner policy"
    fi

    search_request=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty searchAnchor "probe-thirdparty.section.overlay" 2>/dev/null | tail -1 || true)
    search_ok=0
    search_state=""
    for _ in $(seq 1 80); do
        search_state=$("$QS_BIN" -p "$shell_root" ipc call probe-thirdparty searchState 2>/dev/null | tail -1 || true)
        if grep -qF '"revealed":true' <<< "$search_state" \
            && grep -qF '"error":""' <<< "$search_state" \
            && grep -qF '"target":""' <<< "$search_state"; then
            search_ok=1
            break
        fi
        if grep -qF '"error":""' < <([ -n "$search_state" ] && ! printf '%s' "$search_state"); then
            break
        fi
        sleep 0.25
    done
    if [ "$search_ok" = "1" ]; then
        echo "PASS: third-party anchor search reveals page target"
    else
        echo "FAIL: third-party anchor search did not reveal (request='${search_request:-}', state='${search_state:-}')" >&2
        fail=1
    fi

    schema_open=$("$QS_BIN" -p "$shell_root" ipc call settings open probe-controls 2>/dev/null | tail -1 || true)
    if [ "$schema_open" = "OK" ]; then
        echo "PASS: third-party schema settings page opens"
    else
        echo "FAIL: third-party schema settings page open returned '$schema_open'" >&2
        fail=1
    fi
    sleep 4
    if command -v grim >/dev/null 2>&1; then
        grim "$work/thirdparty.png" >/dev/null 2>&1 || true
    fi

    printf '{"plugins":{"probe-thirdparty":{"state":"disabled"},"probe.thirdparty":{"state":"disabled"},"probe.compositor":{"state":"disabled"},"probe.conflict":{"state":"disabled"},"probe.sidebar":{"state":"disabled"}}}' > "$XDG_STATE_HOME/nyxuri/state.json"
    "$QS_BIN" -p "$shell_root" ipc call unit reload >/dev/null 2>&1 || true
    unmounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_MOUNT_MARKER" ] && grep -q "unmounted" "$NYXURI_PROBE_MOUNT_MARKER"; then
            unmounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$unmounted" = "1" ]; then
        echo "PASS: third-party overlay unmounted after disable"
    else
        echo "FAIL: third-party overlay did not unmount" >&2
        fail=1
    fi

    bar_unmounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_BAR_MARKER" ] && grep -q "unmounted" "$NYXURI_PROBE_BAR_MARKER"; then
            bar_unmounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$bar_unmounted" = "1" ]; then
        echo "PASS: third-party bar widget unmounted after disable"
    else
        echo "FAIL: third-party bar widget did not unmount" >&2
        fail=1
    fi

    compositor_unmounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_COMPOSITOR_MARKER" ] && grep -q "unmounted" "$NYXURI_PROBE_COMPOSITOR_MARKER"; then
            compositor_unmounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$compositor_unmounted" = "1" ]; then
        echo "PASS: third-party compositor unmounted after disable"
    else
        echo "FAIL: third-party compositor did not unmount" >&2
        tail -30 "$work/shell.log" >&2 || true
        fail=1
    fi

    sidebar_unmounted=0
    for _ in $(seq 1 80); do
        if [ -f "$NYXURI_PROBE_SIDEBAR_MARKER" ] && grep -q "sidebar-unmounted" "$NYXURI_PROBE_SIDEBAR_MARKER"; then
            sidebar_unmounted=1
            break
        fi
        sleep 0.25
    done
    if [ "$sidebar_unmounted" = "1" ]; then
        echo "PASS: third-party sidebar panel unmounted after disable"
    else
        echo "FAIL: third-party sidebar panel did not unmount" >&2
        fail=1
    fi
    disabled_toggle=$("$QS_BIN" -p "$shell_root" ipc call sidebar toggle probe-notes 2>/dev/null | tail -1 || true)
    if [ "$disabled_toggle" = "INVALID_SIDE" ]; then
        echo "PASS: disabled third-party sidebar refuses toggle"
    else
        echo "FAIL: disabled third-party sidebar toggle returned '$disabled_toggle'" >&2
        fail=1
    fi
fi

qml_errors=$(grep -aE "TypeError|ReferenceError|compiled empty|is not a type" "$work/shell.log" || true)
if [ -n "$qml_errors" ]; then
    echo "FAIL: shell log reports QML errors:" >&2
    printf '%s\n' "$qml_errors" | head -10 >&2
    fail=1
else
    echo "PASS: shell log free of QML errors"
fi

if [ "$fail" = "0" ]; then
    echo "THIRD-PARTY PROBE: PASS"
else
    echo "THIRD-PARTY PROBE: FAIL" >&2
fi
exit "$fail"
