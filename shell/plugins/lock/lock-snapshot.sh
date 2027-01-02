#!/usr/bin/env bash
set -euo pipefail

output=${1:?missing output name}
script_dir=$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# Main process owns the lease through stdin. Keep the local image alive until
# unlock/cancellation releases it; EOF also releases it if the parent exits.
umask 077
snapshot_dir=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/nyxuri-snapshot.XXXXXX")
trap 'rm -rf -- "$snapshot_dir"' EXIT
trap 'exit 1' HUP INT TERM
export NYXURI_SNAPSHOT_OUTPUT="$output"
export NYXURI_SNAPSHOT_PATH="$snapshot_dir/frame.bmp"
qs_bin=""
if [[ -n "${QS_BIN:-}" && -x "${QS_BIN}" ]]; then
    qs_bin="${QS_BIN}"
elif [[ -x /opt/qs-rs/bin/qs ]]; then
    qs_bin=/opt/qs-rs/bin/qs
elif command -v qs-rs >/dev/null 2>&1; then
    qs_bin="$(command -v qs-rs)"
elif command -v qs >/dev/null 2>&1; then
    qs_bin="$(command -v qs)"
else
    qs_bin=quickshell
fi
timeout --kill-after=0.2s 1.5s "$qs_bin" --path "$script_dir/LockSnapshot.qml" >/dev/null
[[ -s "$NYXURI_SNAPSHOT_PATH" ]]
printf '%s\n' "$NYXURI_SNAPSHOT_PATH"
IFS= read -r _release || true
