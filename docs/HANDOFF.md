# Continuing MangaPad+ after Stage 22

Start with the [v1.1.0 tree](https://github.com/aloadir/MangapadPlus/tree/v1.1.0), [release notes](STAGE22.md) and [device guide](TESTING.md). Resolve the exact revision with `git rev-parse 'v1.1.0^{commit}'`. Compare it with main before editing. Use a separate branch for the next requested change.

## Evidence and constraints

- The owner uses Debian 13 and GitHub Actions. The device is iPad2,1 on iOS 9.3.5. Keep the iOS 9.0 target, ARMv7, existing package identifier and data path. Test upgrades in place. Never commit logs, private documents or backups.
- [RC.1](STAGE21.md) exercised 13 sources on the device. [RC.2](STAGE21.1.md) corrected title parsing and added a focused diagnostic. The owner completed two six-source runs and confirmed the title fixes. Completion counts alone do not establish success for every request.
- [RC.3 build 43](https://github.com/aloadir/MangapadPlus/commit/9f36802e2ff9901435dc5eca609d45ee835d88ed) passed the owner's checks for seven language choices, persistence, removal of source labels, English logs and existing data. Build 44 changes version metadata only in the installed app. Final package installation still requires physical confirmation.
- Keep all 13 catalogs supported. Cubari handles links. No new providers are planned. Preserve stored preferences. A temporary failure or partial diagnostic result is specific to that test. Routine tests skip verified sources. Use all enabled sources for final regression. Keep technical messages in English and avoid sharing optional title data.

## Working map

- `app/core/MPCore.m` handles state and backups. `MPSources.m`, `MPProbe.inc` and `MPDownloads.m` handle provider preferences, diagnostics and offline files. Check provider fixtures in tests before changing parsers.
- `app/ui/MPReader.m` manages reading, PDF zoom and page pairing. Preserve uniform zoom between pages and two-page mode in both orientations. Verify large PDFs on hardware. The browser transfer page is `app/transfer.html`.
- Keep English and Portuguese strings in the existing helper calls and the other five tables in `app/locales`. Run `python3 -m unittest discover -s tests` and review skips.
- The build workflow is `.github/workflows/stage1.yml`. Update its branch filter for the next stage. Set MP_LIVE and MP_FINAL_REGRESSION according to scope. Review live sample warnings separately from job status. Use GitHub Actions to build and verify the signed package. The 1.1.0 publishing workflow is a one-time promotion from 1.0.0.
- Before another release synchronize version strings in app/main.m, MPHTTP.m, MPSettings.m, MPDiagnostics.m, tools/bundle.py, build and Debian scripts, tests and artifact names. Keep both existing guides current. Obtain a new release instruction before publishing.

## Starter prompt

Read docs/HANDOFF.md, inspect the current branch and compare it with v1.1.0. Summarize differences, device constraints and test coverage. Wait for the next feature request before editing.
