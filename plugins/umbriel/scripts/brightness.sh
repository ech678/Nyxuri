#!/usr/bin/env bash
# Standalone wrapper delegating to nyxuri/scripts/compositor-brightness.sh.
set -uo pipefail
script_dir="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
for candidate in \
    "$HOME/.config/nyxuri/scripts/compositor-brightness.sh" \
    "${script_dir}/../../../nyxuri/scripts/compositor-brightness.sh" \
    "/usr/share/nyxuri/nyxuri/scripts/compositor-brightness.sh"; do
    if [ -r "$candidate" ]; then
        exec bash "$candidate" umbriel "$@"
    fi
done
printf 'error: compositor-brightness.sh not found\n' >&2
exit 1
