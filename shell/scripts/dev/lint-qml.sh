#!/usr/bin/env bash

set -euo pipefail

script_dir=$(
    CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd
)
repo_root=$(
    CDPATH='' cd -- "${script_dir}/../.." && pwd
)
build_root=${NYXURI_BUILD_DIR:-${repo_root}/build}
qml_build_dir=${NYXURI_QML_BUILD_DIR:-${build_root}/qml}
qmlls_config=${repo_root}/.qmlls.ini
tooling_timeout=${NYXURI_QML_TOOLING_TIMEOUT:-5}

scope=changed
force_qs_check=false
case "${1:-}" in
    '') ;;
    --all) scope=all ;;
    --qs-check) force_qs_check=true ;;
    -h|--help) printf 'Usage: %s [--all | --qs-check]\n' "$0"; exit 0 ;;
    *) printf 'error: unknown option: %s\n' "$1" >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || exit 2
cd "${repo_root}"

find_qs_rs() {
    if [[ -n "${QS_BIN:-}" && -x "${QS_BIN}" ]]; then
        case "${QS_BIN}" in
            */qs-rs|qs-rs|*/qs-rs/*) printf '%s' "${QS_BIN}"; return 0 ;;
        esac
    fi
    if [[ -x /opt/qs-rs/bin/qs ]]; then
        printf '%s' /opt/qs-rs/bin/qs
        return 0
    fi
    local found=""
    if found="$(command -v qs-rs 2>/dev/null)" && [[ -n "${found}" && -x "${found}" ]]; then
        printf '%s' "${found}"
        return 0
    fi
    return 1
}

run_qs_rs_check() {
    local qs_rs_bin="$1"
    local raw_out="" line product_errs=0
    printf 'lint-qml: running offline %s -p %s check\n' "${qs_rs_bin}" "${repo_root}"
    raw_out="$("${qs_rs_bin}" -p "${repo_root}" check 2>&1 || true)"
    while IFS= read -r line; do
        if [[ "${line}" =~ ^([^:[:space:]]+):([0-9]+):([0-9]+): ]]; then
            if [[ "${BASH_REMATCH[1]}" == scripts/dev/* ]]; then
                continue
            fi
            printf '%s\n' "${line}" >&2
            product_errs=$((product_errs + 1))
        elif [[ "${line}" == *"files checked"* ]]; then
            printf 'lint-qml: %s\n' "${line}"
        fi
    done <<< "${raw_out}"
    if (( product_errs > 0 )); then
        printf 'lint-qml: failed with %d product QML error(s)\n' "${product_errs}" >&2
        return 1
    fi
    printf 'lint-qml: passed (qs-rs offline check, 0 product errors)\n'
    return 0
}

if ${force_qs_check}; then
    qs_rs_bin="$(find_qs_rs)" || {
        printf 'error: qs-rs not found for --qs-check\n' >&2
        exit 127
    }
    run_qs_rs_check "${qs_rs_bin}"
    exit $?
fi

# shellcheck source=scripts/dev/files.sh
# shellcheck disable=SC1091
source "${script_dir}/files.sh"
mapfile -d '' -t qml_files < <(nyxuri_qml_files "${scope}")
if [[ ${#qml_files[@]} -eq 0 ]]; then
    printf 'lint-qml: no QML files in scope\n'
    exit 0
fi
if ! qmllint_bin=$(nyxuri_qt_tool qmllint "${QMLLINT:-}" 2>/dev/null); then
    if qs_rs_bin="$(find_qs_rs)"; then
        printf 'lint-qml: qmllint unavailable; falling back to qs-rs offline check\n'
        run_qs_rs_check "${qs_rs_bin}"
        exit $?
    fi
    nyxuri_qt_tool qmllint "${QMLLINT:-}" >/dev/null
    exit 127
fi
command -v qs >/dev/null 2>&1 || {
    printf 'error: Quickshell qs is required for QML tooling\n' >&2
    exit 127
}

read_ini_value() {
    local key=$1
    local value
    value=$(awk -F= -v wanted="${key}" '
        $1 == wanted {
            sub(/^[^=]*=/, "")
            if ($0 ~ /^".*"$/) {
                sub(/^"/, "")
                sub(/"$/, "")
            }
            print
            exit
        }
    ' "${qmlls_config}" 2>/dev/null || true)
    [[ -n "${value}" ]] || return 1
    printf '%s\n' "${value}"
}

tooling_config_valid() {
    [[ -e "${qmlls_config}" ]] || return 1
    [[ -f "${qmlls_config}" ]] || return 1
    local tooling_build_dir
    local import_paths
    tooling_build_dir=$(read_ini_value buildDir) || return 1
    import_paths=$(read_ini_value importPaths) || return 1
    [[ -n "${tooling_build_dir}" ]] || return 1
    [[ -d "${tooling_build_dir}" ]] || return 1
    [[ -f "${tooling_build_dir}/qs/qmldir" ]] || return 1
    [[ -n "${import_paths}" ]] || return 1
}

refresh_tooling() {
    local log_file
    local qs_status
    log_file=$(mktemp "${TMPDIR:-/tmp}/nyxuri-qmlls.XXXXXX.log")

    if [[ -L "${qmlls_config}" && ! -e "${qmlls_config}" ]]; then
        rm -f -- "${qmlls_config}"
    fi
    # Quickshell replaces this ignored placeholder with its tooling VFS link.
    touch "${qmlls_config}"

    set +e
    QT_QPA_PLATFORM="${NYXURI_QML_TOOLING_PLATFORM:-offscreen}" \
    QML2_IMPORT_PATH="${qml_build_dir}${QML2_IMPORT_PATH:+:${QML2_IMPORT_PATH}}" \
    QML_IMPORT_PATH="${qml_build_dir}${QML_IMPORT_PATH:+:${QML_IMPORT_PATH}}" \
        timeout --kill-after=2s --signal=TERM "${tooling_timeout}s" qs -p "${repo_root}" -n \
        >"${log_file}" 2>&1
    qs_status=$?
    set -e

    if ! tooling_config_valid; then
        printf 'error: Quickshell did not produce a valid %s\n' "${qmlls_config}" >&2
        printf 'Quickshell output:\n' >&2
        sed -n '1,60p' "${log_file}" >&2
        printf 'Full Quickshell log: %s\n' "${log_file}" >&2
        printf 'In a graphical session run: QML_IMPORT_PATH=%q qs -p %q\nThen rerun this script.\n' \
            "${qml_build_dir}${QML_IMPORT_PATH:+:${QML_IMPORT_PATH}}" "${repo_root}" >&2
        return 1
    fi

    if [[ ${qs_status} -ne 0 ]]; then
        printf 'lint-qml: qs exited %d after writing a valid tooling VFS\n' \
            "${qs_status}" >&2
    fi
    rm -f -- "${log_file}"
}

if ! tooling_config_valid; then
    printf 'lint-qml: creating or refreshing Quickshell tooling data\n'
    refresh_tooling
fi

tooling_build_dir=$(read_ini_value buildDir)
import_paths_raw=$(read_ini_value importPaths)
if [[ ! -d "${tooling_build_dir}" || ! -f "${tooling_build_dir}/qs/qmldir" ]]; then
    printf 'error: tooling VFS is stale: %s\n' "${tooling_build_dir}" >&2
    exit 1
fi

qml_import_args=(
    --bare
    --max-warnings -1
    -I "${repo_root}"
    -I "${tooling_build_dir}"
    -I "${qml_build_dir}"
    # The tooling VFS maps the qs.* pools but not the Quickshell plugin
    # itself; this path restores Quickshell type resolution (member checks
    # on files that also import qs.* remain a qmllint limitation — see the
    # 2026-10-25 mod+i incident note in shell/AGENTS.md §Quickshell ④).
    -I "${qmllint_bin%/bin*}/qml"
)
IFS=':' read -r -a import_paths <<< "${import_paths_raw}"
for path in "${import_paths[@]}"; do
    [[ -n "${path}" ]] && qml_import_args+=(-I "${path}")
done

printf 'lint-qml: checking %d first-party QML files\n' "${#qml_files[@]}"
"${qmllint_bin}" "${qml_import_args[@]}" "${qml_files[@]}"
printf 'lint-qml: passed\n'
