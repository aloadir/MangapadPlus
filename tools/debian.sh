#!/bin/bash
# Run from a clean checkout on Debian 13 using the same Ubuntu toolchain as CI.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v podman >/dev/null || { echo 'Install podman first' >&2; exit 1; }
mkdir -p dist
podman run --rm -e "JOBS=${JOBS:-3}" -v "$PWD:/source:ro" -v "$PWD/dist:/output:rw" \
  docker.io/library/ubuntu:24.04 bash -euc '
    export DEBIAN_FRONTEND=noninteractive
    mkdir /work
    cd /work
    cp -R /source/{app,tools,build.sh,LICENSE,THIRD_PARTY.md} .
    bash tools/host.sh
    bash build.sh
    cp dist/MangaPadPlus_1.1.0-beta.8.1_iphoneos-arm.deb dist/SHA256SUMS /output/
    cd /output
    sha256sum -c SHA256SUMS
  '
