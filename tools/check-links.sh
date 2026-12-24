#!/usr/bin/env bash
# compare the linked libraries of built libraries with the reference package
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
otool="${OTOOL:-}"
if [[ -z "${otool}" && -n "${THEOS:-}" ]]; then
    otool="${THEOS}/toolchain/linux/iphone/bin/otool"
fi
if [[ -z "${otool}" ]]; then
    otool="$(command -v otool || true)"
fi
[[ -n "${otool}" && -x "${otool}" ]] || { echo "otool not found: set OTOOL" >&2; exit 1; }
failed=0

check() {
    local name="$1" reference="$2" binary="$3" expect actual

    if [ ! -f "$binary" ]; then
        echo "$name: $binary is missing"
        failed=1
        return
    fi
    expect="$(mktemp)"
    actual="$(mktemp)"
    "$otool" -L "$reference" | tail -n +2 | sed 's/^[[:space:]]*//' | sort > "$expect"
    "$otool" -L "$binary" | tail -n +2 | sed 's/^[[:space:]]*//' | sort > "$actual"
    if ! diff -u "$expect" "$actual"; then
        failed=1
    else
        echo "$name: $(wc -l < "$expect") linked libraries match"
    fi
    rm -f "$expect" "$actual"
}

w="$root/ref/root/var/wkd"
l="$root/ref/root/Library"
check tweak "$l/MobileSubstrate/DynamicLibraries/WK26.dylib" "$root/build/WK26.dylib"
check prefs "$l/PreferenceBundles/WK26Prefs.bundle/WK26Prefs" "$root/build/WK26Prefs"
check compat "$w/libWK26Compat.dylib" "$root/build/libWK26Compat.dylib"
check fix "$w/libWK26Fix.dylib" "$root/build/libWK26Fix.dylib"
check interpose "$w/libWK26Interpose.dylib" "$root/build/libWK26Interpose.dylib"
check media "$w/libWK26Media.dylib" "$root/build/libWK26Media.dylib"
check movie "$w/libWK26Movie.dylib" "$root/build/libWK26Movie.dylib"
check stubs "$w/libWK26Stubs.dylib" "$root/build/libWK26Stubs.dylib"

exit "$failed"
