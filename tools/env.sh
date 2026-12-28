set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT=$PWD
B=$ROOT/build
S=$B/src
H=$B/host
SDK=$B/iPhoneOS9.3.sdk
P=$B/ios
export PATH="$H/bin:/usr/lib/llvm-18/bin:$PATH"
export LD_LIBRARY_PATH="$H/lib:$H/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export JOBS=${JOBS:-3}
target=arm-apple-darwin11
flags=(-target armv7-apple-ios9.0 -isysroot "$SDK" -O2 -fuse-ld="$H/bin/$target-ld" -Wno-unused-command-line-argument)
mkdir -p "$S" "$H/bin" "$P/lib" "$P/include"
fetch() {
  local path=$S/$1 repo=$2 rev=$3
  if [[ ! -d $path/.git ]]; then
    git init -q "$path"
    git -C "$path" remote add origin "https://github.com/$repo.git"
  fi
  if ! git -C "$path" cat-file -e "$rev^{commit}" 2>/dev/null; then
    git -C "$path" fetch --depth=1 --filter=blob:none origin "$rev"
  fi
  if [[ $1 == sdk ]]; then
    git -C "$path" sparse-checkout set --no-cone '/iPhoneOS9.3.sdk/'
  fi
  git -C "$path" checkout -q --detach "$rev"
  test "$(git -C "$path" rev-parse HEAD)" = "$rev"
}
