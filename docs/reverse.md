# reverse

this project reconstructs `me.lululab.wk_1.0.0_iphoneos-arm.deb`: webkit 621.2.4 for ios 6
on armv7.

the reference package is an input, not part of the repository. `tools/import-reference.sh`
unpacks it into `ref/root` and copies the upstream webkit and icu from `var/wkd` into
`vendor/wkd`. the deb comes from the first argument or `WK26_REFERENCE_DEB`.

## what is prebuilt

`vendor/wkd` holds the upstream WebCore, JavaScriptCore and WebKitLegacy frameworks,
`libicu-wk26.dylib` and its data. those stay prebuilt. the lululab libraries, the preference
bundle and the package are rebuilt from source by meow.

the media engine compiles against the WebKit 621.2.4 headers in `vendor/webkit/Headers`. the
generated headers in that tree came from the same 7624.2.4 source. the headers keep their
original license notices.

## reference data

`exports/<name>.txt` holds the exact export tries and `symbols/` holds the import and export
lists used while reading the binaries. `inventory/` holds the links and exports of every mach-o
in the reference package.

compare exports with `dyldinfo -export`, not `nm -gU`: `nm` misses exports that only live in the
export trie.

## tools

- IDA Pro 9.5 headless: set `IDA` to the `idat` binary. `tools/ida-dump.sh BINARY` decompiles
  every function to `re/<name>.c`. the dumps and their `*.ida.log` files are ignored by git.
- `tools/ida_decompile.py` is the IDA plugin the dump script runs.
- `tools/annotate.py BINARY` resolves selectors, cfstrings and cstrings behind `movw/movt/add pc`
  pairs in an `llvm-objdump` stream. set `ANNOTATE_TRIPLE` for another target.
- `tools/inventory.sh ROOT OUT` writes the links and exports of every mach-o in an unpacked
  package.
- `tools/check-exports.sh`, `tools/check-links.sh` and `tools/check-package.py` compare the
  rebuilt output with the reference.
- Ghidra can cross-check the dumps. set `GHIDRA_INSTALL_DIR` for a headless run. jadx has no
  input here because the package contains mach-o libraries only.

## method

- read the export trie and imports first. the lululab binaries are small, so the imported
  webcore and wtf symbols show which parts of the engine they own.
- decompile one function at a time and keep the source in the repository's style. the source
  uses manual reference counting.
- rebuild the library, compare its export trie, linked libraries and imports with the reference,
  then compare the package layout.
- keep the generated webkit headers in `vendor/webkit/Headers`; the media target does not need a
  webkit source checkout.

## status

the rebuilt libraries match the reference exports, linked libraries and package layout.
`meow test` passes.

the source follows the project's mrc style. the reference tweak, prefs and movie binaries were
built with ARC, so their ARC runtime imports are not reproduced. the media library uses
WebCore's media resource loader for libvlc streams and WebP-aware ImageIO wrappers; a few
compiler-only imports differ. the rebuilt binaries are not byte-identical to the reference.
