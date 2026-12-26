#!/usr/bin/env bash
set -uo pipefail

script_dir=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
shell_dir=$(CDPATH='' cd -- "${script_dir}/../.." && pwd)
root_dir=$(CDPATH='' cd -- "${shell_dir}/.." && pwd)
interval="0.5"
plugins_only=0
dry_run=0

usage() {
    cat <<'EOF'
Usage: hot-reload.sh [--shell-dir <dir>] [--interval <seconds>] [--plugins-only] [--dry-run]
  First-party plugin QML/JS changes -> `qs ipc call plugin rescan` (hot reload, no restart).
  Other shell QML/JS changes -> restart command (NYXURI_DEV_RESTART_CMD or nyxuri-shell --action restart).
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --shell-dir) shell_dir="${2:-}"; shift 2 ;;
        --interval) interval="${2:-}"; shift 2 ;;
        --plugins-only) plugins_only=1; shift ;;
        --dry-run) dry_run=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "hot-reload: unknown argument: $1" >&2; usage >&2; exit 2 ;;
    esac
done

[ -d "$shell_dir/plugins" ] || { echo "hot-reload: shell dir not found: $shell_dir" >&2; exit 2; }
command -v find >/dev/null 2>&1 || { echo "hot-reload: find is required" >&2; exit 2; }
command -v touch >/dev/null 2>&1 || { echo "hot-reload: touch is required" >&2; exit 2; }

stamp_dir="${TMPDIR:-/tmp}/nyxuri-hot-reload-$$"
mkdir -p "$stamp_dir"
plugins_stamp="$stamp_dir/plugins"
host_stamp="$stamp_dir/host"
touch "$plugins_stamp" "$host_stamp"

plugins_changed() {
    [ -n "$(find "$shell_dir/plugins" -newer "$plugins_stamp" -print -quit 2>/dev/null)" ]
}

host_changed() {
    [ -n "$(find "$shell_dir" -path "$shell_dir/plugins" -prune -o -newer "$host_stamp" -print -quit 2>/dev/null)" ]
}

rescan_plugins() {
    if [ "$dry_run" = "1" ]; then
        echo "hot-reload: [dry-run] qs -p $shell_dir ipc call plugin rescan"
        return 0
    fi
    if command -v qs >/dev/null 2>&1; then
        qs -p "$shell_dir" ipc call plugin rescan >/dev/null 2>&1 || echo "hot-reload: plugin rescan failed (is the shell running?)" >&2
    else
        echo "hot-reload: qs not found; cannot trigger plugin rescan" >&2
    fi
}

restart_shell() {
    if [ "$dry_run" = "1" ]; then
        echo "hot-reload: [dry-run] restart shell"
        return 0
    fi
    if [ -n "${NYXURI_DEV_RESTART_CMD:-}" ]; then
        bash -c "$NYXURI_DEV_RESTART_CMD" || echo "hot-reload: restart command failed" >&2
        return 0
    fi
    if command -v nyxuri >/dev/null 2>&1; then
        nyxuri shell restart || echo "hot-reload: nyxuri shell restart failed" >&2
        return 0
    fi
    if [ -x "$shell_dir/nyxuri-shell" ]; then
        "$shell_dir/nyxuri-shell" --action restart || echo "hot-reload: shell restart failed (set NYXURI_DEV_RESTART_CMD)" >&2
        return 0
    fi
    echo "hot-reload: no restart command available; set NYXURI_DEV_RESTART_CMD" >&2
}

trap 'rm -rf "$stamp_dir"; exit 0' EXIT INT TERM

sleep "$interval"
touch "$plugins_stamp" "$host_stamp"

while true; do
    sleep "$interval"
    if plugins_changed; then
        touch "$plugins_stamp"
        echo "hot-reload: plugins changed -> rescan"
        rescan_plugins
    fi
    if [ "$plugins_only" = "0" ]; then
        if host_changed; then
            touch "$host_stamp"
            echo "hot-reload: host QML changed -> restart"
            restart_shell
        fi
    fi
done
