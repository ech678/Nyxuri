#!/usr/bin/env bash
# ==============================================================================
# Nyxuri shell action gateway (shell-action.sh)
# Unified dispatch gateway decoupling desktop shell actions from compositor keybinds.
# ==============================================================================

set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ACTION_TOOLS_LIB="${NYXURI_ACTION_TOOLS_LIB:-${SCRIPT_DIR}/action-tools.sh}"
if [ -r "${ACTION_TOOLS_LIB}" ]; then
    # shellcheck disable=SC1090
    . "${ACTION_TOOLS_LIB}"
fi

action="${1:-}"

state_root="${XDG_STATE_HOME:-$HOME/.local/state}"
state_file="$state_root/nyxuri/state.json"
active_shell="noctalia"
if [ -r "$state_file" ]; then
    if grep -Eq '"active_shell"[[:space:]]*:[[:space:]]*"nyxuri-shell"' "$state_file" 2>/dev/null; then
        active_shell="nyxuri-shell"
    fi
fi

# A hard restart is shell-agnostic: the CLI probes what is running, stops it
# and spawns a fresh instance. Handle it before per-shell dispatch so a broken
# custom shell binary cannot block its own recovery path.
if [ "$action" = "restart" ]; then
    if command -v nyxuri >/dev/null 2>&1; then
        exec nyxuri shell restart
    fi
    echo "nyxuri CLI not found in PATH; cannot restart the shell." >&2
    exit 1
fi

if [ "$active_shell" = "nyxuri-shell" ]; then
    custom_shell_bin="${NYXURI_CUSTOM_SHELL_BIN:-}"
    if [ -z "$custom_shell_bin" ] && [ -r "$state_file" ]; then
        custom_bin_json=$(grep -o '"custom_shell_bin"[[:space:]]*:[[:space:]]*"[^"]*"' "$state_file" 2>/dev/null | head -n 1 | sed 's/.*"[[:space:]]*:[[:space:]]*"//;s/"//' || true)
        if [ -n "$custom_bin_json" ]; then
            custom_shell_bin="$custom_bin_json"
        fi
    fi

    if [ -z "$custom_shell_bin" ] && command -v nyxuri-shell >/dev/null 2>&1; then
        custom_shell_bin=$(command -v nyxuri-shell)
    fi

    if [ -n "$custom_shell_bin" ] && [ -x "$custom_shell_bin" ]; then
        exec "$custom_shell_bin" --action "$action"
    else
        echo "Warning: Nyxuri shell binary is missing or not executable (${custom_shell_bin:-none}), falling back to Noctalia." >&2
    fi
fi

run_action_tool() {
    local action="${1:-}"
    shift || true
    if declare -F action_tools_run >/dev/null 2>&1; then
        action_tools_run "${action}" "$@"
        return $?
    fi
    if command -v nyxuri >/dev/null 2>&1; then
        exec nyxuri tool --exec "${action}" "$@"
    fi
    printf 'Action tool resolver unavailable.\n' >&2
    return 1
}

case "$action" in
    launcher)
        exec noctalia msg panel-toggle launcher
        ;;
    session)
        exec noctalia msg panel-toggle session
        ;;
    settings)
        exec noctalia msg settings-toggle
        ;;
    clipboard)
        exec noctalia msg panel-toggle clipboard
        ;;
    lock)
        exec noctalia msg session lock
        ;;
    wallpaper-random)
        exec noctalia msg wallpaper-random
        ;;
    wallpaper-picker)
        run_action_tool "wallpaper-picker"
        ;;
    radial-launcher)
        run_action_tool "launcher"
        ;;
    translate)
        run_action_tool "translate"
        ;;
    super-down|super-up)
        exit 0
        ;;
    *)
        echo "Unknown shell action: $action" >&2
        echo "Usage: $0 {launcher|session|settings|clipboard|lock|wallpaper-random|wallpaper-picker|radial-launcher|translate|super-down|super-up|restart}" >&2
        exit 1
        ;;
esac
