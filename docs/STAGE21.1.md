# MangaPad+ 1.1.0-rc.2 · build 42

[ARMv7 package](https://github.com/aloadir/MangapadPlus/actions/runs/52872376717/artifacts/18291796892) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52872376717) · [Previous baseline](STAGE21.md)

## Testes no iPad

1. Feche o app e faça uma cópia de segurança de `/var/mobile/Documents/MangaPadPlus`. Extraia o ZIP, confira SHA256SUMS e instale o .deb sobre a versão atual pelo Filza. Confira a versão em Ajustes.
2. Mantenha MangaDex, Weeb Central, MangaPill, MangaRead, Manga Demon e MangaBall ativas. A opção de teste respeita as fontes desativadas. As demais podem continuar ativas.
3. Em Ajustes → Diagnóstico e registros, ative Registros detalhados e Incluir série online e capítulo nos registros. Execute **Teste completo de compatibilidade → RC.2 · seis fontes**.
4. Ao chegar a 6/6, permaneça nessa tela por 15 segundos para registrar a memória. Repita uma vez sem reiniciar o app e aguarde mais 15 segundos. Exporte MangaPad-report.txt com todos os filtros em Todos. Revise antes de compartilhar.
5. Em Explorar, confira se os títulos aparecem sem sufixos de capa, prefixos promocionais, contadores ou duplicações. Confira a biblioteca, os downloads e o progresso após reiniciar.

## iPad checks

Back up the data directory above. Verify the extracted package and install over RC.1. Leave the six listed sources enabled. Enable detailed logs and series and chapter names. Run **Full compatibility test → RC.2 · six sources** twice in one session. Stay on the diagnostics screen for 15 seconds after each completion to capture the delayed sample. Export and review the report with all filters set to All. Inspect catalog titles and check saved data after restart.

## Changes and evidence

- RC.1 completed 390 offline pages across 13 sources. Nine passed and four were partial. The three search issues led to fixes for Weeb Central cover labels, MangaRead promotional text and Manga Demon truncated titles. MangaRead headings are paired by series ID. MangaPill now checks for duplicated cover labels. Unknown markup remains -5, empty results are -18 and a missing ID on the first page is -19.
- MangaBall supplied page lists but the first image returned 403 on two RC.1 attempts. The third series completed. RC.2 records failed page number and operation without storing the image URL. The restriction remains possible.
- MangaDex reporting now uses at most two of five connections and a five-second timeout per report. Detailed logs separate queue time from transfer time and identify report requests. RC.1 lacked the labels needed to attribute its 522 responses conclusively.
- The RC.2 run passed native, package and browser checks. Live search, covers and sampled reading passed for five sources. MangaBall returned catalog HTTP 403 on the runner. Three simulated Linux download and reopen rounds cleared their temporary files. Resident samples were 41,384, 41,456 and 41,536 KiB. Physical-device recovery remains unverified.
- This candidate leaves the full 13-source option available. No stable release has been published by this stage.
