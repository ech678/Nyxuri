# shellcheck shell=bash
ACTION_TOOLS_HELPER_DIR=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)

action_tools_find_root() {
    local root nyxuri_bin
    for root in \
        "${NYXURI_ACTION_TOOLS_ROOT:-}" \
        "${ACTION_TOOLS_HELPER_DIR:+${ACTION_TOOLS_HELPER_DIR}/../..}" \
        "${SHELL_DIR:+${SHELL_DIR}/..}" \
        "/usr/share/nyxuri"; do
        [ -n "${root}" ] || continue
        if [ -f "${root}/nyxuri/host/tools.py" ]; then
            (CDPATH='' cd -- "${root}" && pwd)
            return 0
        fi
    done
    if command -v nyxuri >/dev/null 2>&1; then
        nyxuri_bin=$(readlink -f -- "$(command -v nyxuri)" 2>/dev/null || true)
        if [ -n "${nyxuri_bin}" ]; then
            root=$(CDPATH='' cd -- "$(dirname -- "$(dirname -- "${nyxuri_bin}")")" 2>/dev/null && pwd || true)
            if [ -n "${root}" ] && [ -f "${root}/nyxuri/host/tools.py" ]; then
                printf '%s\n' "${root}"
                return 0
            fi
        fi
    fi
    return 1
}

action_tools_run() {
    local action="${1:-}"
    shift || true
    if [ -z "${action}" ]; then
        printf 'Missing tool action.\n' >&2
        return 2
    fi
    local root
    if root=$(action_tools_find_root) && command -v python3 >/dev/null 2>&1; then
        export PYTHONPATH="${root}${PYTHONPATH:+:${PYTHONPATH}}"
        exec python3 -m nyxuri.host.tools --exec "${action}" "$@"
    fi
    if command -v nyxuri >/dev/null 2>&1; then
        exec nyxuri tool --exec "${action}" "$@"
    fi
    printf 'Action tool resolver unavailable.\n' >&2
    return 1
}

action_tools_resolve() {
    local action="${1:-}"
    if [ -z "${action}" ]; then
        printf 'Missing tool action.\n' >&2
        return 2
    fi
    local root
    if root=$(action_tools_find_root) && command -v python3 >/dev/null 2>&1; then
        PYTHONPATH="${root}${PYTHONPATH:+:${PYTHONPATH}}" python3 -m nyxuri.host.tools "${action}"
        return $?
    fi
    if command -v nyxuri >/dev/null 2>&1; then
        nyxuri tool "${action}"
        return $?
    fi
    return 1
}
