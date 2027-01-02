#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PKGBUILD="${SCRIPT_DIR}/PKGBUILD"
REPO="snowarch/qs-rs"

usage() {
    cat <<'EOF'
Usage: ./bump.sh [--dry-run] [--aur-dir <path>] [<version>]

Updates pkgver, resets pkgrel=1, and updates sha256sums_x86_64 in PKGBUILD
using the official GitHub Release tarball and .sha256 file.

Options:
  --dry-run          Verify release and checksum without editing files
  --aur-dir <path>   Copy updated PKGBUILD into AUR clone and regenerate .SRCINFO
  -h, --help         Show this help message
EOF
}

dry_run=false
aur_dir=""
ver=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run)
            dry_run=true
            shift
            ;;
        --aur-dir)
            [[ $# -ge 2 && -n "$2" ]] || { echo "error: --aur-dir requires a path" >&2; exit 2; }
            aur_dir="$2"
            shift 2
            ;;
        --aur-dir=*)
            aur_dir="${1#*=}"
            [[ -n "$aur_dir" ]] || { echo "error: --aur-dir requires a path" >&2; exit 2; }
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            if [[ -n "$ver" ]]; then
                echo "error: unexpected extra argument: $1" >&2
                exit 2
            fi
            ver="${1#v}"
            shift
            ;;
    esac
done

[[ -f "$PKGBUILD" ]] || { echo "error: PKGBUILD not found at $PKGBUILD" >&2; exit 1; }

if [[ -z "$ver" ]]; then
    latest_json="$(curl -fsSL --max-time 15 "https://api.github.com/repos/${REPO}/releases/latest")"
    ver="$(printf '%s' "$latest_json" | python3 -c 'import json, sys; print(str(json.load(sys.stdin)["tag_name"]).lstrip("v"))')"
fi

if [[ ! "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+)*$ ]]; then
    echo "error: invalid version format: '$ver'" >&2
    exit 1
fi

base_url="https://github.com/${REPO}/releases/download/v${ver}"
tarball_url="${base_url}/qs-rs-${ver}-x86_64.tar.gz"
sha_url="${tarball_url}.sha256"

sha_raw="$(curl -fsSL --max-time 15 "$sha_url")"
sha="$(printf '%s\n' "$sha_raw" | awk 'NR==1 { print $1 }')"

if [[ ! "$sha" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: invalid sha256 fetched from $sha_url: '$sha'" >&2
    exit 1
fi

curl -fsSIL --max-time 15 "$tarball_url" >/dev/null

if [[ "$dry_run" == true ]]; then
    printf 'dry-run: pkgver=%s sha256=%s (%s)\n' "$ver" "$sha" "$tarball_url"
    exit 0
fi

tmp="$(mktemp "${PKGBUILD}.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT

awk -v new_ver="$ver" -v new_sha="$sha" '
    /^pkgver=/ { print "pkgver=" new_ver; seen_ver=1; next }
    /^pkgrel=/ { print "pkgrel=1"; seen_rel=1; next }
    /^sha256sums_x86_64=\(/ {
        in_sha=1
        if ($0 ~ /\)/) {
            print "sha256sums_x86_64=(\x27" new_sha "\x27)"
            in_sha=0
            seen_sha=1
            next
        }
        print "sha256sums_x86_64=("
        print "  \x27" new_sha "\x27"
        seen_sha=1
        next
    }
    in_sha {
        if ($0 ~ /\)/) {
            print ")"
            in_sha=0
        }
        next
    }
    { print }
    END {
        if (!seen_ver || !seen_rel || !seen_sha) {
            exit 2
        }
    }
' "$PKGBUILD" >"$tmp" || {
    echo "error: failed to update pkgver/pkgrel/sha256sums_x86_64 in $PKGBUILD" >&2
    exit 1
}

bash -n "$tmp"
mv -f -- "$tmp" "$PKGBUILD"
trap - EXIT

printf 'updated PKGBUILD: pkgver=%s pkgrel=1 sha256=%s\n' "$ver" "$sha"

if [[ -n "$aur_dir" ]]; then
    [[ -d "$aur_dir" ]] || { echo "error: --aur-dir does not exist: $aur_dir" >&2; exit 1; }
    cp -f -- "$PKGBUILD" "${aur_dir}/PKGBUILD"
    (cd -- "$aur_dir" && makepkg --printsrcinfo > .SRCINFO)
    printf 'synced %s/{PKGBUILD,.SRCINFO}\n' "$aur_dir"
    if [[ -d "${aur_dir}/.git" ]]; then
        git -C "$aur_dir" status -s
        printf 'next: git -C %q add PKGBUILD .SRCINFO && git -C %q commit -m %q && git -C %q push\n' \
            "$aur_dir" "$aur_dir" "upgpkg: qs-rs-bin ${ver}-1" "$aur_dir"
    fi
fi
