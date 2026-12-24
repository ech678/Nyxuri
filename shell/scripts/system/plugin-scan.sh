set -uo pipefail
export LC_ALL=C

config_root="${1:-}"
firstparty_root="${2:-}"
thirdparty_root="${3:-}"
i18n_pattern="${4:-*/i18n/*.toml}"

command -v find >/dev/null 2>&1 || { echo 'find is required for the plugin scan' >&2; exit 1; }
command -v od >/dev/null 2>&1 || { echo 'od is required for the plugin scan' >&2; exit 1; }

work=$(mktemp -d "${TMPDIR:-/tmp}/nyxuri-plugin-scan.XXXXXX") || exit 1
cleanup() { rm -rf -- "$work"; }
trap cleanup EXIT

hex_str() {
    local s="$1" out="" i c hex
    if [[ -z "$s" ]]; then printf '%s' "-"; return 0; fi
    if [[ ! "$s" =~ ^[!-~]+$ ]]; then
        out=$(printf '%s' "$s" | od -An -v -tx1 | tr -d ' \n') || return 1
        printf '%s' "${out:--}"
        return 0
    fi
    for ((i = 0; i < ${#s}; i++)); do
        c="${s:i:1}"
        printf -v hex '%02x' "'$c"
        out+="$hex"
    done
    printf '%s' "$out"
}

hex_file() {
    local out
    out=$(od -An -v -tx1 -- "$1" | tr -d ' \n') || return 1
    printf '%s' "${out:--}"
}

hex_bytes() {
    local out
    out=$(od -An -v -tx1 | tr -d ' \n') || return 1
    printf '%s' "${out:--}"
}

emit_hex() {
    printf '@@NYXURI-SCAN@@ 1 %s %s %s %s %s\n' "$1" "$2" "$3" "$4" "$5"
}

revision_of() {
    local dir="$1" manifest="$2"
    {
        printf '%s\0' "${dir##*/}"
        stat -c '%s %Y %n' -- "$manifest" 2>/dev/null || true
        find "$dir" \( -name '.git' -o -name '.github' -o -name '__pycache__' \) -prune -o -type f \( -name '*.qml' -o -name '*.js' -o -name qmldir \) -printf '%P %s %T@\n'
    } | sort | sha256sum | cut -d' ' -f1
}

scan_config_root() {
    local root="$1"
    [[ -n "$root" && -d "$root" ]] || return 0
    local root_hex body manifests=() manifest dir_hex
    root_hex=$(hex_str "$root") || return 1
    body=$(find "$root" -mindepth 1 -maxdepth 1 -type d ! -name '__pycache__' ! -name '.git' ! -name '.github' -print0 | hex_bytes) || return 1
    emit_hex configroot dirs "$root_hex" '-' "$body" || return 1
    find "$root" -mindepth 2 -maxdepth 2 -type f -name manifest.toml ! -path '*/__pycache__/*' ! -path '*/.git/*' ! -path '*/.github/*' -print0 | sort -z > "$work/config-manifests" || return 1
    mapfile -d '' -t manifests < "$work/config-manifests" || return 1
    for manifest in "${manifests[@]}"; do
        [[ -n "$manifest" ]] || continue
        dir_hex=$(hex_str "${manifest%/manifest.toml}") || return 1
        body=$(hex_file "$manifest") || return 1
        emit_hex configroot manifest "$dir_hex" '-' "$body" || return 1
    done
}

scan_manifest_root() {
    local role="$1" root="$2" with_sources="$3"
    [[ -n "$root" && -d "$root" ]] || return 0
    local manifests=() manifest dir dir_hex body inv i18ns=() file pdir lang
    find "$root" -mindepth 2 -maxdepth 2 -type f -name manifest.toml ! -path '*/__pycache__/*' ! -path '*/.git/*' ! -path '*/.github/*' -print0 | sort -z > "$work/$role-manifests" || return 1
    mapfile -d '' -t manifests < "$work/$role-manifests" || return 1
    for manifest in "${manifests[@]}"; do
        [[ -n "$manifest" ]] || continue
        dir="${manifest%/manifest.toml}"
        dir_hex=$(hex_str "$dir") || return 1
        body=$(hex_file "$manifest") || return 1
        emit_hex "$role" manifest "$dir_hex" '-' "$body" || return 1
        inv=$(find "$dir" -mindepth 1 \( -name '.git' -o -name '.github' -o -name '__pycache__' \) -prune -o -printf '%y %P\0' | hex_bytes) || return 1
        emit_hex "$role" files "$dir_hex" '-' "$inv" || return 1
        if [[ "$role" == "firstparty" ]]; then
            rev=$(revision_of "$dir" "$manifest") || return 1
            emit_hex "$role" revision "$dir_hex" '-' "$(hex_str "$rev")" || return 1
        fi
    done
    find "$root" -mindepth 3 -maxdepth 3 -type f -path "$i18n_pattern" ! -path '*/__pycache__/*' ! -path '*/.git/*' ! -path '*/.github/*' -print0 | sort -z > "$work/$role-i18n" || return 1
    mapfile -d '' -t i18ns < "$work/$role-i18n" || return 1
    for file in "${i18ns[@]}"; do
        [[ -n "$file" ]] || continue
        pdir="${file%/i18n/*}"
        lang="${file##*/}"
        lang="${lang%.toml}"
        dir_hex=$(hex_str "$pdir") || return 1
        body=$(hex_str "$lang") || return 1
        inv=$(hex_file "$file") || return 1
        emit_hex "$role" i18n "$dir_hex" "$body" "$inv" || return 1
    done
    [[ "$with_sources" = "1" ]] || return 0
    local srcs=() src rel size total max_file=2097152 max_total=8388608
    for manifest in "${manifests[@]}"; do
        [[ -n "$manifest" ]] || continue
        dir="${manifest%/manifest.toml}"
        dir_hex=$(hex_str "$dir") || return 1
        find "$dir" \( -name '.git' -o -name '.github' -o -name '__pycache__' \) -prune -o -type f \( -name '*.qml' -o -name '*.js' \) -print0 | sort -z > "$work/$role-sources" || return 1
        mapfile -d '' -t srcs < "$work/$role-sources" || return 1
        total=0
        for src in "${srcs[@]}"; do
            [[ -n "$src" ]] || continue
            size=$(wc -c < "$src" | tr -d ' ') || return 1
            total=$((total + size))
            if (( size > max_file || total > max_total )); then
                emit_hex "$role" limit "$dir_hex" '-' '-' || return 1
                break
            fi
            rel="${src#"$dir"/}"
            body=$(hex_str "$rel") || return 1
            inv=$(hex_file "$src") || return 1
            emit_hex "$role" source "$dir_hex" "$body" "$inv" || return 1
        done
    done
}

scan_config_root "$config_root" || exit $?
scan_manifest_root firstparty "$firstparty_root" 0 || exit $?
scan_manifest_root thirdparty "$thirdparty_root" 1 || exit $?
