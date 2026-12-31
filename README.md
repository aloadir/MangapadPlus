# MangaPad+ 1.1.0

[Português do Brasil](README.pt-BR.md) · [Download v1.1.0](https://github.com/aloadir/MangapadPlus/releases/tag/v1.1.0) · [Builds](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml)

A manga, comic and PDF reader for a **jailbroken iPad 2 running iOS 9.3.5**. The package targets 32-bit ARMv7 with iOS 9.0 as its minimum version. The owner tested 1.1.0-rc.3 on the device. [Release notes and checks](docs/STAGE22.md)

## Install or upgrade

1. Close MangaPad+ and back up `/var/mobile/Documents/MangaPadPlus` before upgrading. Keep the existing installation in place. Files in iCloud remain separate.
2. Download [MangaPadPlus_1.1.0_iphoneos-arm.deb](https://github.com/aloadir/MangapadPlus/releases/download/v1.1.0/MangaPadPlus_1.1.0_iphoneos-arm.deb) and [SHA256SUMS](https://github.com/aloadir/MangapadPlus/releases/download/v1.1.0/SHA256SUMS) to the same directory. On Linux, run `sha256sum -c SHA256SUMS` there. Continue only if it reports OK.
3. Transfer the .deb to the iPad, open it in Filza and tap **Install**. If the icon is missing, respring. Open Settings in the app and check for version 1.1.0.
4. Check your library, downloaded chapters and last reading position. The package ID is `io.github.mangapadplus`. The original MangaPad uses its own directory. This package does not migrate its library.

## Read and organize

- **Library** combines online series, pinned folders and imported books. Hold a book to manage it. Use the app to rename or group volumes so it can update saved paths. Continue resumes a partial chapter or opens the next chapter after a completed one.
- **Browse** searches enabled sources. On a chapter, hold or swipe left and choose **Actions**. The read and unread range commands include the selected release and earlier chapters in the current language filter and edition, in either sort order. Check the count before confirming. Completed chapters marked unread reopen at page one.
- **Downloads** supports manual selection, the next 5 or 20 unread chapters, and all unread. Automatic batches prefer the current language and group. Wait for completion before disconnecting. Clearing temporary cache keeps books, progress and downloads. Delete downloaded chapters from Downloads to reclaim that space.
- **Files** opens CBZ, ZIP, PDF and image folders. Use iCloud Drive, Open In, or copy files to `/var/mobile/Documents/MangaPadPlus/Manga`. CBR and password-protected PDFs are unsupported. Images include JPEG, PNG, GIF, WebP, AVIF, BMP and TIFF.
- **Updates** checks saved series on demand or on opening the app after three hours. The first successful check establishes a baseline. Pull down to refresh. If all requests fail, the last successful check stays unchanged.
- **Settings** controls language, chapter languages, theme, accent, sources and reader defaults. Tap Theme to preview an accent before applying it. The interface supports English, Brazilian Portuguese, Latin American Spanish, Italian, Polish, French and German. New installations use the first supported iPad language or English.

### Reader

Tap the center for controls. Use 🕮 for single or paired pages in either direction or vertical scrolling. Use ░ for black, white or automatic margins. In paired modes, wide pages stand alone. Choose **Blank page** to adjust pairing without editing the book. These preferences survive a restart.

For PDFs, choose trimmed paper, whole page, fit width or fill screen. Pinch to zoom and double-tap to reset. Magnification carries between pages while the file is open. The sharper pass is limited to 2048 pixels on the longest side. Closing the file keeps its sizing preference.

### Transfer from a computer

On a trusted Wi-Fi network, open **Files → Send files from your PC** and enter the address shown on the iPad in a desktop browser. Drop files or folders and wait for the summary. Stop all cancels pending transfers. Clear finished only clears browser rows. Leave the transfer screen when done. **Anyone who can reach this address can add, rename and delete files while the screen is open.** The local HTTP server has no password.

### Online availability

A fresh installation enables all 13 sources. Upgrades retain your choices. The catalogs are MangaDex, Weeb Central, MangaLivre, MangaRead, MangaFreak, Manga Demon, MangaHub, MangaKatana, Atsumaru, MangaBall, MangaPill, MangaFox and MangaHere.

Cubari opens direct links. Services can change or restrict individual chapters. Use **Settings → Diagnostics and logs** to investigate. Technical logs remain in English. Review reports before sharing. Use content you have permission to access.

## Build from a clean checkout

Use a 64-bit Linux PC with internet access. On Debian 13, install Git and clone the release into a directory without spaces.

```sh
sudo apt-get update && sudo apt-get install -y git
git clone --branch v1.1.0 https://github.com/aloadir/MangapadPlus.git
cd MangapadPlus
```

From that directory, run these two commands on **Debian 13**.

```sh
sudo apt-get install -y podman
bash tools/debian.sh
```

The wrapper builds in an Ubuntu 24.04 container, mounts the source read-only and writes the package and checksum to `dist/`. For a native **Ubuntu 24.04** checkout, GitHub Actions uses these two commands.

```sh
bash tools/host.sh
bash build.sh
```

The first installs packages. The second prepares the [iOS 9.3 SDK](https://github.com/xybp888/iOS-SDKs/tree/master/iPhoneOS9.3.sdk), builds dependencies, links, signs with ldid and verifies the package. Only use the SDK if authorized. The SDK stays outside Git. Set `JOBS=1` on a memory-constrained PC. After a native build, use `bash tools/build.sh` for app-only changes.

## Test

Run `python3 -m unittest discover -v -s tests` with Pillow, Python 3, a C compiler and dpkg installed. Some checks require pikepdf or Chrome and Playwright. Use [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml) for the full suite. The core job runs GNUstep and local TLS fixtures in a separate checkout. Live site probes are advisory. The build job checks the package, signature, deployment target and imports. Manual workflow runs produce artifacts without publishing a release.

For the iPad, install over the previous version, rotate a paired spread, zoom a large PDF, restart offline and open a saved chapter. Test one Wi-Fi upload and confirm browser access ends after leaving Files. See [device checks and development history](docs/TESTING.md) for detailed cases.

## License and credits

[MIT](LICENSE) · [Third-party notices](THIRD_PARTY.md). Based on [MangaPad](https://github.com/aloadir/MangaPad) by aloadir. Catalogs and translations belong to their respective providers and contributors.
