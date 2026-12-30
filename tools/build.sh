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
cp LICENSE THIRD_PARTY.md "$app/Licenses/"
for license in curl/COPYING tls/LICENSE webp/COPYING webp/PATENTS zlib/LICENSE avif/LICENSE dav1d/COPYING; do
  cp "$S/$license" "$app/Licenses/${license/\//-}.txt"
done
clang-18 "${flags[@]}" -c app/core/MPZip.c -o "$B/zip.o"
clang-18 "${flags[@]}" -c app/core/MPServer.c -o "$B/server.o"
clang-18 "${flags[@]}" -I"$P/include" -c app/core/MPAVIF.c -o "$B/avif.o"
clang-18 "${flags[@]}" -fobjc-arc -fobjc-exceptions -I"$P/include" -I"$SDK/usr/include/libxml2" -fblocks app/main.m app/core/*.m app/ui/*.m "$B/avif.o" "$B/zip.o" "$B/server.o" "$B/compat.o" \
  -Wl,-dead_strip -Wl,-sdk_version,9.3 -Wl,-pie -L"$P/lib" \
  -lcurl -lmbedtls -lmbedx509 -lmbedcrypto -lz -lwebpdecoder -lavif -ldav1d -lxml2 \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
  -framework ImageIO -framework CoreFoundation -framework SystemConfiguration -o "$exe"
ldid -Hsha1 -Hsha256 -Iio.github.mangapadplus -S"$B/entitlements.plist" "$exe"
chmod 755 "$exe"
deb=dist/MangaPadPlus_1.1.0-beta.8.1_iphoneos-arm.deb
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
test "$(dpkg-deb -f "$deb" Version)" = 1.1.0~beta.8.1
test "$(dpkg-deb -f "$deb" Architecture)" = iphoneos-arm
for file in LICENSE THIRD_PARTY.md curl-COPYING.txt tls-LICENSE.txt webp-COPYING.txt webp-PATENTS.txt zlib-LICENSE.txt avif-LICENSE.txt dav1d-COPYING.txt; do
  test -s "$B/unpacked/Applications/MangaPadPlus.app/Licenses/$file"
done
(cd dist && sha256sum "${deb##*/}" > SHA256SUMS && sha256sum -c SHA256SUMS && cat SHA256SUMS)
