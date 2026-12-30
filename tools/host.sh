#!/bin/bash
set -euo pipefail
admin=()
if (( EUID != 0 )); then admin=(sudo); fi
"${admin[@]}" apt-get update
"${admin[@]}" apt-get install -y --no-install-recommends git file patch xz-utils unzip curl build-essential clang-18 llvm-18 \
  cmake meson libavif-bin ninja-build automake autoconf libtool pkg-config libssl-dev libplist-dev \
  libxml2-dev zlib1g-dev libffi-dev libicu-dev libxslt1-dev libgnutls28-dev libcurl4-openssl-dev libxml2-utils liblzma-dev libbsd-dev libblocksruntime-dev uuid-dev \
  python3 python3-venv python3-pil python3-certifi dpkg-dev ca-certificates perl bison flex
