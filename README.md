# libtapffmpeg — FFmpeg (LGPL) build used by TapTech audio/video apps

This repository contains everything needed to rebuild `libtapffmpeg.so`, the FFmpeg library shipped in our Android apps, and to replace it with your own modified version, as required by the GNU LGPL v2.1.

## What is inside `libtapffmpeg.so`
| Library | Version | License |
|---|---|---|
| [FFmpeg](https://ffmpeg.org) | see `tapmedia/ffmpeg/VERSION` (9.1) | LGPL v2.1 or later — built **without** `--enable-gpl` and `--enable-nonfree` |
| [LAME](https://lame.sourceforge.io) | 3.100 | LGPL v2 or later |
| [OpenH264](https://www.openh264.org) | 2.7.0 | BSD 2-Clause (built from source) |

Exact download URLs and pinned SHA-256 checksums: `scripts/build-ffmpeg.sh`, `tapmedia/ffmpeg/SOURCES.md`.
Enabled components (decoders, encoders, muxers, filters…): `scripts/ffmpeg-components.txt`.

## Our changes
- `tapmedia/ffmpeg/fftools-patch/` — patch turning `fftools/ffmpeg` into a library entry point (no `exit()`, cancellation, progress callback).
- `tapmedia/ffmpeg/tapff.c`, `include/tapff.h`, `tapff.map` — small C API (`tapff_run`, `tapff_cancel`, `tapff_version`) and the exported symbol list.

## Build
Requirements: macOS or Linux, bash, make, curl, pkg-config, Android NDK r29 (`ANDROID_NDK_HOME`).
```bash
scripts/build-ffmpeg.sh all        # or arm64-v8a | armeabi-v7a
# output: tapmedia/src/main/jniLibs/<abi>/libtapffmpeg.so (16 KB page aligned)
```

## Replacing the library in an installed app
The app loads `libtapffmpeg.so` dynamically and only uses the C API in `tapff.h`. Build your modified version with the script above (keep the exported symbols in `tapff.map`), then replace `lib/<abi>/libtapffmpeg.so` inside the APK and re-sign it.

## Example
`examples/run_example.c` — convert a file's audio track to MP3 through `tapff_run`.

## License
FFmpeg and our modifications in this repository: GNU LGPL v2.1 or later (`LICENSE`). LAME: GNU LGPL v2. OpenH264: BSD 2-Clause.
