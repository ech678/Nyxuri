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

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mode=dark
scheme="scheme-tonal-spot"
image_path=""
source_color=""
dry_run=false
no_previews=false
# assets shipped with @NYXURI_SHELL_GENERATED_HOME@-style placeholders once; since the
# Tera render path retired there is nothing to substitute — the shell always
# passes the real directory and the fallback keeps manual CLI use working.
generated_home="${NYXURI_SHELL_GENERATED_HOME:-}"

usage() {
    printf 'Usage: %s (--image PATH | --color HEX) [--mode dark|light] [--scheme SCHEME] [--generated-home DIR] [--dry-run] [--no-previews]\n' "$0" >&2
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
if ! command -v matugen >/dev/null 2>&1; then
    printf 'matugen is required for palette extraction but was not found in PATH\n' >&2
    exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
    printf 'jq is required to assemble palettes but was not found in PATH\n' >&2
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

event() {
    jq -nc --arg event "$1" --arg error "${2:-}" '{schemaVersion: 1, event: $event, error: ($error | gsub("\u001b\\[[0-9;]*[A-Za-z]"; ""))}'
}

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

target_dir="$generated_home/nyxuri"
mkdir -p -- "$target_dir"
colors_tmp=$(mktemp "$target_dir/.colors.XXXXXX")
modes_tmp=$(mktemp "$target_dir/.palette-modes.XXXXXX")
cleanup_staged() {
    [[ -z "$colors_tmp" ]] || rm -f -- "$colors_tmp"
    [[ -z "$modes_tmp" ]] || rm -f -- "$modes_tmp"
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
trap - EXIT
event core-ready

if [[ "$no_previews" != true ]]; then
    # Detached preview sweep for manual CLI use: nine extra matugen runs must
    # never sit on the scheme-switch path the user is waiting on. When driven
    # by ColorExtractionService, the shell passes --no-previews and owns the
    # preview Process lifecycle directly.
    NYXURI_SHELL_GENERATED_HOME="$generated_home" \
        bash "$script_dir/generate-matugen-previews.sh" \
        ${image_path:+--image "$image_path"} ${source_color:+--color "$source_color"} \
        --mode "$mode" >/dev/null 2>&1 & disown
fi

event finished
