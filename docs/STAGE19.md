# MangaPad+ 1.1.0-beta.8

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52840528230/artifacts/18277043969) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52840528230)

## Teste no iPad

1. Feche o app e faça uma cópia de segurança de `/var/mobile/Documents/MangaPadPlus`. Extraia o ZIP e instale o .deb pelo Filza sobre a versão atual. Confira a versão em Ajustes.
2. Ative MangaPill e BRScans em Ajustes → Fontes. MangaFire e Mangago foram retirados. A atualização mantém os registros da biblioteca, o progresso e os downloads.
3. Em Explorar, confira as capas em Populares e Recentes de cada fonte. No BRScans, pesquise parte de um título sem acentos e depois outro título. A busca usa o diretório publicado pelo site. Abra um capítulo e informe em que idioma aparecem os diálogos. O leitor usa as páginas padrão do site, que podem estar no idioma original.
4. Em Ajustes → Diagnóstico e registros, ative Registros detalhados e Incluir série online e capítulo nos registros. Execute Teste completo de compatibilidade → Somente fontes pendentes. Apenas as duas fontes ativas ainda pendentes entram no teste.
5. Exporte MangaPad-report.txt com todos os filtros em Todos. Revise o relatório antes de compartilhar.

## Device checks

Back up the app data and install the extracted .deb over the existing app with Filza. Enable MangaPill and BRScans in Settings. MangaFire and Mangago have been removed. Saved library records, progress and downloads are retained.

Check Popular and Recent covers for both sources. Search for two different BRScans titles, omitting accents. Search covers the site's published directory. Check the language of the dialogue in one chapter. The default pages supplied by BRScans may be in the original language.

Enable detailed logging and series and chapter names. Run Full compatibility test → Pending sources only. This targets enabled, unverified Stage 19 sources. Export and review MangaPad-report.txt with all filters set to All.

## Verification

GitHub Actions passed live search, cover and sample page checks for both sites. Local TLS fixtures tested downloads and offline reopening. Full live chapter downloads and offline reading still need device confirmation. The ten previously approved sources were excluded from live checks.
