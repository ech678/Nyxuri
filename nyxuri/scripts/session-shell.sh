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
state_dir="$state_root/nyxuri"
startup_record="$state_dir/shell-startup.json"
session_log="$state_dir/nyxuri-shell-session.log"
active_shell="noctalia"
if [ -r "$state_file" ]; then
    if grep -Eq '"active_shell"[[:space:]]*:[[:space:]]*"nyxuri-shell"' "$state_file" 2>/dev/null; then
        active_shell="nyxuri-shell"
    fi
fi

json_escape() {
    local value="${1-}"
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//$'\n'/\\n}"
    value="${value//$'\r'/\\r}"
    value="${value//$'\t'/\\t}"
    printf '%s' "$value"
}

write_startup_record() {
    local intended="${1:-unknown}" actual="${2:-unknown}" result="${3:-unknown}"
    local exit_code="${4:-}" elapsed_ms="${5:-}" stage="${6:-}" reason="${7:-}" log_path="${8:-}"
    local ts tmp rc_json el_json
    ts="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || printf '%s' '1970-01-01T00:00:00Z')"
    rc_json="null"
    if [ -n "$exit_code" ]; then rc_json="$exit_code"; fi
    el_json="null"
    if [ -n "$elapsed_ms" ]; then el_json="$elapsed_ms"; fi
    mkdir -p "$state_dir" 2>/dev/null || return 0
    tmp="$state_dir/.shell-startup.json.$$"
    if {
        printf '{\n'
        printf '  "schemaVersion": 1,\n'
        printf '  "timestamp": "%s",\n' "$ts"
        printf '  "source": "session-shell",\n'
        printf '  "result": "%s",\n' "$(json_escape "$result")"
        printf '  "intended": "%s",\n' "$(json_escape "$intended")"
        printf '  "actual": "%s",\n' "$(json_escape "$actual")"
        printf '  "exit_code": %s,\n' "$rc_json"
        printf '  "elapsed_ms": %s,\n' "$el_json"
        printf '  "stage": "%s",\n' "$(json_escape "$stage")"
        printf '  "reason": "%s",\n' "$(json_escape "$reason")"
        printf '  "log_path": "%s"\n' "$(json_escape "$log_path")"
        printf '}\n'
    } >"$tmp" 2>/dev/null; then
        chmod 600 "$tmp" 2>/dev/null || true
        mv -f "$tmp" "$startup_record" 2>/dev/null || rm -f "$tmp" 2>/dev/null || true
    else
        rm -f "$tmp" 2>/dev/null || true
    fi
}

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
        log_dir="$state_dir"
        mkdir -p "$log_dir" 2>/dev/null || true
        write_startup_record "nyxuri-shell" "unknown" "attempt" "" "" "LAUNCH" "" "$session_log"
        start_ts=$(date +%s)
        set +e
        "$custom_shell_bin" >>"$session_log" 2>&1
        rc=$?
        set -e
        elapsed=$(( $(date +%s) - start_ts ))
        elapsed_ms=$(( elapsed * 1000 ))
        if [ "$rc" -eq 0 ] || [ "$rc" -eq 130 ] || [ "$rc" -eq 143 ] || [ "$elapsed" -ge 15 ]; then
            printf '%s [nyxuri-shell] exited rc=%s elapsed=%ss\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || true)" "$rc" "$elapsed" >>"$session_log" 2>/dev/null || true
            write_startup_record "nyxuri-shell" "nyxuri-shell" "exited" "$rc" "$elapsed_ms" "EXITED" "" "$session_log"
            exit "$rc"
        fi
        printf '%s [nyxuri-shell] startup failure rc=%s elapsed=%ss; falling back to Noctalia\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || true)" "$rc" "$elapsed" >>"$session_log" 2>/dev/null || true
        reason="Nyxuri Shell exited during startup (rc=$rc, elapsed=${elapsed}s); fell back to Noctalia"
        write_startup_record "nyxuri-shell" "noctalia" "failed" "$rc" "$elapsed_ms" "EARLY_EXIT" "$reason" "$session_log"
        (
            sleep 1
            notify-send -u critical -a "Nyxuri" "Nyxuri Desktop Shell" \
                "自研 Shell 启动异常，已回退至 Noctalia\nNyxuri shell exited unexpectedly, fell back to Noctalia.\n日志/log: $session_log"
        ) >/dev/null 2>&1 &
        echo "Nyxuri shell ($custom_shell_bin) failed during startup (rc=$rc), falling back to Noctalia; log: $session_log; record: $startup_record" >&2
    else
        mkdir -p "$state_dir" 2>/dev/null || true
        reason="Nyxuri Shell binary is not executable: ${custom_shell_bin:-<unset>}"
        write_startup_record "nyxuri-shell" "noctalia" "failed" "" "" "PREFLIGHT" "$reason" "$session_log"
        (
            sleep 2
            notify-send -u critical -a "Nyxuri" "Nyxuri Desktop Shell" \
                "自研 Shell 启动失败，已平滑回退至 Noctalia\nNyxuri shell failed to launch, fell back to Noctalia.\n日志/log: $session_log"
        ) >/dev/null 2>&1 &
        echo "Nyxuri shell (${custom_shell_bin:-<unset>}) is not executable, falling back to Noctalia; log: $session_log; record: $startup_record" >&2
    fi
else
    write_startup_record "noctalia" "noctalia" "ready" "" "" "EXEC" "" ""
fi
exec noctalia
