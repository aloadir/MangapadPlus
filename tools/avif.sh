#!/bin/bash
# Run in a subshell so cross-compiler flags cannot leak into the other libraries.
source tools/env.sh
fetch dav1d videolan/dav1d 54706fc6bc0cdecab7e9593974a4039cc038fca7
fetch avif AOMediaCodec/libavif d145e1a32af2915779b27e3b0521b6db08dd6bb8
out=$B/avif-$1
mkdir -p "$out"
unset CFLAGS LDFLAGS CPPFLAGS PKG_CONFIG_PATH PKG_CONFIG_LIBDIR
export CC=clang-18 AR=llvm-ar-18 RANLIB=llvm-ranlib-18
cross=()
opts=()
if [[ $1 == ios ]]; then
  # Keep the linker override out of Meson's compile-only checks, which
  # promote unused driver arguments to errors (including stdatomic.h).
  cat > "$out/cc" <<'DRIVER'
#!/bin/bash
set -eu
link=("-fuse-ld=$MP_LD")
for arg in "$@"; do
  case "$arg" in -E|-c|-S|-fsyntax-only) link=();; esac
done
exec clang-18 -target armv7-apple-ios9.0 -isysroot "$MP_SDK" "${link[@]}" "$@"
DRIVER
  chmod +x "$out/cc"
  export MP_SDK="$SDK" MP_LD="$H/bin/$target-ld"
  cat > "$out/ios.ini" <<CONFIG
[binaries]
c = '$out/cc'
ar = 'llvm-ar-18'
strip = '$target-strip'
[properties]
needs_exe_wrapper = true
[host_machine]
system = 'darwin'
cpu_family = 'arm'
cpu = 'armv7'
endian = 'little'
[built-in options]
c_link_args = ['-Wl,-sdk_version,9.3']
CONFIG
  cross=(--cross-file "$out/ios.ini")
  opts=(-DCMAKE_SYSTEM_NAME=Generic -DCMAKE_SYSTEM_PROCESSOR=armv7
        -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY "-DCMAKE_C_FLAGS=${flags[*]}")
else
  P=$out/prefix
fi
meson setup "$out/dav1d" "$S/dav1d" "${cross[@]}" --prefix="$P" --libdir=lib \
  --default-library=static --buildtype=release -Denable_asm=false -Denable_tools=false -Denable_tests=false -Denable_docs=false || {
    tail -120 "$out/dav1d/meson-logs/meson-log.txt"
    exit 1
  }
ninja -C "$out/dav1d" -j"$JOBS"
meson install -C "$out/dav1d" --no-rebuild
cat > "$out/CMakeLists.txt" <<CONFIG
cmake_minimum_required(VERSION 3.22)
project(mpad_avif C)
add_library(dav1d::dav1d STATIC IMPORTED GLOBAL)
set_target_properties(dav1d::dav1d PROPERTIES IMPORTED_LOCATION "$P/lib/libdav1d.a" INTERFACE_INCLUDE_DIRECTORIES "$P/include")
add_subdirectory("$S/avif" codec)
CONFIG
cmake -S "$out" -B "$out/build" -G Ninja "${opts[@]}" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_AR="$(command -v "$AR")" -DCMAKE_RANLIB="$(command -v "$RANLIB")" \
  -DBUILD_SHARED_LIBS=OFF -DAVIF_CODEC_DAV1D=SYSTEM -DAVIF_LIBYUV=OFF -DAVIF_LIBSHARPYUV=OFF \
  -DAVIF_CODEC_AOM=OFF -DAVIF_JPEG=OFF -DAVIF_ZLIBPNG=OFF -DAVIF_BUILD_APPS=OFF -DAVIF_BUILD_TESTS=OFF
cmake --build "$out/build" --target avif -j "$JOBS"
cp "$out/build/codec/libavif_internal.a" "$P/lib/libavif.a"
cp -R "$S/avif/include/avif" "$P/include/"
if [[ $1 == native ]]; then
  clang-18 -O2 -I"$P/include" -Iapp/core tests/avif.c app/core/MPAVIF.c -L"$P/lib" -lavif -ldav1d -lm -ldl -pthread -o "$out/test"
  /usr/bin/python3 tests/avif_book.py "$out/check.cbz" "$out/test"
fi
