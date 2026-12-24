#!/usr/bin/env bash
# dump the pseudocode of one mach-o to re/<name>.c with ida pro headless
set -euo pipefail
bin="$(realpath "$1")"
name="$(basename "$bin")"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$bin" "$work/$name"
cd "$work"
ida_bin="${IDA:-}"
[[ -n "${ida_bin}" ]] || { printf 'ida-dump: set IDA to the idat binary\n' >&2; exit 1; }
[[ -x "${ida_bin}" ]] || { printf 'ida-dump: cannot run %s\n' "${ida_bin}" >&2; exit 1; }
IDA_DUMP_OUT="$root/re/$name.c" \
    timeout 900 "$ida_bin" -A -S"$root/tools/ida_decompile.py" "$name" >"$root/re/$name.ida.log" 2>&1
