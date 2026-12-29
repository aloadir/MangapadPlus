# MangaPadPlus

[![Stage 14 - iPad 2](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml/badge.svg)](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml)

MangaPadPlus 0.14.0 targets a jailbroken iPad 2 running iOS 9.3.5. The app opens Browse when the library is empty and Library when it has saved series, imported files or pinned folders. The interface is available in English and Brazilian Portuguese.

## Stage 14 · Wi-Fi controls and reader stress tests

The transfer page counts sent, pending, skipped, stopped and failed files. **Stop all** interrupts the current request and cancels the waiting queue. Finished uploads stay on the iPad. **Clear finished** removes sent, skipped and stopped rows from the browser. Failed items keep their retry buttons. Folder uploads ignore hidden paths and __MACOSX directories.

GitHub Actions exercises 40,000 deterministic actions through the navigation methods shared with the app in MPReaderNavigation.inc. The test substitutes scroll views and simulated callbacks for UIKit. It covers taps, sliders, rotation, chapter transitions, delayed reflows and blanks. Gesture feel, render quality and real memory pressure still require an iPad.

## Stage 13 · Reliability

Routine progress saves capture a snapshot and write it on a serial background queue. Closing the reader or suspending the app drains pending writes. A memory warning unloads neighbouring spreads at rest. The Updates screen counts library checks and new chapters. If every request fails, the last successful check stays unchanged so reopening the app can retry.

## Stage 12 · Chapters and reading progress

Hold a chapter or swipe left and choose **Actions** (**Ações**). Set its read status individually, or choose **Marcar como lidos até aqui** or **Marcar como não lidos até aqui**. Confirm the entry count. The range includes the selected release and earlier chapters in the current edition and language filter. With all languages visible, earlier translations are included. Publisher links are skipped. A completed chapter marked unread restarts at page one. Partial positions are retained.

The sort button remembers the display order per series. Continue moves forward from a completed chapter. Automatic batches choose one translation per chapter, preferring the current language and group. Next 5 and Next 20 start at the reading position. All unread includes earlier gaps. Manual selection remains available. Local grouped files have previous and next volume controls. Pull down to refresh Browse, Library, Updates or a chapter list.

## Roadmap

- Stage 15 is final validation, documentation and release 1.0.0.

## Stage 11 · Native PDF zoom

Version 0.11.1 adapts [MangaPad’s MRSpreadView](https://github.com/aloadir/MangaPad/blob/main/App/MRReader.m) and [full-page renderer](https://github.com/aloadir/MangaPad/blob/main/App/MRPDF.m). UIKit handles pinch and pan. When zoom settles above 1.2×, only the current spread requests higher-resolution pages. Each replacement uses the original margin crop and keeps the same view bounds. Panning reuses that image. Leaving the spread releases the higher-resolution copies.


Pinch or double-tap in a paged PDF to set one magnification for the open document. Turn pages, jump with the slider or rotate the iPad to keep that scale. Each new page or spread starts at the top, horizontally centered. Double-tap while magnified to return to automatic sizing. Choosing a different PDF sizing option also resets manual zoom. Closing the reader clears magnification and keeps the saved sizing option. Vertical scrolling is unchanged.

### Device checks

- On page 38 of a large PDF, pinch to about 2×. Advance, change to 3× and return to page 38. It should now show 3×.
- Jump ten pages ahead and back. Rotate and repeat in both two-page directions. Try a wide page and a virtual blank.
- Reset with a double-tap. Check the next page, another PDF and a CBZ. Check whether delayed rendering still changes page size or sharpness independently of turning pages.

## Stage 10 · Two-page reading

Select a two-page direction with **🕮** in portrait or landscape. Use **Blank page** (**Página em branco**) to insert a virtual sheet before the first displayed page or between two pages. Tap the same button to remove a blank or clear all blanks for this file or chapter. A blank is almost white, matches its partner's size and never changes the source, page count or slider. Blanks without a suitable partner stay hidden. Single-page modes ignore the saved blanks.

Page 1 stands alone by default. Use **Pair pages 1 and 2** in the reading mode menu to change the series alignment. Pages wider than 1.05 times their height stand alone. The reader waits for a swipe to finish before rearranging newly detected wide pages. It prioritizes visible pages, prepares up to three spreads ahead and two behind, and limits the decoded cache to 56 MiB. A memory warning clears the cache and limits loading to nearby views.

### Device checks

Import **Pairing-check.cbz** from the build artifact. With default alignment and no blanks, the reading order is **1 · 2–3 · 4–5 · 6 · 7–8 · 9 · 10 · 11–12**. Pages 6 and 10 are deliberately wide.

- Insert a blank between 2 and 3. Check that 2 shares its spread with a blank and 3 pairs with 4. The counter still uses 12 pages.
- Rotate, zoom, restart, and check the blank again. Open another file to check isolation.
- Remove all blanks. Try a blank before page 1, both directions, and then single-page and vertical modes.
- Jump around with the slider, revisit a wide page and reach the end screen. Test online chapters, downloads and PDFs too.

## Stage 9 · Library and groups

**Library** shows saved series and pinned iCloud folders under **Series**. **Imported files** shows books and folders in Manga, plus one item for loose images. Hold a cover to manage it. The badge counts unread chapters in Updates. **Continue reading** opens the latest available reading position.

- **Group files → Choose files** moves selected loose files into a new or existing folder.
- **Group files → Group by name** suggests groups of at least two matching books or a single book matching an existing folder. Review the counts, deselect unwanted groups and confirm before moving.
- Open a group to see reading progress, continue a book or use **Edit group**. Ungroup moves contents back to Manga and removes only the empty folder. Conflicting names receive numbered suffixes. Unsupported or hidden items can block ungrouping.
- **Files → iCloud Drive** lets you pin a folder to Series. Unpinning leaves the folder in iCloud.
- Use the app's grouping and rename actions to preserve path-based progress. Moving files independently through Filza or the PC transfer page can leave old paths in reading history.

### Device checks

Try a partly read book, group it, rename the folder, restart and continue. Ungroup with a duplicate filename and verify both files remain readable. Check both interface languages, covers, image sequences, PDFs, CBZs, offline downloads and online series.

## Stage 8 · Wi-Fi transfer

Connect the PC and iPad to the same trusted Wi-Fi network. Open **Files → Send files from your PC** on the iPad. Enter the complete HTTP address shown on screen, including the port, in a desktop browser. The server uses the first free port from 8080 through 8089 on the Wi-Fi interface.

**Access is password-free and unencrypted.** Anyone who can reach this address can list, upload, rename or delete local books and folders during the session. Use disposable copies for deletion tests. Leave the screen to stop sharing. Switching apps stops the server and returning to this screen starts it again.

Choose files or a folder, or drag them into the page. Files go into the current folder under **On this iPad**. The queue sends one file at a time, preserves subfolders containing supported files and shows failures by name. Choose **Replace**, **Keep both** or **Skip** for duplicate names. A replacement is committed after receipt and validation. The server reserves 30 MiB of free space.

### iPad checks

- Confirm Settings has one Theme row and that the accent is selectable inside it.
- Send a folder with nested CBZ, PDF and image files and an unsupported CBR. Reopen supported files under On this iPad.
- Check progress, remaining space, duplicate choices, retry, folder creation, rename and confirmed deletion using copies.
- Stop mid-transfer, verify the incomplete file is absent and refresh the browser to confirm access has stopped. Reopen the transfer screen and retry.

## Stage 7 · Appearance and language

Open **Settings → Theme** to preview a combination. **Cancel** discards the preview. **Apply** saves both choices and returns to Settings. Reading backgrounds remain independent.

### iPad checks

- Try all three themes and six accents. Rotate the preview, cancel a change, then apply another and restart.
- Check tab titles, Popular and Latest, alerts, read and downloaded chapters, and file details in both interface languages.
- Check storage decimals, update times and chapter dates after switching languages. Confirm the chapter filter still selects the intended language.
- Reopen a series and verify its reading position and background.

The owner verified the PDF fixes on iPad 2 with version 0.11.1.

## Stage 6 · PDF reader

Use **Files** to open a PDF locally, from iCloud Drive or through Open In. Imported PDFs appear under On this iPad. Select multiple documents in the iCloud browser to import a batch. Each file has its own reading position, layout and background. Password-protected files are unsupported.

The reader uses Core Graphics for text, vector art, rotated pages and complex scans. The JPEG shortcut is limited to uncomplicated full-page RGB or grayscale images. For paged PDFs the base render reserves up to 1.8 million pixels before cropping. The intended pinch range is 1× to 4× the fitted page. Double-tap the center to zoom in or restore the selected fit. The second pass renders the entire page with a 2048-pixel limit on the longer side. Detail at high magnification depends on the original scan and this limit. The app caches slow renders in the temporary cache and reopens documents periodically to limit memory use. Clearing the cache keeps the source PDF and progress.

In paged modes the **PDF** button remembers a sizing choice per document. The default removes near-white outer margins with a safety gap. Whole page keeps the original borders. Fit width matches the page width to the display and allows vertical scrolling. Fill screen enlarges the page until both dimensions cover the display, with panning to reach the edges. On tall pages these two can match. The file itself is unchanged. A visible page takes priority over background requests. Cached pages can load without parsing their content streams again.

### PDF device checks

1. Open the included **Reader-check.pdf** from Filza and check the cover, upright page numbers and all 16 pages. Page 3 has a green bar. Page 4 should still read upright. Page 5 is grayscale. Page 6 has invisible OCR. Page 7 has no border. Page 8 has an orange grid. Pages 9 and 10 have real PDF text in two columns. Zoom to 4× and pan between columns to check the type stays aligned and becomes sharp. Page 11 has a deliberately wide white frame. Compare Trim blank borders with Whole page.
2. Rotate, zoom, try both paired directions, automatic backgrounds and vertical reading. Stop on page 13, restart and reopen the same copy.
3. Try a scanned manga and a text-heavy PDF offline. Compare cold and repeat page turns, then clear the cache and reopen. Try a password-protected PDF and confirm a localized message.

## Stage 5 · Personal files

Open **Files → On this iPad** to browse `/var/mobile/Documents/MangaPadPlus/Manga` and its subfolders. CBZ and ZIP books open directly. For loose JPEG, PNG, GIF, WebP, BMP and TIFF images, use the folder reading action or tap a specific image to start there. Only downloaded images participate in a folder sequence.

**iCloud Drive** browses CloudDocs in place. Tap a cloud placeholder to download it. If the folder is unavailable, check the iCloud account or try **Import file…**. The picker and **Open in…** copy a readable book or image into Manga and open that copy. Duplicate names get a numbered suffix. The Files tab shows recent local reading from the shared history. Wi-Fi transfers and groups share the same Manga folder.

In **Files → iCloud Drive**, open a folder and tap **Select**. Choose multiple books or images, then tap **Import**. Copies go to **On this iPad** one at a time. Cancel stops further copies and keeps completed ones. **Import file…** remains the single-file system picker. **Clear recents** removes only local and iCloud history entries. Reopen the same saved copy to resume. A numbered duplicate has separate progress.

### Stage 5 device checks

1. Place a CBZ and ZIP in a subfolder. Check covers, sizes, page order, zoom, rotation, paired mode, background and resume after relaunch.
2. Open a CBZ from iCloud Drive, including a cloud-only file. Import it through the picker twice and check both copies offline.
3. Use Open in MangaPad+ from another app with MangaPad+ closed and again with it running.
4. Use a folder containing 2.jpg and 10.jpg. Verify the row for 10.jpg opens that image and the folder action resumes the sequence.
5. Try an invalid archive, clear cache and verify personal files, downloaded chapters and existing library progress remain intact.

## Stage 4 · Offline reading and updates

- Open **Library** online once after upgrading and let covers load. Scroll through long lists. Saved thumbnails stay available after a restart or cache clearing. Tap **In library** on a series to remove its library entry. Downloads and progress remain.
- **Settings → Storage → Downloaded chapters** shows saved and partial page sizes. Temporary files and estimated RAM appear separately. Clear cache is disabled when there is no temporary data.
- In **Downloads**, tap **Delete…** or hold a chapter to start selection. Select one or more rows, then confirm the count and size. The action removes the selected files and cancels selected transfers.
- On a series, swipe a chapter to download it, or tap **Download…** for manual selection, the next 5 or 20 unread entries, or all unread entries. Batches follow the current language filter, oldest first. Publisher-only links and existing jobs are skipped. MangaDex quality is captured when queued.
- Open **Library → Downloads** or **Updates → Downloads** to monitor progress, pause or resume the queue, retry failures and see stored chapters grouped by series. Tap a waiting chapter to cancel, tap a failed chapter to retry, or swipe to remove with confirmation. The queue survives restarts. Keep the app open for large transfers because iOS limits background time.
- Saved chapters open directly from Downloads without a network connection, including after a source is disabled. The regular reader prefers completed local copies. The library retains its last saved chapter list. Clearing cache leaves downloads and partial transfers alone.
- **Updates → Check now** checks the selected edition of each saved series from enabled sources. The first successful check establishes a baseline. Subsequent checks use the newest 50 MangaDex releases by date or up to 500 recent IDs per other edition. The list holds 300 entries. Clear removes notifications and keeps baselines. Settings → Reading controls automatic checks when the app becomes active after three hours.

## Appearance and storage

Settings → Appearance offers Light, Dark gray and Black with six accent choices. Settings → Reading → Reading background controls the page margins independently. New installs use Automatic, upgrades keep Black. Changing appearance reloads the tabs. Settings → Storage → Clear app cache clears transient metadata, in-memory cover images and temporary files. The description shows temporary file bytes and a separate RAM estimate based on decoded covers and source response sizes. iOS may keep displayed images in memory. Saved lists, books, downloads, settings and progress are retained.

## Reading preferences

Tap the center of a page. At the top right, **░** selects Black, White, Automatic or the Settings default for this series. Automatic checks 64 grayscale samples along each edge. A majority of light samples gives a white margin, with ties going to black. In a spread, each page controls its own top and bottom and its outside margin.

Use **🕮** beside it for the reading mode. Choose **Two pages · Right to left** or **Two pages · Left to right**. Both modes display pairs in portrait and landscape. The first page appears alone by default. Open the menu again and choose **Pair pages 1 and 2** to change the alignment. Wide images stay on their own.

Each series remembers its mode and alignment separately for each source. Settings supplies the default for new series.

## Test on the iPad

1. Install the package with Filza. Open **MangaPad+**. Confirm all five tabs appear in portrait and landscape.
2. In Browse select MangaDex, search for a title and open a cover. Verify the description expands, chapters load and language filtering works. Add the series to Library.
3. Open a chapter. In right-to-left mode tap the left edge to advance. Swipe back, pinch to zoom and double-tap the center. A single center tap toggles the controls. Check the slider, then rotate and confirm the same page remains visible.
4. Try left-to-right mode and vertical scroll. In vertical mode the right edge scrolls down. Check a tall page, a slow page and the end-of-chapter button. Switch chapters. Close the reader partway through a chapter, close the app, reopen Library and tap Continue. Finished chapters reopen at the start.
5. Change Settings to Português (Brasil). Check Explorar, individual source tests and the global search. Disable a source and verify that it disappears from the next global search. Repeat the cover and chapter check for every provider you use. For errors, record source, title, chapter, language, exact message and the last successful step.
6. Open All sources without a query. Check Popular and Latest before switching sources. Expect up to four titles per source in portrait and five in landscape. Check See all, switching back, disabled sources and refresh after reconnecting.
   With all four stable catalogs enabled, search for Dandadan in All sources first. Compare with MangaDex, then switch back to All sources. Repeat after opening Browse offline and restoring Wi-Fi. Verify that the MangaDex result appears on the first connected search.
7. To compare editions, save a series, open an unsaved edition from another provider, tap Editions and link it to the saved series. Use Editions on the saved series to switch back. Progress should stay separate.
8. Open a chapter in portrait, select each two-page direction and check that pages 2 and 3 stay paired through rotation to landscape and back. Check alignment, zoom, wide images, rotation and the last unpaired page. Pick vertical scrolling for a second series. Restart the app and verify both choices and progress in each series.

9. Queue several chapters. Pause, force close and reopen. Resume and check that progress continues. Retry a failure. Turn Wi-Fi off, relaunch, open Downloads and read the first and last pages of a saved chapter. Clear cache and reopen it. Confirm that deleting one chapter retains the other chapters and progress.
10. Check updates twice. Confirm the first successful scan sets the baseline and repeated scans create no duplicates. Verify a new release appears once, opens the right series and clears the badge when viewed.

Chapter lists for saved series survive a network outage. Chapters without a saved copy require network access. A list or cover loading does not verify chapter images. Reader layout tests exercise the shared C geometry with 40,000 randomized actions and check that a deliberately broken mapping fails. Actual touch handling, rotation, ImageIO decoding and memory use need device testing.

## Sources

| Source | Key | Catalog | Page delivery |
|---|---|---|---|
| MangaDex | md | Public API | At-home image list with data saver |
| MangaFire | mangafire | Website JSON | Chapter images |
| BRScans | brscans | Brazilian Portuguese JSON | Translated images where available |
| Weeb Central | weebcentral | HTML search and feed | Long-strip image elements |
| MangaFox | mangafox | HTML search and directory | Mobile viewer |
| MangaHere | mangahere | HTML search and directory | Mobile viewer |
| MangaPill | mangapill | English HTML | Chapter page images |
| MangaLivre | mangalivre | Brazilian Portuguese HTML | Numbered pages |
| MangaRead | mangaread | English HTML | Reading content images |
| Cubari | cubari | Browse → Cubari, paste a gist or catbox link | Direct HTTPS page arrays only |
| Mangago | mangago | HTML search and lists | Directly available, unprotected image elements only |

MangaDex, Weeb Central, MangaLivre and MangaRead passed device testing. They and Cubari link import are enabled on new installs. MangaPill is experimental. MangaFire, BRScans, MangaFox, MangaHere and Mangago are marked unavailable based on device tests and remain available for manual retesting. Existing switches are preserved. All sources tries every enabled catalog even after a recent error. Popular and Latest show one row per responding catalog in source priority order. Tap **See all** for the full source list. Title searches retain all results. Cubari accepts links only.

Enable a catalog and tap Test search and reading to check a sample search for One Piece, details, cover, chapters, page list and decoding at the beginning, middle and end. A missing sample or a single blocked chapter can fail this test. Cubari is separate from search. Open a supported link and tap Add to library to save the series.

The core job tests local fixtures first. MP_LIVE=1 also runs independent live probes with the same providers and Pillow decoding on Linux. Each probe uses a temporary directory. The job summary shows the last stage and error code. Remote failures are advisory. Test actual image decoding, appearance, cache clearing and memory use on the iPad. A successful search alone does not establish reader compatibility. Browser checks and unavailable chapters must be shown explicitly in Stage 3.

Call the manager on the main queue. A nil source searches all enabled providers, up to three at a time. A source ID searches one catalog. Results arrive independently. Keep a separate page number and hasMore flag for each provider. Catalog pages start at 1. Reader pages start at 0. The shared HTTP worker allows five transfers at once and applies per-host pacing. Site metadata expires after three minutes.

The initial language preference is Brazilian Portuguese and English on MangaDex, Brazilian Portuguese on BRScans, Brazilian Portuguese on MangaFire with a selectable language, and English on the remaining sources. The display order follows the table until customized. Link alternative series explicitly. Select an edition by its qualified series ID and keep chapter progress separate, even for equal titles or chapter numbers. Disabling a source keeps saved choices.

## Core modules

- **MPSources** manages providers, individual and global searches, preferences, connection checks and manual alternatives.
- **MPRoutes** builds website-specific requests. **MPParse** reads JSON and HTML with libxml2. The parser never runs remote scripts.

- **MPCore** holds JSON-compatible series and chapter records, numeric chapter ordering, next-chapter selection, settings and file-backed state. Call store methods on the main queue. Call changed after editing state and flush on backgrounding.
- **MPZip** reads stored and deflated image entries, including ZIP64. Entries are read on demand. Names are never extracted to the file system.
- **MPHTTP** schedules curl multi transfers on one worker, with lower priority numbers served first. Replies return on the main queue. A cancelled task suppresses its reply.
- **MPDex** reads the public [MangaDex API](https://api.mangadex.org/docs/). Search and feed return one page at a time. Advance the offset by received, including discarded entries, and stop at total or 10,000. External chapters stay marked for the UI. Show MangaDex and scanlation credits when displaying results.
- **MPPages** loads individual images, image folders, comics archives or MangaDex chapters. Prepare before reading a zero-based page. MPPDFPages renders local PDFs on a serial background queue.

## Linux integration tests

The core job runs `bash tools/host.sh` and `bash tools/linux.sh` in its own fresh Ubuntu 24.04 checkout. Keep this separate from the iOS build because the native and cross-compilation jobs configure different copies of the dependencies. GNUstep runs the same Objective-C sources with ARC. The MP_TEST flag redirects every curl connection to a local TLS 1.3 fixture and disables proxies. The fixtures exercise six additional providers through search, details, chapter lists and image bytes, plus failure isolation and saved preferences. The MangaDex fixture verifies certificate rejection, language filters, chapter parsing, server refresh, image reports and HTTP errors without contacting live services. Release builds omit the test routing.

## Build with GitHub Actions

1. Open [Stage 14 - iPad 2](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml). Choose **Run workflow** on **stage-14** if a build is needed. Changes to the app, tools, tests or workflow on stage-14 also start a build.
2. Open a successful run and download **MangaPadPlus-stage14-armv7** under **Artifacts**. Extract the ZIP. It contains the Debian package, SHA256SUMS and diagnostic reports. On Linux, run `sha256sum -c SHA256SUMS` in the extracted folder to check the package.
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

The setup script checks out only iPhoneOS9.3.sdk from xybp888/iOS-SDKs and repairs a copy under build/. Keep the SDK and compiler outputs out of Git. Clang 18 targets armv7 with a minimum iOS version of 9.0. The host linker is cctools ld64 with libdispatch and libtapi. The build scripts pin dependency commits. The specified curl snapshot identifies itself as 8.24.0-DEV.

The tests exercise synthetic SDK stubs, package metadata and rejection of incompatible binary reports. The final job separately extracts the real gzip package, compares the executable, checks the architecture, PIE flag, OS versions, SHA-1 code directory and unavailable imports, then uploads dist/. A successful build cannot confirm UIKit behavior on the iPad.
