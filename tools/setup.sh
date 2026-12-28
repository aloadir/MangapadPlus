#!/bin/bash
source tools/env.sh
export CC=clang-18 CXX=clang++-18
fetch sdk xybp888/iOS-SDKs e006ed40fc54e646622695c057bf430cc4babd57
python3 tools/sdk.py "$S/sdk/iPhoneOS9.3.sdk" "$SDK"
fetch dispatch swiftlang/swift-corelibs-libdispatch 0c24308df108631e981a640ac47c4dd563689320
cmake -S "$S/dispatch" -B "$B/dispatch" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$H" -DCMAKE_INSTALL_LIBDIR=lib -DENABLE_SWIFT=OFF -DBUILD_TESTING=OFF
cmake --build "$B/dispatch" -j "$JOBS" --target install
fetch tapi tpoechtrager/apple-libtapi 2a5705470a92691520fa2ff589482ea6c4039740
(cd "$S/tapi"
 export INSTALLPREFIX="$H" NINJA=1
 ./build.sh
 ./install.sh)
fetch cctools tpoechtrager/cctools-port 7c795a0577400813459beed403ac1399197cd9a5
(cd "$S/cctools/cctools"
 ./configure --prefix="$H" --target="$target" --with-libdispatch="$H" --with-libtapi="$H"
 make -j"$JOBS"
 make install)
fetch ldid ProcursusTeam/ldid 18255c55405ab1702d8677bf42018eadc76e0b87
make -C "$S/ldid" VERSION=18255c5 -j"$JOBS"
install "$S/ldid/ldid" "$H/bin/"
for tool in "$target-ld" "$target-otool" "$target-nm" ldid; do command -v "$tool"; done
printf 'int main(void){return 0;}\n' | clang-18 "${flags[@]}" -x c - -Wl,-sdk_version,9.3 -o "$B/probe"
