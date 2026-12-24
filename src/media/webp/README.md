# webp decoder

decoder sources from libwebp 1.6.0. the encoder, demuxer and muxer objects are
not included; the encode and mux type headers remain for the utility code. the
build set is every `.c` file under `src/dec`, `src/dsp` and `src/utils`,
compiled with `-DNDEBUG` and `-Isrc/media/webp`.

the armv7 compiler defines `__ARM_NEON__`, so the neon objects in `src/dsp` are
part of the build. the public decode api is used by `../wk26_webp.c`.
