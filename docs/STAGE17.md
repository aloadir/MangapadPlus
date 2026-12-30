# Stage 17 · MangaPad+ 1.1.0-beta.3

[Download the ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52778668695/artifacts/18253955844)

The owner confirmed beta.2 log persistence after restarting. The iPad also returned catalog entries for all six candidates. Stage 17 adds three opt-in English sources. Existing settings and the stable release are unchanged.

## Teste no iPad

1. Faça uma cópia de segurança de /var/mobile/Documents/MangaPadPlus. Extraia o ZIP da compilação ARMv7 e instale o .deb sobre a versão atual pelo Filza.
2. Em **Ajustes → Fontes**, ative MangaFreak, Manga Demon e MangaHub. As três fontes vêm desativadas.
3. Em **Ajustes → Diagnóstico e registros**, ative **Registros detalhados** e toque em **Testar todas as fontes ativas**. Essa opção testa busca, capa, capítulos e páginas. **Testar fontes experimentais** continua verificando apenas os catálogos.
4. Abra cada fonte em Ajustes e use **Testar busca e leitura → Baixar e verificar o capítulo inteiro**. O teste não salva o capítulo em Downloads.
5. Em **Explorar**, confira Populares e Recentes. Pesquise os títulos da tabela em cada fonte e em Todas as fontes. Compare a primeira e a última página com o capítulo no site. Anote quantas páginas aparecem.
6. Adicione uma série à Biblioteca. Baixe um capítulo pelo menu de capítulos, desligue o Wi-Fi e reinicie o app. Confira a leitura offline, a página salva e o modo de duas páginas. Reconecte, atualize a Biblioteca duas vezes e confira se há duplicatas.
7. Desative os registros detalhados e deixe os filtros em **Todos**. Use **Compartilhar por Wi-Fi** em uma rede confiável e envie o arquivo MangaPad-report.txt junto com os resultados. Veja o [guia de registros](STAGE16.1.md).

| Fonte | Título de teste | Busca | Capa | Capítulos | Páginas | Download | Offline |
| --- | --- | --- | --- | --- | --- | --- | --- |
| MangaFreak | Dandadan | | | | | | |
| Manga Demon | Absolute Sword Sense | | | | | | |
| MangaHub | Dandadan | | | | | | |

## English test guide

Enable each provider in **Settings → Sources**. Run **Test all enabled sources**, followed by the full test under each source. The experimental batch remains a catalog-only check. Use the titles above to test individual and combined search, covers, Popular, Recent, chapter order, first and last pages, and two-page mode. Save a chapter through Downloads and reopen it offline after restarting. Verify progress, library refresh, update deduplication and the original four providers. Disable a source and confirm its results disappear from combined searches.

MangaFreak uses its featured homepage selection for Popular. The new providers read image references exposed by the returned HTML. A successful full test confirms decoding of every listed image. It cannot detect content omitted by the source. Check the actual end of the chapter, especially on MangaHub. If a provider fails, include its name, series, chapter, page count and the unfiltered diagnostic report.

## Automated results

The [native integration run](https://github.com/aloadir/MangapadPlus/actions/runs/52778668695/job/163361628205) passed live search, series, chapter list, cover and sample image checks for all three new providers and the four existing working providers. Local TLS fixtures exercised both catalog modes, combined search, response parsing, downloads and offline reopening with the provider disabled. The Linux live image check uses Pillow. Rendering on iOS and complete real chapter downloads remain device checks.

The [separate Python check](https://github.com/aloadir/MangapadPlus/actions/runs/52778668745) decoded 27/27 images from a MangaFreak chapter. Manga Demon and MangaHub refused that check's initial Popular requests with HTTP 403. The native test starts with search. Verify Popular and Recent independently on the iPad.
