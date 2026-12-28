#!/bin/bash
set -euo pipefail
sudo apt-get update
sudo apt-get install -y --no-install-recommends git build-essential clang-18 llvm-18 \
  cmake ninja-build automake autoconf libtool pkg-config libssl-dev libplist-dev \
  libxml2-dev zlib1g-dev liblzma-dev libbsd-dev libblocksruntime-dev uuid-dev \
  python3 python3-pil python3-certifi dpkg-dev ca-certificates perl bison flex
