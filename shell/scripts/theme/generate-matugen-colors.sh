#!/usr/bin/env bash
# Palette generation: matugen is a pure color-extraction slot (P4 contract).
# One run emits every mode as JSON; this script assembles the two contract
# files and does no template rendering — application templates are rendered
# by the in-shell TemplateService from the written palettes.
#
# issue #172: every matugen call passes a generated minimal --config so the
# user's ~/.config/matugen/config.toml (templates/hooks) can never run here.
#
# Outputs (under $generated_home/nyxuri/):
#   colors.json         50-key snake_case M3 palette for the active mode
#                       (the shell's hot-load contract, byte-compatible with
#                       the retired internal Tera template)
#   palette-modes.json  dark+light palettes plus source color; input for the
#                       Noctalia palette mirror and template rendering
#
# Status protocol on stdout (schemaVersion 1): core-ready | core-error.
set -euo pipefail

script_dir=${BASH_SOURCE[0]%/*}
[[ "$script_dir" != "${BASH_SOURCE[0]}" ]] || script_dir=.
mode=dark
scheme="scheme-tonal-spot"
image_path=""
source_color=""
dry_run=false
no_previews=false
from_modes=false
# assets shipped with @NYXURI_SHELL_GENERATED_HOME@-style placeholders once; since the
# Tera render path retired there is nothing to substitute — the shell always
# passes the real directory and the fallback keeps manual CLI use working.
generated_home="${NYXURI_SHELL_GENERATED_HOME:-}"

usage() {
    printf 'Usage: %s (--image PATH | --color HEX) [--mode dark|light] [--scheme SCHEME] [--generated-home DIR] [--from-modes] [--dry-run] [--no-previews]\n' "$0" >&2
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --image)
            [[ $# -ge 2 ]] || { usage; exit 2; }
            image_path=$2
            shift 2
            ;;
        --color)
            [[ $# -ge 2 ]] || { usage; exit 2; }
            source_color=$2
            shift 2
            ;;
        --mode)
            [[ $# -ge 2 ]] || { usage; exit 2; }
            mode=$2
            shift 2
            ;;
        --scheme)
            [[ $# -ge 2 ]] || { usage; exit 2; }
            scheme=$2
            shift 2
            ;;
        --generated-home)
            [[ $# -ge 2 ]] || { usage; exit 2; }
            generated_home=$2
            shift 2
            ;;
        --dry-run)
            dry_run=true
            shift
            ;;
        --no-previews)
            no_previews=true
            shift
            ;;
        --from-modes)
            from_modes=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            usage
            exit 2
            ;;
    esac
done

if [[ -n "$image_path" && -n "$source_color" ]] \
    || [[ -z "$image_path" && -z "$source_color" ]]; then
    usage
    exit 2
fi
if [[ "$mode" != dark && "$mode" != light ]]; then
    usage
    exit 2
fi
if [[ -z "$generated_home" ]]; then
    printf 'generated home is required (--generated-home or NYXURI_SHELL_GENERATED_HOME)\n' >&2
    exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
    printf 'jq is required to assemble palettes but was not found in PATH\n' >&2
    exit 1
fi

event() {
    if [[ -z "${2:-}" ]]; then
        printf '{"schemaVersion":1,"event":"%s","error":""}\n' "$1"
        return 0
    fi
    jq -nc --arg event "$1" --arg error "$2" '{schemaVersion: 1, event: $event, error: ($error | gsub("\u001b\\[[0-9;]*[A-Za-z]"; ""))}'
}

source_signature() {
    if [[ -n "$image_path" ]]; then
        local stat_sig
        stat_sig=$(stat -c '%s|%Y|%Z' -- "$image_path" 2>/dev/null || true)
        printf 'image|%s|%s' "$image_path" "$stat_sig"
    else
        printf 'color|%s' "$source_color"
    fi
}

spawn_previews() {
    [[ "$no_previews" != true ]] || return 0
    NYXURI_SHELL_GENERATED_HOME="$generated_home" \
        bash "$script_dir/generate-matugen-previews.sh" \
        ${image_path:+--image "$image_path"} ${source_color:+--color "$source_color"} \
        --mode "$mode" >/dev/null 2>&1 & disown
}

if [[ "$from_modes" == true ]]; then
    target_dir="$generated_home/nyxuri"
    modes_path="$target_dir/palette-modes.json"
    source_file="$target_dir/.palette-source"
    [[ -s "$modes_path" && -f "$source_file" ]] || exit 3
    stored_source=""
    IFS= read -r -d '' stored_source < "$source_file" 2>/dev/null || true
    [[ "$stored_source" == "$(source_signature)" ]] || exit 3
    modes_valid='
        .schemaVersion == 1 and .scheme == $scheme and
        (.dark | type == "object" and (keys | length) == 50) and
        (.light | type == "object" and (keys | length) == 50) and
        (.[$mode] | type == "object")'
    if [[ "$dry_run" == true ]]; then
        jq -e --arg mode "$mode" --arg scheme "$scheme" "$modes_valid" "$modes_path" >/dev/null 2>&1 || exit 3
        event core-ready
        exit 0
    fi
    mkdir -p -- "$target_dir"
    colors_tmp=$(mktemp "$target_dir/.colors.XXXXXX")
    modes_tmp=$(mktemp "$target_dir/.palette-modes.XXXXXX")
    cleanup_staged() {
        [[ -z "$colors_tmp" ]] || rm -f -- "$colors_tmp"
        [[ -z "$modes_tmp" ]] || rm -f -- "$modes_tmp"
    }
    trap cleanup_staged EXIT
    trap 'exit 130' INT
    trap 'exit 143' HUP TERM
    jq -e -S --arg mode "$mode" --arg scheme "$scheme" "if (${modes_valid}) then .[\$mode] else error(\"invalid palette modes\") end" "$modes_path" > "$colors_tmp" 2>/dev/null || exit 3
    jq -S --arg mode "$mode" '.mode = $mode' "$modes_path" > "$modes_tmp" 2>/dev/null || exit 3
    if cmp -s -- "$colors_tmp" "$target_dir/colors.json"; then
        rm -f -- "$colors_tmp"
    else
        mv -f -- "$colors_tmp" "$target_dir/colors.json"
    fi
    colors_tmp=""
    if cmp -s -- "$modes_tmp" "$modes_path"; then
        rm -f -- "$modes_tmp"
    else
        mv -f -- "$modes_tmp" "$target_dir/palette-modes.json"
    fi
    modes_tmp=""
    trap - EXIT
    event core-ready
    event finished
    exit 0
fi

target_dir="$generated_home/nyxuri"
cache_dir="$target_dir/palette-cache"
cache_key=$(printf '%s\n%s\n' "$scheme" "$(source_signature)" | sha256sum | cut -d' ' -f1)
cache_path="$cache_dir/$cache_key.json"
cache_hit=false
if [[ -s "$cache_path" ]] && jq -e --arg scheme "$scheme" '
        .schemaVersion == 1 and .scheme == $scheme and
        (.dark | type == "object" and (keys | length) == 50) and
        (.light | type == "object" and (keys | length) == 50)' \
        "$cache_path" >/dev/null 2>&1; then
    cache_hit=true
fi

if [[ "$cache_hit" == true ]]; then
    if [[ "$dry_run" == true ]]; then
        event cache-hit
        event core-ready
        exit 0
    fi
    mkdir -p -- "$target_dir"
    colors_tmp=$(mktemp "$target_dir/.colors.XXXXXX")
    modes_tmp=$(mktemp "$target_dir/.palette-modes.XXXXXX")
    source_sig_tmp=""
    cleanup_staged() {
        [[ -z "$colors_tmp" ]] || rm -f -- "$colors_tmp"
        [[ -z "$modes_tmp" ]] || rm -f -- "$modes_tmp"
        [[ -z "$source_sig_tmp" ]] || rm -f -- "$source_sig_tmp"
    }
    trap cleanup_staged EXIT
    trap 'exit 130' INT
    trap 'exit 143' HUP TERM
    if jq -S --arg mode "$mode" '.[$mode]' "$cache_path" > "$colors_tmp" 2>/dev/null \
        && jq -S --arg mode "$mode" '.mode = $mode' "$cache_path" > "$modes_tmp" 2>/dev/null; then
        if cmp -s -- "$colors_tmp" "$target_dir/colors.json"; then
            rm -f -- "$colors_tmp"
        else
            mv -f -- "$colors_tmp" "$target_dir/colors.json"
        fi
        colors_tmp=""
        if cmp -s -- "$modes_tmp" "$target_dir/palette-modes.json"; then
            rm -f -- "$modes_tmp"
        else
            mv -f -- "$modes_tmp" "$target_dir/palette-modes.json"
        fi
        modes_tmp=""
        stored_source=""
        if [[ -f "$target_dir/.palette-source" ]]; then
            IFS= read -r -d '' stored_source < "$target_dir/.palette-source" 2>/dev/null || true
        fi
        current_source=$(source_signature)
        if [[ "$stored_source" != "$current_source" ]]; then
            source_sig_tmp=$(mktemp "$target_dir/.palette-source.XXXXXX")
            printf '%s' "$current_source" > "$source_sig_tmp"
            mv -f -- "$source_sig_tmp" "$target_dir/.palette-source"
            source_sig_tmp=""
        fi
        trap - EXIT
        touch -- "$cache_path" 2>/dev/null || true
        event cache-hit
        event core-ready
        spawn_previews
        event finished
        exit 0
    fi
    rm -f -- "$cache_path" "$colors_tmp" "$modes_tmp"
    colors_tmp=""
    modes_tmp=""
    trap - EXIT
fi

if ! command -v matugen >/dev/null 2>&1; then
    printf 'matugen is required for palette extraction but was not found in PATH\n' >&2
    exit 1
fi

runtime_dir=$(mktemp -d "${TMPDIR:-/tmp}/nyxuri-matugen.XXXXXX")
cleanup() { rm -rf -- "$runtime_dir"; }
matugen_config="$runtime_dir/isolation.toml"
printf '[config]\nversion_check = false\n\n[templates]\n' > "$matugen_config"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' HUP TERM

common_args=(--mode "$mode" --type "$scheme" --json hex -q)
# matugen runs the user's post-hooks (Kvantum, compositor reload) after writing
# the palette, and those scripts log to stdout. `-q` only silences matugen's own
# logging, so the hook output lands after the JSON and breaks the parse. Run
# through a subshell whose stdout is the palette file and redirect the hooks to
# the log by way of a pipe that strips the JSON payload.
if [[ -n "$image_path" ]]; then
    matugen --config "$matugen_config" --source-color-index 0 image "$image_path" "${common_args[@]}" \
        > "$runtime_dir/raw.json" 2> "$runtime_dir/log" || matugen_status=$?
else
    matugen --config "$matugen_config" color hex "$source_color" "${common_args[@]}" \
        > "$runtime_dir/raw.json" 2> "$runtime_dir/log" || matugen_status=$?
fi

if [[ ${matugen_status:-0} -ne 0 ]]; then
    printf 'matugen exited with status %s\n' "$matugen_status" >&2
    tail -c 2000 -- "$runtime_dir/log" >&2 || true
    exit 1
fi

# Keep only the leading JSON object. matugen emits the palette first and hook
# chatter after it, so the payload ends at the first line that is exactly `}`
# at column 0.
awk 'BEGIN { done = 0 } !done { print } /^\}$/ { done = 1 }' "$runtime_dir/raw.json" \
    > "$runtime_dir/palette.json"

if ! jq -e '.colors | (type == "object") and ((keys | length) == 50) and (has("source_color"))' \
    "$runtime_dir/palette.json" >/dev/null 2>&1; then
    printf 'matugen returned an unexpected palette shape\n' >&2
    tail -c 2000 -- "$runtime_dir/log" >&2 || true
    exit 1
fi

assemble() {
    jq -S '.colors | with_entries(.value = .value.default.color)' "$runtime_dir/palette.json"
}

assemble_modes() {
    jq -S --arg mode "$mode" --arg scheme "$scheme" '
        {schemaVersion: 1,
         mode: $mode,
         scheme: $scheme,
         source_color: .colors.source_color.default.color,
         dark: (.colors | with_entries(.value = .value.dark.color)),
         light: (.colors | with_entries(.value = .value.light.color))}' \
        "$runtime_dir/palette.json"
}

if [[ "$dry_run" == true ]]; then
    event core-ready
    exit 0
fi

mkdir -p -- "$target_dir"
colors_tmp=$(mktemp "$target_dir/.colors.XXXXXX")
modes_tmp=$(mktemp "$target_dir/.palette-modes.XXXXXX")
source_sig_tmp=""
cleanup_staged() {
    [[ -z "$colors_tmp" ]] || rm -f -- "$colors_tmp"
    [[ -z "$modes_tmp" ]] || rm -f -- "$modes_tmp"
    [[ -z "$source_sig_tmp" ]] || rm -f -- "$source_sig_tmp"
}
trap cleanup_staged EXIT
if ! assemble > "$colors_tmp" 2>"$runtime_dir/assemble.log"; then
    rm -f -- "$colors_tmp"
    event core-error "$(tail -c 2000 "$runtime_dir/assemble.log" 2>/dev/null || echo "palette assembly failed")"
    exit 1
fi
if ! assemble_modes > "$modes_tmp" 2>>"$runtime_dir/assemble.log"; then
    rm -f -- "$colors_tmp" "$modes_tmp"
    event core-error "$(tail -c 2000 "$runtime_dir/assemble.log" 2>/dev/null || echo "palette assembly failed")"
    exit 1
fi
mv -f -- "$colors_tmp" "$target_dir/colors.json"
colors_tmp=""
mv -f -- "$modes_tmp" "$target_dir/palette-modes.json"
modes_tmp=""
cache_tmp=""
cleanup_staged() {
    [[ -z "$colors_tmp" ]] || rm -f -- "$colors_tmp"
    [[ -z "$modes_tmp" ]] || rm -f -- "$modes_tmp"
    [[ -z "$source_sig_tmp" ]] || rm -f -- "$source_sig_tmp"
    [[ -z "$cache_tmp" ]] || rm -f -- "$cache_tmp"
}
trap cleanup_staged EXIT
mkdir -p -- "$cache_dir"
cache_tmp=$(mktemp "$target_dir/.palette-cache.XXXXXX")
if cp -- "$target_dir/palette-modes.json" "$cache_tmp" 2>/dev/null && mv -f -- "$cache_tmp" "$cache_path" 2>/dev/null; then
    cache_tmp=""
    ls -1t -- "$cache_dir"/*.json 2>/dev/null | tail -n +33 | xargs -r rm -f -- 2>/dev/null || true
else
    rm -f -- "$cache_tmp" "$cache_path" 2>/dev/null || true
    cache_tmp=""
fi
source_sig_tmp=$(mktemp "$target_dir/.palette-source.XXXXXX")
printf '%s' "$(source_signature)" > "$source_sig_tmp"
mv -f -- "$source_sig_tmp" "$target_dir/.palette-source"
source_sig_tmp=""
trap - EXIT
event core-ready

spawn_previews

event finished
