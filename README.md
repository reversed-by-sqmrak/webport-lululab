# webport

reconstruction of `me.lululab.wk_1.0.0_iphoneos-arm.deb`: webkit 621.2.4 for ios 6 on
armv7.

the upstream webkit and icu stay prebuilt. the lululab libraries, the preference bundle and
the complete package are rebuilt from source by meow.

## devices

- ios 6, armv7

## what it does

- loads the rebuilt webkit into apps through mobile substrate and replaces the system webkit
  classes and bound symbols with the ones under `/var/wkd`
- user agent override, ad and tracker blocking, instant taps, input zoom control, the safari
  zoom bar and large site font handling
- stores settings in `/var/mobile/Library/Preferences/me.lululab.wk.plist`; the preference
  bundle edits them and the per-app injection list
- plays media through libvlc, decodes webp through the imageio wrappers, captures the first
  frame and hands native fullscreen video to the movie library
- fills the ios 6 gaps with the stub, compat, interpose and fix libraries, including
  javascriptcore patches and per-site user agents for google and youtube hosts

## package

| source | output | install path |
| --- | --- | --- |
| `src/wk26_*` | `build/WK26.dylib` | `/Library/MobileSubstrate/DynamicLibraries/WK26.dylib` |
| `prefs/WK26Prefs.m` | `build/WK26Prefs` | `/Library/PreferenceBundles/WK26Prefs.bundle/WK26Prefs` |
| `src/compat` | `build/libWK26Compat.dylib` | `/var/wkd/libWK26Compat.dylib` |
| `src/fix` | `build/libWK26Fix.dylib` | `/var/wkd/libWK26Fix.dylib` |
| `src/interpose` | `build/libWK26Interpose.dylib` | `/var/wkd/libWK26Interpose.dylib` |
| `src/media` | `build/libWK26Media.dylib` | `/var/wkd/libWK26Media.dylib` |
| `src/movie` | `build/libWK26Movie.dylib` | `/var/wkd/libWK26Movie.dylib` |
| `src/stubs` | `build/libWK26Stubs.dylib` | `/var/wkd/libWK26Stubs.dylib` |

the package also copies the prebuilt `vendor/wkd` webkit and icu, the settings from `data` and
the rebuilt binaries into the reference layout.

`vendor/webkit/Headers` carries the WebKit 621.2.4 headers the media engine compiles against.
`vendor/wkd` and `ref/root` are not in the repository: `tools/import-reference.sh` creates them
from the reference deb. `re/` is written by `tools/ida-dump.sh` and is not tracked. `exports`,
`symbols` and `inventory` hold the reference export, import and link lists.

## build

`tools/import-reference.sh /path/to/me.lululab.wk_1.0.0_iphoneos-arm.deb` unpacks the reference
package and imports the upstream webkit and icu. the path comes from `WK26_REFERENCE_DEB` when
no argument is given.

`THEOS` must point at the theos tree with the toolchain, headers and the ios 11.4 sdk.
`WK26_SDK` must point at the ios 6.1 armv7 sdk when `${THEOS}/sdks/iPhoneOS6.1.sdk` is not that
sdk. the media target also needs a c++20 compiler and its libc++ headers: `WK26_CXX_TC` defaults
to `/usr/bin` and `WK26_CXX_HEADERS` to `${THEOS}/sdks/iPhoneOS16.5.sdk/usr/include/c++/v1`. the
webkit headers are in `vendor/webkit/Headers`; `WK26_WEBKIT_HEADERS` can point at another tree.

```sh
tools/import-reference.sh /path/to/me.lululab.wk_1.0.0_iphoneos-arm.deb
meow build
meow test
```

`meow build` builds the package and writes `build/me.lululab.wk_1.0.0_iphoneos-arm.deb`.
`meow build media` builds one library. every rebuilt binary is signed with ldid.

## checks

the export tries, linked libraries and package layout are compared with the reference:

```sh
tools/check-exports.sh
tools/check-links.sh
WK26_REFERENCE_DEB=/path/to/me.lululab.wk_1.0.0_iphoneos-arm.deb \
    python3 tools/check-package.py build/me.lululab.wk_1.0.0_iphoneos-arm.deb
```

`check-package.py` also takes `--reference` instead of the environment variable. `meow test`
runs the host tests for the portable parts of the tweak.

## reverse

see [docs/reverse.md](docs/reverse.md) for the reference inputs, the decompilation tools and the
comparison method.

## status

the rebuilt libraries match the reference exports, linked libraries and package layout. the
source follows the project's mrc style, so the rebuilt binaries are not byte-identical to the
reference.

built with meow by sqmrak, https://github.com/sqmrak/meow
reversed by sqmrak :P
