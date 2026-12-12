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

state_dir="${XDG_RUNTIME_DIR:-/tmp}/nyxuri-clipboard"
mkdir -p "$state_dir"
tmp_file="$(mktemp "$state_dir/store.XXXXXX")"
trap 'rm -f -- "$tmp_file"' EXIT

cat > "$tmp_file"
[[ -s "$tmp_file" ]] || exit 0

# Hard 10 MiB per-item cap to prevent oversized images/logs from bloating cliphist/db
max_bytes="${NYXURI_CLIPBOARD_MAX_BYTES:-10485760}"
file_size="$(stat -c%s "$tmp_file" 2>/dev/null || wc -c < "$tmp_file")"
if [[ "$file_size" -gt "$max_bytes" ]]; then
    exit 0
fi

if [[ "$kind" == "image" ]]; then
    "$cliphist_bin" -max-items "$max_items" store < "$tmp_file"
    exit 0
fi

# Strip UTF-16 BOM / NUL padding if Chromium or Electron emits UTF-16 text
if grep -qUa $'\x00' "$tmp_file" 2>/dev/null; then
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

"$cliphist_bin" -max-items "$max_items" store < "$tmp_file"
