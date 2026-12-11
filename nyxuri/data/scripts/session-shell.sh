#!/usr/bin/env bash
# ==============================================================================
# Nyxuri session shell gateway (session-shell.sh)
# Launches desktop shell and cleans up leftover compositor session scopes.
# ==============================================================================

set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"

systemctl --user stop 'app-*-noctalia-*.scope' >/dev/null 2>&1 || true

# Wait briefly for Wayland socket on cold login before spawning the shell.
if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -n "${WAYLAND_DISPLAY:-}" ]; then
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] && break
        sleep 0.2
    done
fi

state_root="${XDG_STATE_HOME:-$HOME/.local/state}"
state_file="$state_root/nyxuri/state.json"
if [ ! -r "$state_file" ] && [ -r "$state_root/NyxNiri/state.json" ]; then
    state_file="$state_root/NyxNiri/state.json"
fi
active_shell="noctalia"
if [ -r "$state_file" ]; then
    if grep -Eq '"active_shell"[[:space:]]*:[[:space:]]*"(nyxuri-shell|custom)"' "$state_file" 2>/dev/null; then
        active_shell="nyxuri-shell"
    fi
fi

if [ "$active_shell" = "nyxuri-shell" ] || [ "$active_shell" = "custom" ]; then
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

    if [ -n "$custom_shell_bin" ] && [ ! -x "$custom_shell_bin" ]; then
        healed="${custom_shell_bin%/bin/nyxuri-shell}/nyxuri-shell"
        if [ -x "$healed" ]; then
            custom_shell_bin="$healed"
        fi
    fi

    if [ -n "$custom_shell_bin" ] && [ -x "$custom_shell_bin" ]; then
        log_dir="$state_root/nyxuri"
        mkdir -p "$log_dir" 2>/dev/null || true
        start_ts=$(date +%s)
        set +e
        "$custom_shell_bin" >>"$log_dir/nyxuri-shell-session.log" 2>&1
        rc=$?
        set -e
        elapsed=$(( $(date +%s) - start_ts ))
        if [ "$rc" -eq 0 ] || [ "$rc" -eq 130 ] || [ "$rc" -eq 143 ] || [ "$elapsed" -ge 15 ]; then
            exit "$rc"
        fi
        (
            sleep 1
            notify-send -u critical -a "Nyxuri" "Nyxuri Desktop Shell" \
                "自研 Shell 启动异常，已回退至 Noctalia\nNyxuri shell exited unexpectedly, fell back to Noctalia."
        ) >/dev/null 2>&1 &
        echo "Nyxuri shell ($custom_shell_bin) failed during startup (rc=$rc), falling back to Noctalia" >&2
    else
        (
            sleep 2
            notify-send -u critical -a "Nyxuri" "Nyxuri Desktop Shell" \
                "自研 Shell 启动失败，已平滑回退至 Noctalia\nNyxuri shell failed to launch, fell back to Noctalia."
        ) >/dev/null 2>&1 &
        echo "Nyxuri shell (${custom_shell_bin:-<unset>}) is not executable, falling back to Noctalia" >&2
    fi
fi
exec noctalia
