#!/bin/bash
source tools/env.sh
export CC=clang-18 CXX=clang++-18 OBJC=clang-18 OBJCXX=clang++-18
source tools/dispatch.sh
fetch objc gnustep/libobjc2 dd9128adfe983c31f9ebd8242717b4352d741fbf
fetch make gnustep/tools-make d0fae65d7815e7151a571fd75fb8743b4b920046
fetch base gnustep/libs-base 430629b097ecc02f1c589ca6e24ec5f9241f16c4
cmake -G Ninja -S "$S/objc" -B "$B/objc" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$H" -DCMAKE_INSTALL_LIBDIR=lib -DGNUSTEP_INSTALL_TYPE=NONE -DTESTS=OFF
cmake --build "$B/objc" --target install -j"$JOBS"
export CPPFLAGS="-I$H/include" LDFLAGS="-L$H/lib" PKG_CONFIG_PATH="$H/lib/pkgconfig"
(cd "$S/make"
 ./configure --prefix="$H" --with-layout=fhs --with-library-combo=ng-gnu-gnu --enable-objc-arc
 make -j"$JOBS" && make install)
export GNUSTEP_MAKEFILES="$H/share/GNUstep/Makefiles"
export GNUSTEP_CONFIG_FILE="$H/etc/GNUstep/GNUstep.conf"
(cd "$S/base"
 ./configure --prefix="$H" --disable-tls
 make -j"$JOBS" && make install)
P=$B/native
mkdir -p "$P/lib" "$P/include"
fetch tls Mbed-TLS/mbedtls 82e69999f91126589a28b70dd75b69fbcabe2711
git -C "$S/tls" submodule update --init --recursive --depth 1
(cd "$S/tls"
 for opt in THREADING_C THREADING_PTHREAD; do python3 scripts/config.py set "MBEDTLS_$opt"; done
 for opt in NET_C TIMING_C SELF_TEST; do python3 scripts/config.py unset "MBEDTLS_$opt"; done
 make -j"$JOBS" lib
 cp library/libmbed*.a "$P/lib/"
 cp -r include/{mbedtls,psa} "$P/include/")
fetch zlib madler/zlib 51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf
(cd "$S/zlib"
 ./configure --static --prefix="$P"
 make -j"$JOBS" libz.a
 cp libz.a "$P/lib/"
 cp zlib.h zconf.h "$P/include/")
fetch curl curl/curl e84766b621302deca6061aa5687a24e73bfaabbe
target=$(gcc -dumpmachine)
export LDFLAGS="-L$P/lib" PKG_CONFIG_LIBDIR="$P/lib/pkgconfig"
source tools/curl.sh
clang-18 -I"$P/include" -c app/core/MPZip.c -o "$B/native-zip.o"
compile_suite() {
  clang-18 $(gnustep-config --objc-flags) -I"$H/include" -I"$P/include" -Iapp/core -I/usr/include/libxml2 \
  -fobjc-runtime=gnustep-2.0 -fobjc-arc -fblocks "${@:2}" -UNDEBUG \
  app/core/*.m "tests/$1.m" "$B/native-zip.o" -L"$H/lib" -L"$P/lib" \
  -lcurl -lmbedtls -lmbedx509 -lmbedcrypto -lz $(gnustep-config --base-libs) \
  -lxml2 -ldispatch -lBlocksRuntime -o "$B/test-$1"
}
compile_suite core -DMP_TEST
unset HTTPS_PROXY HTTP_PROXY ALL_PROXY https_proxy http_proxy all_proxy
MP_LOCALES="$PWD/app/locales" python3 tests/fixture.py "$B/test-core" "$(python3 -m certifi)"
if [[ ${MP_LIVE:-0} == 1 ]]; then
    avif="$B/avif-native/prefix"
    if [[ ! -f "$avif/lib/libavif.a" ]]; then bash tools/avif.sh native; fi
    clang-18 -I"$avif/include" -Iapp/core -c app/core/MPAVIF.c -o "$B/native-avif.o"
    compile_suite live "$B/native-avif.o" -L"$avif/lib" -lavif -ldav1d -lpthread -lm
    python3 tests/live.py "$B/test-live" "$(python3 -m certifi)"
fi
