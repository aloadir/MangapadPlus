# Stage 16 · 1.1.0-beta.1

The beta keeps the existing source list and data directory. Back up /var/mobile/Documents/MangaPadPlus, extract the [ARMv7 build](https://github.com/aloadir/MangapadPlus/actions/runs/52673491901) artifact and verify SHA256SUMS before installing the .deb over the current app with Filza. Settings shows 1.1.0-beta.1. Debian uses 1.1.0~beta.1 so the final 1.1.0 will upgrade it.

## Device checks

- [ ] Open Settings → Sources → MangaDex → Test search and reading. Repeat with Weeb Central, MangaLivre and MangaRead.
- [ ] Choose first, middle and last pages. Check the decoded count, image formats, size and elapsed time.
- [ ] Start a full chapter and stop it partway through. Run again to completion. Confirm that the decoded count reaches the chapter total.
- [ ] Turn off Wi-Fi and run a test. Check the error and timestamp, reconnect and retry. Reopen the app and verify that the recent failure remains visible after success.
- [ ] Check downloads, library, groups, reading progress, PDF zoom and Wi-Fi transfers.

## Testes no iPad

- [ ] Abra Ajustes → Fontes → MangaDex → Testar busca e leitura. Repita com Weeb Central, MangaLivre e MangaRead.
- [ ] Escolha Primeira página, meio e fim. Confira a contagem de páginas, os formatos, o tamanho e o tempo.
- [ ] Escolha Baixar e verificar o capítulo inteiro. Toque em Parar teste durante o processo. Repita até concluir e confira a contagem.
- [ ] Desative o Wi-Fi, execute o teste, confira o erro e o horário. Reconecte e teste de novo. Reinicie o app e confira o histórico.
- [ ] Confira downloads, biblioteca, grupos, progresso, zoom em PDF e transferência por Wi-Fi.

The app searches for One Piece, falls back to the first result and selects the first internal chapter in the returned list. A full check uses network data for the cover and every page. It decodes one page at a time and creates no offline chapter. Bytes include the cover and downloaded page bodies. The total time includes decoding. Per-operation timings reflect the latest requests, including cache hits. History retains the five most recent failed tests per source. Cubari continues to use direct links.

## Source evaluation

[Candidate checks](https://github.com/aloadir/MangapadPlus/actions/runs/52673953426) run separately on Linux. These are advisory. A green job means the checks ran. Catalog links alone cannot establish ranking or search accuracy. A fixed series tests chapter access independently of search. HTML readers get three sample checks followed by all remaining pages for chapters of at most 40 pages if the samples pass. The JSON probes for Atsumaru and MangaBall cover catalog access only. The runner stops accessing a host after an explicit refusal. Only measurements are reported.

- Stage 17 candidates are Manga Demon, MangaHub and MangaFreak.
- Stage 18 candidates are MangaKatana, Atsumaru and MangaBall. Verify Brazilian Portuguese coverage on MangaBall.
- Stage 19 covers remaining compatibility work and regression checks.
- Stage 20 targets stable 1.1.0.

Before enabling a source by default, verify search and both feeds, cover decoding, series and chapter listings, full downloads, offline reopening, library updates, two-page mode and memory use on the iPad 2.

### First results from GitHub Actions

| Candidate | Observation |
| --- | --- |
| MangaFreak | Dandadan search and latest links returned. Found 263 chapter links. Decoded the cover and 27 of 27 pages from one chapter. The homepage still needs validation as a Popular feed. |
| MangaKatana | Search and listing links returned. Found 185 chapter links and 38 image URLs. Both the cover and the first image returned HTTP 403. |
| Manga Demon, MangaHub, Atsumaru, MangaBall | First catalog request returned HTTP 403 for each. Further checks stopped for each host. |

These results describe the runner network. Device access, offline reading and iPad memory limits still need validation.
