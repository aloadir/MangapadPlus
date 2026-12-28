fetch dispatch swiftlang/swift-corelibs-libdispatch 0c24308df108631e981a640ac47c4dd563689320
cmake -S "$S/dispatch" -B "$B/dispatch" -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$H" -DCMAKE_INSTALL_LIBDIR=lib -DENABLE_SWIFT=OFF -DBUILD_TESTING=OFF
cmake --build "$B/dispatch" -j "$JOBS" --target install
