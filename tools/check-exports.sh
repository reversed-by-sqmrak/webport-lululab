#!/usr/bin/env bash
# compare the export trie of built libraries with the reference package
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dyldinfo="${DYLDINFO:-}"
if [[ -z "${dyldinfo}" && -n "${THEOS:-}" ]]; then
    dyldinfo="${THEOS}/toolchain/linux/iphone/bin/dyldinfo"
fi
if [[ -z "${dyldinfo}" ]]; then
    dyldinfo="$(command -v dyldinfo || true)"
fi
[[ -n "${dyldinfo}" && -x "${dyldinfo}" ]] || { echo "dyldinfo not found: set DYLDINFO" >&2; exit 1; }
failed=0

check() {
    local name="$1" binary="$2" expected actual

    expected="$root/exports/$name.txt"
    if [ ! -f "$binary" ]; then
        echo "$name: $binary is missing"
        failed=1
        return
    fi
    actual="$(mktemp)"
    "$dyldinfo" -export "$binary" 2>/dev/null | tail -n +2 | awk '{print $2}' | sort > "$actual"
    if ! sort "$expected" | diff -u - "$actual"; then
        failed=1
    else
        echo "$name: $(wc -l < "$expected") exports match"
    fi
    rm -f "$actual"
}

check tweak "$root/build/WK26.dylib"
check prefs "$root/build/WK26Prefs"
check compat "$root/build/libWK26Compat.dylib"
check fix "$root/build/libWK26Fix.dylib"
check interpose "$root/build/libWK26Interpose.dylib"
check media "$root/build/libWK26Media.dylib"
check movie "$root/build/libWK26Movie.dylib"
check stubs "$root/build/libWK26Stubs.dylib"

exit "$failed"
