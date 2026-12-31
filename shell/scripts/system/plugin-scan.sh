#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

config_root="${1:-}"
firstparty_root="${2:-}"
thirdparty_root="${3:-}"
i18n_pattern="${4:-*/i18n/*.toml}"

command -v python3 >/dev/null 2>&1 || { echo 'python3 is required for the plugin scan' >&2; exit 1; }

script_path="${BASH_SOURCE[0]}"
script_dir="."
case "$script_path" in
    */*) script_dir="${script_path%/*}" ;;
esac

exec python3 -S "$script_dir/plugin-scan.py" "$config_root" "$firstparty_root" "$thirdparty_root" "$i18n_pattern"
