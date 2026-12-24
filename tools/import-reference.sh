#!/usr/bin/env bash
# unpack the reference package into ref/root
# the reference deb stays outside the repository
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
deb="${1:-${WK26_REFERENCE_DEB:-}}"
ref="${root}/ref/root"

have_ref() {
    [[ -f "${1}/var/wkd/libWK26Media.dylib" && -f "${1}/Library/MobileSubstrate/DynamicLibraries/WK26.dylib" ]]
}

if have_ref "${ref}"; then
    printf 'reference already imported into %s\n' "${ref}"
    exit 0
fi
[[ -n "${deb}" ]] || { printf 'no reference deb: pass one or set WK26_REFERENCE_DEB\n' >&2; exit 1; }
[[ -f "${deb}" ]] || { printf 'reference deb not found: %s\n' "${deb}" >&2; exit 1; }
command -v dpkg-deb >/dev/null || { printf 'dpkg-deb is required\n' >&2; exit 1; }

if [[ -e "${ref}" ]]; then
    printf '%s exists but does not look like the reference package, remove it to re-import\n' "${ref}" >&2
    exit 1
fi
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

mkdir -p "${work}/root"
dpkg-deb -x "${deb}" "${work}/root"

if ! have_ref "${work}/root"; then
    printf 'reference import is incomplete\n' >&2
    exit 1
fi
mkdir -p "$(dirname "${ref}")"
mv "${work}/root" "${ref}"
printf 'reference imported into %s\n' "${ref}"
