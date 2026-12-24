#!/usr/bin/env bash
# unpack the reference package into ref/root and import the upstream webkit and icu to vendor/wkd
# the reference deb stays outside the repository
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
deb="${1:-${WK26_REFERENCE_DEB:-}}"
ref="${root}/ref/root"
vendor="${root}/vendor/wkd"

have_ref() {
    [[ -f "${ref}/var/wkd/libWK26Media.dylib" && -f "${ref}/Library/MobileSubstrate/DynamicLibraries/WK26.dylib" ]]
}

have_vendor() {
    local path
    for path in WebCore.framework/WebCore JavaScriptCore.framework/JavaScriptCore WebKitLegacy.framework/WebKitLegacy libicu-wk26.dylib; do
        [[ -f "${vendor}/${path}" ]] || return 1
    done
    [[ -d "${vendor}/icudt" ]]
}

if have_ref && have_vendor; then
    printf 'reference already imported into %s and %s\n' "${ref}" "${vendor}"
    exit 0
fi
[[ -n "${deb}" ]] || { printf 'no reference deb: pass one or set WK26_REFERENCE_DEB\n' >&2; exit 1; }
[[ -f "${deb}" ]] || { printf 'reference deb not found: %s\n' "${deb}" >&2; exit 1; }
command -v dpkg-deb >/dev/null || { printf 'dpkg-deb is required\n' >&2; exit 1; }

if [[ -e "${ref}" ]] && ! have_ref; then
    printf '%s exists but does not look like the reference package, remove it to re-import\n' "${ref}" >&2
    exit 1
fi
if [[ -e "${vendor}" ]] && ! have_vendor; then
    printf '%s exists but is not the upstream webkit tree, remove it to re-import\n' "${vendor}" >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

mkdir -p "${work}/root"
dpkg-deb -x "${deb}" "${work}/root"

if ! have_vendor; then
    mkdir -p "${work}/wkd"
    for name in WebCore.framework JavaScriptCore.framework WebKitLegacy.framework libicu-wk26.dylib icudt; do
        [[ -e "${work}/root/var/wkd/${name}" ]] || {
            printf 'the reference package has no %s under var/wkd\n' "${name}" >&2
            exit 1
        }
        cp -a "${work}/root/var/wkd/${name}" "${work}/wkd/${name}"
    done
    mkdir -p "$(dirname "${vendor}")"
    mv "${work}/wkd" "${vendor}"
fi
if ! have_ref; then
    mkdir -p "$(dirname "${ref}")"
    mv "${work}/root" "${ref}"
fi

have_ref && have_vendor || {
    printf 'reference import is incomplete\n' >&2
    exit 1
}
printf 'reference imported into %s and %s\n' "${ref}" "${vendor}"
