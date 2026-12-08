#!/usr/bin/env bash
# Build FFmpeg (LGPL) + LAME + OpenH264 thành thư viện tĩnh cho Android, từ tarball chính thức (sha256 ghim).
# Dùng: scripts/build-ffmpeg.sh [arm64-v8a|armeabi-v7a|all]   (env ANDROID_NDK_HOME, mặc định NDK r29)
# Ra:   tapmedia/ffmpeg/build/<abi>/{lib/*.a, include/, ffbuild/config.h, ffbuild/config_components.h}
#       tapmedia/ffmpeg/src/ffmpeg-<v>/ (cây source, Task 2 lấy fftools/)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FF_DIR="$ROOT/tapmedia/ffmpeg"
SRC="$FF_DIR/src"
OUT="$FF_DIR/build"
COMPONENTS="$ROOT/scripts/ffmpeg-components.txt"
JNILIBS="$ROOT/tapmedia/src/main/jniLibs"
# fftools/ffmpeg + phụ thuộc (theo fftools/Makefile OBJS-ffmpeg), không ffplay/ffprobe
FFTOOLS_OBJS="ffmpeg ffmpeg_dec ffmpeg_demux ffmpeg_enc ffmpeg_filter ffmpeg_hw ffmpeg_mux ffmpeg_mux_init ffmpeg_opt ffmpeg_sched
  cmdutils opt_common sync_queue thread_queue graph/graphprint resources/resman resources/graph.html resources/graph.css
  textformat/avtextformat textformat/tf_compact textformat/tf_default textformat/tf_flat textformat/tf_ini textformat/tf_json
  textformat/tf_mermaid textformat/tf_xml textformat/tw_avio textformat/tw_buffer textformat/tw_stdout"
NDK="${ANDROID_NDK_HOME:-$HOME/Library/Android/sdk/ndk/29.0.14206865}"
API=26
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || nproc)"

v() { grep "^$1=" "$FF_DIR/VERSION" | cut -d= -f2; }
FFMPEG_V="$(v ffmpeg)"; LAME_V="$(v lame)"; OPENH264_V="$(v openh264)"

# url|tên file|sha256 — đổi version ở VERSION thì phải cập nhật sha256 ở đây
DOWNLOADS=(
  "https://ffmpeg.org/releases/ffmpeg-$FFMPEG_V.tar.xz|ffmpeg-$FFMPEG_V.tar.xz|1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433"
  "https://downloads.sourceforge.net/project/lame/lame/$LAME_V/lame-$LAME_V.tar.gz|lame-$LAME_V.tar.gz|ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e"
  "https://github.com/cisco/openh264/archive/refs/tags/v$OPENH264_V.tar.gz|openh264-$OPENH264_V.tar.gz|5178775c8b440073e70920e97d195efff721c0e56d0a78cc82c919e95d54924d"
)

die() { echo "ERROR: $*" >&2; exit 1; }
[ -d "$NDK" ] || die "không thấy NDK: $NDK"
command -v pkg-config >/dev/null || die "thiếu pkg-config (brew install pkgconf)"
TOOLS="$(echo "$NDK"/toolchains/llvm/prebuilt/*/bin)"

fetch() {
  mkdir -p "$SRC/dl"
  for d in "${DOWNLOADS[@]}"; do
    IFS='|' read -r url file sha <<<"$d"
    [ -f "$SRC/dl/$file" ] || curl -fsSL -o "$SRC/dl/$file" "$url"
    echo "$sha  $SRC/dl/$file" | shasum -a 256 -c - >/dev/null || { rm -f "$SRC/dl/$file"; die "sha256 sai: $file"; }
  done
  # luôn giải nén lại FFmpeg để patch fftools áp lên cây sạch
  rm -rf "$SRC/ffmpeg-$FFMPEG_V"; tar -xf "$SRC/dl/ffmpeg-$FFMPEG_V.tar.xz" -C "$SRC"
  for pf in "$FF_DIR"/fftools-patch/*.patch; do patch -s -p1 -d "$SRC/ffmpeg-$FFMPEG_V" <"$pf"; done
  [ -d "$SRC/lame-$LAME_V" ] || tar -xf "$SRC/dl/lame-$LAME_V.tar.gz" -C "$SRC"
  [ -d "$SRC/openh264-$OPENH264_V" ] || tar -xf "$SRC/dl/openh264-$OPENH264_V.tar.gz" -C "$SRC"
}

# "<loại> <tên>" → --enable-<loại>=a,b,c
enable_list() { awk -v t="$1" '$1==t{printf "%s%s", (n++ ? "," : ""), $2}' "$COMPONENTS"; }

build_abi() {
  local abi="$1" triple ffarch cpu h264arch extra=()
  case "$abi" in
    arm64-v8a)   triple=aarch64-linux-android;     ffarch=aarch64; cpu=armv8-a; h264arch=arm64 ;;
    armeabi-v7a) triple=armv7a-linux-androideabi;  ffarch=arm;     cpu=armv7-a; h264arch=arm; extra=(--enable-neon --enable-thumb) ;;  # Thumb-2: nhỏ hơn ~25%, để vừa dung lượng lib cũ
    *) die "ABI không hỗ trợ: $abi" ;;
  esac
  local prefix="$OUT/$abi" work="$OUT/$abi/work"
  local cc="$TOOLS/$triple$API-clang" cxx="$TOOLS/$triple$API-clang++"
  local pageflag="-Wl,-z,max-page-size=16384"
  rm -rf "$prefix"; mkdir -p "$work"

  echo "== $abi: LAME $LAME_V"
  rm -rf "$work/lame"; cp -R "$SRC/lame-$LAME_V" "$work/lame"
  (cd "$work/lame" && CC="$cc" AR="$TOOLS/llvm-ar" RANLIB="$TOOLS/llvm-ranlib" CFLAGS="-O2 -fPIC" \
    ./configure --host="$triple" --prefix="$prefix" --enable-static --disable-shared --disable-frontend >/dev/null 2>&1 \
    && make -j"$JOBS" >/dev/null 2>&1 && make install >/dev/null 2>&1)

  echo "== $abi: OpenH264 $OPENH264_V"
  rm -rf "$work/openh264"; cp -R "$SRC/openh264-$OPENH264_V" "$work/openh264"
  (cd "$work/openh264" && make -j"$JOBS" OS=android NDKROOT="$NDK" TARGET=android-$API ARCH="$h264arch" \
    PREFIX="$prefix" libraries install-static >/dev/null)

  echo "== $abi: FFmpeg $FFMPEG_V"
  mkdir -p "$work/ffmpeg"
  # --disable-autodetect tắt cả pthreads/zlib: fftools cần pthreads, png/mov cần zlib (zlib có sẵn trong NDK) → bật lại tay
  (cd "$work/ffmpeg" && PKG_CONFIG_PATH="$prefix/lib/pkgconfig" PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" \
    "$SRC/ffmpeg-$FFMPEG_V/configure" --prefix="$prefix" \
    --target-os=android --enable-cross-compile --arch="$ffarch" --cpu="$cpu" ${extra[@]+"${extra[@]}"} \
    --cc="$cc" --cxx="$cxx" --ar="$TOOLS/llvm-ar" --nm="$TOOLS/llvm-nm" --ranlib="$TOOLS/llvm-ranlib" --strip="$TOOLS/llvm-strip" \
    --pkg-config=pkg-config --pkg-config-flags=--static \
    --enable-pic --enable-static --disable-shared --disable-programs --disable-doc --disable-network --disable-autodetect \
    --enable-pthreads --enable-zlib \
    --enable-jni --enable-mediacodec --enable-libmp3lame --enable-libopenh264 \
    --disable-encoders --disable-muxers --disable-filters --disable-indevs --disable-outdevs --disable-protocols --disable-hwaccels \
    --enable-encoder="$(enable_list encoder)" --enable-muxer="$(enable_list muxer)" --enable-filter="$(enable_list filter)" \
    --disable-decoder="$(enable_list disable-decoder)" \
    --enable-indev=lavfi --enable-protocol=file,pipe,concat \
    --extra-cflags="-I$prefix/include" --extra-ldflags="-L$prefix/lib $pageflag" --extra-libs="-lc++_static -lc++abi -lm" \
    >"$work/ffmpeg-configure.log" 2>&1 || { tail -30 "$work/ffmpeg/ffbuild/config.log"; die "configure FFmpeg lỗi ($abi)"; })
  (cd "$work/ffmpeg" && make -j"$JOBS" >"$work/ffmpeg-make.log" 2>&1 && make install >/dev/null) \
    || { tail -30 "$work/ffmpeg-make.log"; die "make FFmpeg lỗi ($abi)"; }
  mkdir -p "$prefix/ffbuild"
  cp "$work/ffmpeg/config.h" "$work/ffmpeg/config_components.h" "$prefix/ffbuild/"

  verify_abi "$abi"
  link_tapffmpeg "$abi" "$cc"
}

# fftools đã vá + tapff.c + 9 lib tĩnh → libtapffmpeg.so (chỉ export tapff_*/av*/sws_*/swr_*)
link_tapffmpeg() {
  local abi="$1" cc="$2" prefix="$OUT/$1" work="$OUT/$1/work/ffmpeg" objs=() o
  for o in $FFTOOLS_OBJS; do objs+=("fftools/$o.o"); done
  mkdir -p "$work"/fftools/{graph,resources,textformat}  # --disable-programs nên configure không tạo sẵn
  (cd "$work" && make -j"$JOBS" "${objs[@]}" >"$work/../fftools-make.log" 2>&1) \
    || { tail -30 "$work/../fftools-make.log"; die "build fftools lỗi ($abi)"; }
  "$cc" -O2 -fPIC -c "$FF_DIR/tapff.c" -o "$work/tapff.o" -I"$FF_DIR/include" -I"$work" -I"$SRC/ffmpeg-$FFMPEG_V" \
    || die "build tapff.c lỗi ($abi)"
  mkdir -p "$JNILIBS/$abi"
  local so="$JNILIBS/$abi/libtapffmpeg.so"
  (cd "$work" && "$cc" -shared -o "$so" -Wl,-soname,libtapffmpeg.so -Wl,--build-id=sha1 "${objs[@]}" tapff.o \
    -Wl,--whole-archive -L"$prefix/lib" -lavdevice -lavfilter -lavformat -lavcodec -lswscale -lswresample -lavutil -Wl,--no-whole-archive \
    -lmp3lame -lopenh264 -lc++_static -lc++abi \
    -Wl,--version-script="$FF_DIR/tapff.map" -Wl,-z,max-page-size=16384 -Wl,--gc-sections -Wl,--no-undefined \
    -llog -lm -lz -lmediandk -landroid) || die "link libtapffmpeg.so lỗi ($abi)"
  cp "$so" "$prefix/libtapffmpeg.unstripped.so"  # symbol cho Crashlytics NDK (không commit)
  "$TOOLS/llvm-strip" --strip-unneeded "$so"
  mkdir -p "$FF_DIR/include/$abi"
  cp -R "$prefix/include/"lib{avcodec,avformat,avfilter,avdevice,avutil,swscale,swresample} "$FF_DIR/include/$abi/"
  verify_so "$abi" "$so"
}

verify_so() {
  local abi="$1" so="$2" max syms
  "$TOOLS/llvm-readelf" -lW "$so" | awk '$1=="LOAD"{n++; if ($NF!="0x4000") bad=1} END{exit bad || !n}' || die "$abi: LOAD chưa căn 16 KB"
  "$TOOLS/llvm-readelf" -d "$so" | grep -q 'SONAME.*\[libtapffmpeg.so\]' || die "$abi: thiếu SONAME"
  "$TOOLS/llvm-readelf" -n "$so" | grep -q 'Build ID' || die "$abi: thiếu build-id"
  syms="$("$TOOLS/llvm-nm" -D --defined-only "$so" | awk '{print $NF}')"
  for s in tapff_run tapff_cancel tapff_version avformat_open_input av_jni_set_java_vm; do
    grep -qx "$s" <<<"$syms" || die "$abi: thiếu export $s"
  done
  # chỉ export API công khai (giấu LAME/OpenH264/libc++)
  ! grep -vE '^(tapff_|av|sws_|swr_)' <<<"$syms" | grep -q . || die "$abi: lộ symbol $(grep -vE '^(tapff_|av|sws_|swr_)' <<<"$syms" | head -3)"
  # tổng lib engine trước − 512 KiB chừa cho libtapmedia.so
  case "$abi" in arm64-v8a) max=$((15409712 - 524288)) ;; *) max=$((12609616 - 524288)) ;; esac
  local size; size=$(stat -f%z "$so")
  if [ "$size" -gt "$max" ]; then
    for a in "$OUT/$abi/lib/"*.a; do echo "$("$TOOLS/llvm-size" -t "$a" | tail -1 | awk '{print $4}') $(basename "$a")"; done | sort -rn | head -10
    die "$abi: libtapffmpeg.so $size B > $max B"
  fi
  echo "SO $abi $(awk -v s="$size" 'BEGIN{printf "%.2f MiB", s/1048576}')"
}

verify_abi() {
  local prefix="$OUT/$1" cfg="$OUT/$1/ffbuild/config.h" comp="$OUT/$1/ffbuild/config_components.h"
  grep -q '^#define CONFIG_GPL 0$' "$cfg" || die "$1: CONFIG_GPL khác 0"
  grep -q '^#define CONFIG_NONFREE 0$' "$cfg" || die "$1: CONFIG_NONFREE khác 0"
  grep -q '^#define CONFIG_LIBX264_ENCODER 0$' "$comp" || die "$1: libx264 bị bật"
  while read -r type name; do
    [[ -z "$type" || "$type" == \#* ]] && continue
    local want=1; [[ "$type" == disable-* ]] && { want=0; type="${type#disable-}"; }
    local def="CONFIG_$(echo "${name}_${type}" | tr '[:lower:]' '[:upper:]')"
    grep -q "^#define $def $want$" "$comp" || die "$1: $def khác $want"
  done <"$COMPONENTS"
  for l in avcodec avformat avfilter avdevice avutil swscale swresample mp3lame openh264; do
    [ -f "$prefix/lib/lib$l.a" ] || die "$1: thiếu lib$l.a"
  done
  echo "OK $1"
}

fetch
case "${1:-all}" in
  all) build_abi arm64-v8a; build_abi armeabi-v7a ;;
  *) build_abi "$1" ;;
esac
