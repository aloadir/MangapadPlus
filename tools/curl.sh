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
