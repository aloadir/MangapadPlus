#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash tools/setup.sh
bash tools/libraries.sh
bash tools/build.sh
