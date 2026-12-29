#!/bin/bash
source tools/env.sh
pkg=$B/package
app=$pkg/Applications/MangaPadPlus.app
exe=$app/MangaPadPlus
rm -rf "$pkg"
mkdir -p dist
python3 tools/bundle.py "$pkg"
cp app/transfer.html "$app/transfer.html"
cp "$(python3 -m certifi)" "$app/cacert.pem"
mkdir "$app/Licenses"
for license in curl/COPYING tls/LICENSE webp/COPYING webp/PATENTS zlib/LICENSE; do
  cp "$S/$license" "$app/Licenses/${license/\//-}.txt"
done
clang-18 "${flags[@]}" -c app/core/MPZip.c -o "$B/zip.o"
clang-18 "${flags[@]}" -c app/core/MPServer.c -o "$B/server.o"
clang-18 "${flags[@]}" -fobjc-arc -fobjc-exceptions -I"$P/include" -I"$SDK/usr/include/libxml2" -fblocks app/main.m app/core/*.m app/ui/*.m "$B/zip.o" "$B/server.o" "$B/compat.o" \
  -Wl,-dead_strip -Wl,-sdk_version,9.3 -Wl,-pie -L"$P/lib" \
  -lcurl -lmbedtls -lmbedx509 -lmbedcrypto -lz -lwebpdecoder -lxml2 \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
  -framework ImageIO -framework CoreFoundation -framework SystemConfiguration -o "$exe"
ldid -Hsha1 -Hsha256 -Iio.github.mangapadplus -S"$B/entitlements.plist" "$exe"
chmod 755 "$exe"
deb=dist/MangaPadPlus_0.10.0_iphoneos-arm.deb
dpkg-deb --root-owner-group --uniform-compression -Zgzip -b "$pkg" "$deb"
ar t "$deb" | diff -u <(printf 'debian-binary\ncontrol.tar.gz\ndata.tar.gz\n') -
dpkg-deb -c "$deb"
dpkg-deb -x "$deb" "$B/unpacked"
bin=$B/unpacked/Applications/MangaPadPlus.app/MangaPadPlus
cmp "$exe" "$bin"
"$target-otool" -hv "$bin" | tee dist/header.txt
"$target-otool" -l "$bin" >>dist/header.txt
ldid -h "$bin" | tee dist/signature.txt
"$target-nm" -u "$bin" >dist/imports.txt
python3 tools/verify.py dist/{header,signature,imports}.txt
(cd dist && sha256sum *.deb > SHA256SUMS)
