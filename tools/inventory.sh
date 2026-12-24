#!/usr/bin/env bash
# lists the exports and imports of every mach-o in the unpacked package
set -euo pipefail

root="${1:-root}"
out="${2:-inventory}"

command -v llvm-nm >/dev/null || { echo "llvm-nm is required" >&2; exit 1; }
command -v llvm-otool >/dev/null || { echo "llvm-otool is required" >&2; exit 1; }
[ -d "$root/var/wkd" ] || { echo "$root/var/wkd is missing, unpack the deb into $root first" >&2; exit 1; }

rm -rf "$out"
mkdir -p "$out"

for f in "$root"/var/wkd/*.dylib \
         "$root"/Library/MobileSubstrate/DynamicLibraries/WK26.dylib \
         "$root"/Library/PreferenceBundles/WK26Prefs.bundle/WK26Prefs; do
    name="$(basename "$f")"
    {
        echo "# $name"
        echo "## links"
        llvm-otool -L "$f" | tail -n +2 | awk '{print $1}'
        echo "## exports"
        llvm-nm -gU "$f" | awk '{print $3}' | { c++filt 2>/dev/null || cat; } | sort
    } > "$out/$name.txt"
done
