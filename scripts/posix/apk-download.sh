#!/usr/bin/env bash
# apk-download.sh — Fetch an APK from a vendor release channel with verification.
#
# Prefers the vendor's own release channel. Prints the SHA-256 so you can confirm
# the bytes are the ones you meant, and never writes outside the output dir.
#
# Usage:
#   ./apk-download.sh <url> <output.apk>
#   ./apk-download.sh <url> <output.apk> <expected-sha256>
#
# Env:
#   USER_AGENT   override the request user agent

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
ok() { printf '\033[32m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*"; }

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        printf 'unavailable'
    fi
}

main() {
    local url="${1:-}" out="${2:-}" expected="${3:-}"
    [ -n "$url" ] || die "usage: $0 <url> <output.apk> [expected-sha256]"
    [ -n "$out" ] || die "usage: $0 <url> <output.apk> [expected-sha256]"

    command -v curl >/dev/null 2>&1 || die 'curl is required'

    case "$url" in
        https://*) ;;
        http://*)  warn 'plain HTTP: the download can be modified in transit' ;;
        *)         die 'url must start with https:// (or http:// with awareness)' ;;
    esac

    mkdir -p "$(dirname "$out")"

    printf 'Downloading %s\n' "$url"
    local ua="${USER_AGENT:-android-app-provisioner/1.0}"
    curl -fL --retry 3 --retry-delay 2 \
         -A "$ua" \
         -o "$out.part" \
         "$url" || die 'download failed'

    mv "$out.part" "$out"

    local actual
    actual="$(sha256_of "$out")"
    ok "Saved $out"
    printf '  sha256: %s\n' "$actual"

    if [ -n "$expected" ]; then
        local want
        want="$(printf '%s' "$expected" | tr 'A-Z' 'a-z')"
        if [ "$actual" = "$want" ]; then
            ok 'SHA-256 matches the expected value.'
        else
            printf 'SHA-256 MISMATCH\n' >&2
            printf '  expected: %s\n' "$want" >&2
            printf '  actual  : %s\n' "$actual" >&2
            exit 1
        fi
    else
        warn 'No expected hash supplied. Verify against the publisher before installing.'
    fi
}

main "$@"
