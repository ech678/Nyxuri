#!/usr/bin/env bash
# Authorize user-writable BrowserThemeColor managed policies for Chromium browsers.
set -euo pipefail

target_uid="${PKEXEC_UID:-$(id -u)}"
target_user="$(id -nu -- "$target_uid")"
target_group="$(id -ng -- "$target_uid")"

primary_color="${1:-#b8c6ed}"
if [[ ! "$primary_color" =~ ^#[0-9A-Fa-f]{6}$ ]]; then
    primary_color="#b8c6ed"
fi

policy_dirs=(
    /etc/opt/chrome/policies/managed
    /etc/opt/edge/policies/managed
    /etc/brave/policies/managed
    /etc/chromium/policies/managed
)

for dir in "${policy_dirs[@]}"; do
    mkdir -p -- "$dir"
    printf '{\n  "BrowserThemeColor": "%s"\n}\n' "$primary_color" > "$dir/nyxuri-theme.json"
    chown -- "$target_user:$target_group" "$dir/nyxuri-theme.json"
done
