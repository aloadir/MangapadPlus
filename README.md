# MangaPadPlus

[![Stage 1 - iPad 2](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml/badge.svg)](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml)

Stage 1 tests the build for a jailbroken iPad 2 on iOS 9.3.5. Opening **MangaPad+** should show an empty, light gray window. There is no library, file handling, network request or reader yet.

## Build with GitHub Actions

1. Open [Stage 1 - iPad 2](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml). Choose **Run workflow** on **main** if a build is needed. Changes to the app, tools, tests or workflow on main also start a build.
2. Open a successful run and download **MangaPadPlus-stage1-armv7** under **Artifacts**. Extract the ZIP. It contains the Debian package, SHA256SUMS and diagnostic reports. On Linux, run `sha256sum -c SHA256SUMS` in the extracted folder to check the package.
3. Transfer the .deb to the iPad, install it with Filza and open **MangaPad+**. Check that the app stays open and rotates. Report the run number and any launch or installation error.

The test package uses `io.github.mangapadplus`, installs under `/Applications/MangaPadPlus.app` and creates `/var/mobile/Documents/MangaPadPlus/Manga`. It leaves the original MangaPad data alone. Removal retains the new documents folder.

## Build details

Ubuntu 24.04 runs the following commands from the repository root. The first step installs system packages. A clean runner needs GitHub and Ubuntu archive access.

```sh
bash tools/host.sh
python3 -m unittest discover -v -s tests
bash tools/setup.sh
bash tools/libraries.sh
bash tools/build.sh
```

The setup script checks out only iPhoneOS9.3.sdk from xybp888/iOS-SDKs and repairs a copy under build/. Keep the SDK and compiler outputs out of Git. Clang 18 targets armv7 with a minimum iOS version of 9.0. The host linker is cctools ld64 with libdispatch and libtapi. The dependency commits are pinned in the two build scripts. The specified curl snapshot identifies itself as 8.24.0-DEV.

The tests exercise synthetic SDK stubs, package metadata and rejection of incompatible binary reports. The final job separately extracts the real gzip package, compares the executable, checks the architecture, PIE flag, OS versions, SHA-1 code directory and unavailable imports, then uploads dist/. A successful build cannot confirm UIKit behavior on the iPad.
