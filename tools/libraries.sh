#!/bin/bash
source tools/env.sh
fetch zlib madler/zlib 51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf
fetch tls Mbed-TLS/mbedtls 82e69999f91126589a28b70dd75b69fbcabe2711
git -C "$S/tls" submodule update --init --recursive --depth 1
fetch webp webmproject/libwebp 4fa21912338357f89e4fd51cf2368325b59e9bd9
fetch curl curl/curl e84766b621302deca6061aa5687a24e73bfaabbe
export CC=clang-18 AR=llvm-ar-18 RANLIB=llvm-ranlib-18 NM=llvm-nm-18
export CFLAGS="${flags[*]} -fPIC" PKG_CONFIG_LIBDIR="$P/lib/pkgconfig"
export LDFLAGS="-Wl,-sdk_version,9.3 -L$P/lib"
(cd "$S/zlib"
 CHOST=arm-apple-darwin11 ./configure --static --prefix="$P"
 make -j"$JOBS" libz.a
 cp libz.a "$P/lib/"
 cp zconf.h zlib.h "$P/include/")
(cd "$S/tls"
 for opt in THREADING_C THREADING_PTHREAD PLATFORM_MS_TIME_ALT; do
   python3 scripts/config.py set "MBEDTLS_$opt"
 done
 for opt in NET_C SELF_TEST TIMING_C; do
   python3 scripts/config.py unset "MBEDTLS_$opt"
 done
 make -j"$JOBS" lib
 cp library/libmbed*.a "$P/lib/"
 cp -r include/{mbedtls,psa} "$P/include/")
clang-18 "${flags[@]}" -I"$P/include" -c app/compat.c -o "$B/compat.o"
# Include the iOS time provider in configure's TLS link tests.
llvm-ar-18 rcs "$P/lib/libmbedcrypto.a" "$B/compat.o"
webp_opts=()
for name in ANIM_UTILS CWEBP DWEBP GIF2WEBP IMG2WEBP VWEBP WEBPINFO LIBWEBPMUX WEBPMUX EXTRAS; do
  webp_opts+=("-DWEBP_BUILD_$name=OFF")
done
CFLAGS="$CFLAGS -mfpu=neon" cmake -G Ninja -S "$S/webp" -B "$B/webp" \
  -DCMAKE_SYSTEM_NAME=Generic -DCMAKE_SYSTEM_PROCESSOR=armv7 \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY -DCMAKE_AR="$(command -v "$AR")" \
  -DCMAKE_RANLIB="$(command -v "$RANLIB")" -DBUILD_SHARED_LIBS=OFF "${webp_opts[@]}"
cmake --build "$B/webp" --target webpdecoder -j "$JOBS"
cp "$B/webp/libwebpdecoder.a" "$P/lib/"
cp -r "$S/webp/src/webp" "$P/include/"
(cd "$S/curl"
 autoreconf -fi
 export CPPFLAGS="-I$P/include"
 ./configure --host="$target" --build="$(gcc -dumpmachine)" --prefix="$P" \
   --disable-shared --enable-static --enable-threaded-resolver --disable-ares \
   --with-mbedtls="$P" --with-zlib="$P" --without-openssl --without-libpsl \
   --without-brotli --without-zstd --without-libidn2 --without-libssh2 --without-libssh \
   --without-nghttp2 --without-nghttp3 --without-ngtcp2 --without-libgsasl --without-gssapi \
   --without-libuv --without-ca-bundle --without-ca-path --disable-docs --disable-manual \
   --disable-ftp --disable-file --disable-ipfs --disable-ldap --disable-ldaps --disable-rtsp \
   --disable-dict --disable-telnet --disable-tftp --disable-pop3 --disable-imap --disable-smtp \
   --disable-gopher --disable-mqtt --disable-websockets || { tail -100 config.log; exit 1; }
 make -C lib -j"$JOBS"
 cp lib/.libs/libcurl.a "$P/lib/"
 cp -r include/curl "$P/include/"
 bash curl-config --protocols | sort > "$B/protocols"
 diff -u <(printf 'HTTP\nHTTPS\n') "$B/protocols"
 bash curl-config --features | grep -Fx AsynchDNS
 bash curl-config --ssl-backends | grep -i mbedtls)
