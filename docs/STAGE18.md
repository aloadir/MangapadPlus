# Stage 18 · MangaPad+ 1.1.0-beta.5

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52806599928/artifacts/18263079657) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52806599928)

## Teste no iPad

MangaKatana e Atsumaru usam inglês. MangaBall oferece inglês e português do Brasil, um idioma por vez. As três fontes são experimentais e começam desativadas.

1. Feche o app e faça uma cópia de segurança de /var/mobile/Documents/MangaPadPlus. Extraia o ZIP e instale o .deb pelo Filza sobre a versão atual. Confira a versão em **Ajustes** e verifique a biblioteca, os downloads e o progresso.
2. Em **Ajustes → Fontes**, ative as três fontes. Em **MangaBall → Idioma do capítulo**, escolha o idioma que prefere testar primeiro.
3. Em **Ajustes → Diagnóstico e registros**, ative **Registros detalhados**. Incluir títulos é opcional. Execute **Teste completo de compatibilidade** pelo Wi-Fi. O teste pode baixar capítulos inteiros e tentar até três séries por fonte. O teste de catálogos experimentais verifica apenas a listagem.
4. Confira os resultados por tentativa. Exporte MangaPad-report.txt com os filtros em **Todos**. Revise antes de compartilhar. Depois, desative os registros detalhados.
5. Em **Explorar**, confira as capas em **Todas as fontes**. Troque o idioma do MangaBall, pesquise uma série disponível nesse idioma e atualize a lista de capítulos. Se um capítulo falhar, pressione e segure a linha e escolha **Diagnosticar capítulo**.

## iPad check

MangaKatana and Atsumaru use English. MangaBall supports one chapter language at a time, English or Brazilian Portuguese. All three are experimental and disabled by default.

1. Close the app, back up /var/mobile/Documents/MangaPadPlus and install the extracted .deb over the existing version with Filza. Verify the version, library, downloads and progress.
2. Enable the three providers in Settings. Choose a chapter language under MangaBall.
3. Enable detailed logging and run the full compatibility test on Wi-Fi. Title logging is optional. The test can download whole chapters and try up to three series per source. The experimental catalog check covers listings only.
4. Inspect the attempts, select all log filters, export MangaPad-report.txt and review it before sharing. Turn detailed logging off afterwards.
5. Check covers in the combined catalog. Switch MangaBall to the other language, search for a translated series and refresh its chapter list. Long-press a failing chapter to diagnose that specific edition.

The native test suite uses simulated responses for repeatable checks of search, browsing, chapters, downloads and offline reopening. Live network checks depend on site availability, access rules and the network used. Keep a source disabled if it repeatedly refuses requests.

## Beta 5 checks

[Live site checks](https://github.com/aloadir/MangapadPlus/actions/runs/52806599855) and the native test run showed HTTP 403 for Atsumaru and MangaBall catalogs. One native MangaKatana search reached the cover request (HTTP 403), and two searches produced no usable results. The independent check found 185 chapter links and 38 page URLs on a sample series, but the image requests returned HTTP 403. All three passed simulated offline reopening. Device testing is pending.

Na rede do GitHub, Atsumaru e MangaBall recusaram o acesso ao catálogo. MangaKatana recusou imagens e duas buscas não deram resultados utilizáveis. As três fontes passaram no teste offline com dados simulados. Falta confirmar o funcionamento no iPad.
