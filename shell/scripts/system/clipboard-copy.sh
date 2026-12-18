#!/usr/bin/env bash
# Publish clipboard payload without blocking caller pipes or tying wl-copy
# lifetime to the shell cgroup (Fork & Trim from references/iNiR/scripts/clipboard-copy.sh).
set -euo pipefail

entry_id=""
input_file=""
mime_type=""
plain_mode=0
skip_history=0

while (($# > 0)); do
    case "$1" in
        --id)
            entry_id="${2:-}"
            shift 2
            ;;
        --file)
            input_file="${2:-}"
            shift 2
            ;;
        --type)
            mime_type="${2:-}"
            shift 2
            ;;
        --plain)
            plain_mode=1
            shift
            ;;
        --skip-history)
            skip_history=1
            shift
            ;;
        *)
            shift
            ;;
    esac
done

wl_copy_bin="$(command -v wl-copy 2>/dev/null || true)"
[[ -n "$wl_copy_bin" ]] || { echo "wl-copy is not installed" >&2; exit 127; }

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
data_file="$(mktemp "$state_dir/copy.XXXXXX")"
stamp_tmp=""
trap 'rm -f -- "$data_file" "${data_file}.txt" ${stamp_tmp:+"$stamp_tmp"}' EXIT

cleanup_data_file() {
    rm -f -- "$data_file"
}

if [[ -n "$entry_id" ]]; then
    cliphist_bin="$(command -v cliphist 2>/dev/null || true)"
    [[ -n "$cliphist_bin" ]] || { cleanup_data_file; echo "cliphist is not installed" >&2; exit 127; }
    if ! "$cliphist_bin" decode "$entry_id" > "$data_file"; then
        cleanup_data_file
        exit 1
    fi
elif [[ -n "$input_file" ]]; then
    if [[ ! -r "$input_file" ]]; then
        cleanup_data_file
        exit 1
    fi
    cat -- "$input_file" > "$data_file"
else
    cat > "$data_file"
fi

if [[ ! -s "$data_file" ]]; then
    cleanup_data_file
    exit 1
fi

if [[ "$plain_mode" -eq 1 ]]; then
    mime_type="text/plain;charset=utf-8"
    first_bytes="$(head -c 256 "$data_file" | tr -d '\r\n')"
    if [[ "$first_bytes" == '<meta http-equiv="content-type" content="text/html'* ]] || grep -qF '<!--StartFragment-->' "$data_file" 2>/dev/null; then
        cleaned_file="${data_file}.txt"
        sed -e 's/<!--StartFragment-->/\n/g' -e 's/<!--EndFragment-->/\n/g' \
            -e 's/<br[[:space:]]*\/?>/\n/gi' -e 's/<\/p>/\n/gi' -e 's/<\/div>/\n/gi' \
            -e 's/<[^>]*>//g' \
            -e 's/&nbsp;/ /g' -e 's/&amp;/\&/g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&quot;/"/g' -e "s/&#39;/'/g" \
            "$data_file" > "$cleaned_file" || true
        if [[ -s "$cleaned_file" ]]; then
            mv -f "$cleaned_file" "$data_file"
        else
            rm -f -- "$cleaned_file"
        fi
    fi
elif [[ -z "$mime_type" ]] && command -v file >/dev/null 2>&1; then
    detected="$(file --brief --mime-type "$data_file" 2>/dev/null || true)"
    case "$detected" in
        image/*)
            mime_type="$detected"
            ;;
    esac
fi

type_args=()
if [[ -n "$mime_type" ]]; then
    type_args=(--type "$mime_type")
fi

if [[ "$skip_history" -eq 1 ]]; then
    raw_hash="$(sha256sum "$data_file" | awk '{print $1}')"
    norm_hash="$(sed -z 's/[\r\n]*$//' "$data_file" | sha256sum | awk '{print $1}')"
    ttl="${NYXURI_CLIPBOARD_SKIP_TTL:-3}"
    [[ "$ttl" =~ ^-?[0-9]+$ ]] || ttl=3
    expiry=$(( $(date +%s) + ttl ))
    stamp_tmp="$(mktemp "$state_dir/skip-store.XXXXXX")"
    printf '%s %s %s\n' "$raw_hash" "$norm_hash" "$expiry" > "$stamp_tmp"
    mv -f "$stamp_tmp" "$state_dir/skip-store.stamp"
fi

has_usable_systemd_user_manager() {
    [[ -S "${XDG_RUNTIME_DIR:-}/systemd/private" ]] &&
        command -v systemctl >/dev/null 2>&1 &&
        command -v timeout >/dev/null 2>&1 &&
        timeout 2s systemctl --user show-environment >/dev/null 2>&1
}

# Let systemd-run own wl-copy --foreground so shell restarts never drop ownership.
if has_usable_systemd_user_manager && command -v systemd-run >/dev/null 2>&1; then
    unit="nyxuri-clipboard-owner-${BASHPID:-$$}-$(date +%s%N)"
    if systemd-run --user --quiet --unit="$unit" --collect --service-type=exec \
        --property="StandardInput=file:$data_file" \
        "$wl_copy_bin" --foreground "${type_args[@]}"; then
        cleanup_data_file
        exit 0
    fi
fi

# Non-systemd fallback: redirect stdout/stderr to /dev/null so wl-copy's
# background selection daemon never holds caller pipes open.
"$wl_copy_bin" "${type_args[@]}" < "$data_file" >/dev/null 2>&1
cleanup_data_file
