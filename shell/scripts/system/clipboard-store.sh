#!/usr/bin/env bash
# Lightweight clipboard watcher store filter for Nyxuri Shell.
# Skips password-manager offers, strips browser CF_HTML / meta wrappers,
# skips empty/whitespace text, and passes -max-items to cliphist store.
set -euo pipefail

kind="text"
max_items="50"

while (($# > 0)); do
    case "$1" in
        --kind)
            kind="${2:-text}"
            shift 2
            ;;
        --max-items)
            max_items="${2:-50}"
            shift 2
            ;;
        *)
            shift
            ;;
    esac
done

if [[ ! "$max_items" =~ ^[0-9]+$ ]] || [[ "$max_items" -lt 1 ]]; then
    max_items="50"
fi

case "${CLIPBOARD_STATE:-}" in
    sensitive|Sensitive|SENSITIVE)
        cat > /dev/null
        exit 0
        ;;
esac

if command -v wl-paste >/dev/null 2>&1; then
    if timeout 1s wl-paste --list-types 2>/dev/null | grep -qx 'x-kde-passwordManagerHint'; then
        cat > /dev/null
        exit 0
    fi
fi

cliphist_bin="$(command -v cliphist 2>/dev/null || true)"
[[ -n "$cliphist_bin" ]] || exit 0

if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then
    state_dir="$XDG_RUNTIME_DIR/nyxuri-clipboard"
else
    state_dir="${TMPDIR:-/tmp}/nyxuri-clipboard-$(id -u)"
fi
mkdir -p -m 700 -- "$state_dir" || exit 1
if [[ -L "$state_dir" || ! -d "$state_dir" || "$(stat -c%u -- "$state_dir" 2>/dev/null || echo x)" != "$(id -u)" ]]; then
    echo "unsafe clipboard runtime directory: $state_dir" >&2
    exit 1
fi
chmod 700 -- "$state_dir" 2>/dev/null || true
tmp_file="$(mktemp "$state_dir/store.XXXXXX")"
trap 'rm -f -- "$tmp_file" "${tmp_file}.clean" "${tmp_file}.txt"' EXIT

cat > "$tmp_file"
[[ -s "$tmp_file" ]] || exit 0

# Hard 10 MiB per-item cap to prevent oversized images/logs from bloating cliphist/db
max_bytes="${NYXURI_CLIPBOARD_MAX_BYTES:-10485760}"
if [[ ! "$max_bytes" =~ ^[0-9]+$ ]]; then
    max_bytes="10485760"
fi
file_size="$(stat -c%s "$tmp_file" 2>/dev/null || wc -c < "$tmp_file")"
if [[ "$file_size" -gt "$max_bytes" ]]; then
    exit 0
fi

should_skip_self_copy() {
    local stamp_file="$state_dir/skip-store.stamp"
    [[ -f "$stamp_file" ]] || return 1
    local stamp_raw="" stamp_norm="" stamp_exp=""
    if ! read -r stamp_raw stamp_norm stamp_exp < "$stamp_file"; then
        rm -f -- "$stamp_file"
        return 1
    fi
    local now_epoch
    now_epoch="$(date +%s)"
    if [[ ! "$stamp_exp" =~ ^-?[0-9]+$ ]] || [[ "$now_epoch" -gt "$stamp_exp" ]]; then
        rm -f -- "$stamp_file"
        return 1
    fi
    local file_raw file_norm
    file_raw="$(sha256sum "$tmp_file" | awk '{print $1}')"
    if [[ "$file_raw" == "$stamp_raw" ]]; then
        rm -f -- "$stamp_file"
        return 0
    fi
    file_norm="$(sed -z 's/[\r\n]*$//' "$tmp_file" | sha256sum | awk '{print $1}')"
    if [[ "$file_norm" == "$stamp_norm" ]]; then
        rm -f -- "$stamp_file"
        return 0
    fi
    return 1
}

if [[ "$kind" == "image" ]]; then
    if should_skip_self_copy; then
        exit 0
    fi
    "$cliphist_bin" -max-items "$max_items" store < "$tmp_file"
    exit 0
fi

# Strip UTF-16 BOM / NUL padding if Chromium or Electron emits UTF-16 text
if [[ "$(LC_ALL=C tr -dc '\000' < "$tmp_file" | wc -c)" -gt 0 ]]; then
    tr -d '\000' < "$tmp_file" > "${tmp_file}.clean" && mv -f "${tmp_file}.clean" "$tmp_file"
fi

# Skip whitespace-only text
if ! grep -q '[^[:space:]]' "$tmp_file" 2>/dev/null; then
    exit 0
fi

# Unwrap browser CF_HTML / Firefox text/html wrapper (keeps normal HTML/code untouched)
first_bytes="$(head -c 256 "$tmp_file" | tr -d '\r\n')"
if [[ "$first_bytes" == '<meta http-equiv="content-type" content="text/html'* ]] || grep -qF '<!--StartFragment-->' "$tmp_file" 2>/dev/null; then
    cleaned_file="${tmp_file}.txt"
    sed -e 's/<!--StartFragment-->/\n/g' -e 's/<!--EndFragment-->/\n/g' \
        -e 's/<br[[:space:]]*\/?>/\n/gi' -e 's/<\/p>/\n/gi' -e 's/<\/div>/\n/gi' \
        -e 's/<[^>]*>//g' \
        -e 's/&nbsp;/ /g' -e 's/&amp;/\&/g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&quot;/"/g' -e "s/&#39;/'/g" \
        "$tmp_file" | sed '/^[[:space:]]*$/d' > "$cleaned_file" || true
    if [[ -s "$cleaned_file" ]] && grep -q '[^[:space:]]' "$cleaned_file" 2>/dev/null; then
        mv -f "$cleaned_file" "$tmp_file"
    else
        rm -f -- "$cleaned_file"
    fi
fi

if should_skip_self_copy; then
    exit 0
fi

"$cliphist_bin" -max-items "$max_items" store < "$tmp_file"
