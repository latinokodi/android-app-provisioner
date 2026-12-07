#!/usr/bin/env bash
# apk-verify.sh — Inspect an APK's identity and architecture before installing.
#
# Reads package name, version, min/target SDK and the native-code (ABI) list
# straight out of the APK manifest. Use it to confirm a download matches the
# target device before spending time on an install that can only fail with
# INSTALL_FAILED_NO_MATCHING_ABIS.
#
# Usage:
#   ./apk-verify.sh file.apk [file2.apk ...]
#   ./apk-verify.sh ../apks
#
# Env:
#   AAPT  explicit path to aapt (or aapt2 wrapper)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

find_aapt() {
    if [ -n "${AAPT:-}" ]; then
        [ -x "$AAPT" ] || die "AAPT is set but not executable: $AAPT"
        printf '%s\n' "$AAPT"
        return
    fi

    # aapt2 first: that is what modern build-tools ships, and what the toolkit
    # bundles. aapt is the legacy name and still works for `dump badging`.
    local names="aapt2 aapt"

    # The toolkit's own copies come first so a clean checkout needs no SDK.
    local bundled
    for bundled in "$SCRIPT_DIR/../tools" "$SCRIPT_DIR/../adb"; do
        [ -d "$bundled" ] || continue
        local n
        for n in $names; do
            if [ -x "$bundled/$n" ]; then
                printf '%s\n' "$bundled/$n"
                return
            fi
        done
    done

    local candidates=(
        "${ANDROID_HOME:-}/build-tools"
        "${ANDROID_SDK_ROOT:-}/build-tools"
        "$HOME/Library/Android/sdk/build-tools"
        "$HOME/Android/Sdk/build-tools"
    )
    for c in "${candidates[@]}"; do
        [ -n "$c" ] && [ -d "$c" ] || continue
        local n found
        for n in $names; do
            found="$(find "$c" -maxdepth 2 -name "$n" -type f -perm -u+x 2>/dev/null | sort -r | head -1)"
            [ -n "$found" ] && { printf '%s\n' "$found"; return; }
        done
    done

    local n
    for n in $names; do
        if command -v "$n" >/dev/null 2>&1; then
            command -v "$n"
            return
        fi
    done
    die "aapt2 not found. The toolkit ships one at tools/aapt2.exe; on this host set AAPT=/path/to/aapt2"
}

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        printf 'unavailable'
    fi
}

human_size() {
    local bytes="$1"
    awk -v b="$bytes" 'BEGIN{printf "%.2f", b/1048576}'
}

main() {
    [ $# -ge 1 ] || die "usage: $0 <apk-or-directory> [...]"

    local aapt
    aapt="$(find_aapt)"

    # Gather files: directories are scanned for *.apk recursively, so nested
    # layouts like cache/apks/browsers/*.apk are found.
    local files=()
    local arg
    for arg in "$@"; do
        if [ -d "$arg" ]; then
            while IFS= read -r -d '' f; do
                files+=("$f")
            done < <(find "$arg" -name '*.apk' -type f -print0 | sort -z)
        elif [ -f "$arg" ]; then
            files+=("$arg")
        else
            die "not found: $arg"
        fi
    done
    [ "${#files[@]}" -gt 0 ] || die "no .apk files found under: $*"

    printf '%-34s %-30s %-10s %-5s %-5s %-8s %s\n' \
        FILE PACKAGE VERSION MIN TGT SIZE ABIS
    printf '%s\n' "------------------------------------------------------------------------------------------------------------------------------------------"

    local f badging pkg ver label minsdk tgtsdk abis size gate_failed=0
    for f in "${files[@]}"; do
        badging="$("$aapt" dump badging "$f" 2>/dev/null || true)"

        pkg="$(printf '%s\n' "$badging" | sed -n "s/^package: name='\([^']*\)'.*/\1/p" | head -1)"
        ver="$(printf '%s\n' "$badging" | sed -n "s/^package:.*versionName='\([^']*\)'.*/\1/p" | head -1)"
        minsdk="$(printf '%s\n' "$badging" | sed -n "s/^sdkVersion:'\([^']*\)'.*/\1/p" | head -1)"
        tgtsdk="$(printf '%s\n' "$badging" | sed -n "s/^targetSdkVersion:'\([^']*\)'.*/\1/p" | head -1)"
        abis="$(printf '%s\n' "$badging" | sed -n "s/^native-code: \(.*\)/\1/p" | head -1 | tr -d "'" | tr ' ' ',')"

        [ -n "$pkg" ] || pkg='(unreadable)'
        [ -n "$ver" ] || ver='?'
        [ -n "$minsdk" ] || minsdk='?'
        [ -n "$tgtsdk" ] || tgtsdk='?'
        [ -n "$abis" ] || abis='none'

        size="$(human_size "$(wc -c < "$f")")"

        printf '%-34s %-30s %-10s %-5s %-5s %-8s %s\n' \
            "$(basename "$f" | cut -c1-34)" "$(printf '%s' "$pkg" | cut -c1-30)" \
            "$(printf '%s' "$ver" | cut -c1-10)" "$minsdk" "$tgtsdk" "${size}M" "$abis"

        printf '  sha256: %s\n' "$(sha256_of "$f")"

        # Optional gate: EXPECT_ABI="x86_64 x86" fails the run when an APK has
        # native code but shares no ABI with the device.
        if [ -n "${EXPECT_ABI:-}" ] && [ "$abis" != "none" ]; then
            local a matched=0
            for a in $(printf '%s' "$abis" | tr ',' ' '); do
                case " $EXPECT_ABI " in
                    *" $a "*) matched=1; break ;;
                esac
            done
            if [ "$matched" -eq 0 ]; then
                warn "  ABI MISMATCH: $abis vs device (${EXPECT_ABI})"
                gate_failed=1
            fi
        fi
    done

    cat <<'EOF'

Cross-check the ABIS column against the device's own list:
  ./adb.sh prop ro.product.cpu.abilist
If the APK exposes native code but the device ABI is absent, the install will fail.
EOF

    if [ -n "${EXPECT_ABI:-}" ]; then
        if [ "$gate_failed" -ne 0 ]; then
            warn "ABI gate FAILED - do not install. See reference/error-catalog.md -> E-INSTALL-ABI"
            return 1
        fi
        ok "ABI gate passed for: $EXPECT_ABI"
    fi
}

main "$@"
