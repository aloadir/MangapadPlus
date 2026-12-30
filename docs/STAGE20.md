# MangaPad+ 1.1.0-beta.9

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52857542396/artifacts/18285436978) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52857542396)

## Teste no iPad

1. Feche o app e faça uma cópia de segurança de `/var/mobile/Documents/MangaPadPlus`. Extraia o ZIP e instale o .deb pelo Filza sobre a versão atual. Confira a versão em Ajustes.
2. Ative MangaFox e MangaHere em Ajustes → Fontes. Confira as capas em Populares e Recentes de cada fonte.
3. Em Ajustes → Diagnóstico e registros, ative Registros detalhados e Incluir série online e capítulo nos registros.
4. Execute Teste completo de compatibilidade → Somente fontes pendentes. A etapa inclui somente MangaFox e MangaHere quando ativas e ainda pendentes.
5. Exporte MangaPad-report.txt com os filtros em Todos. Revise o relatório antes de compartilhar.

O MangaHere passou na primeira tentativa no servidor de testes. No MangaFox, a lista de capítulos da primeira série não pôde ser interpretada. A segunda série abriu normalmente. A leitura offline foi simulada nas duas fontes e ainda precisa de confirmação no iPad.

## Device checks

Back up the data directory above, then install the extracted .deb over the current app using Filza. Confirm beta.9 in Settings. Enable MangaFox and MangaHere and inspect Popular and Recent covers for each. Enable detailed logging and series and chapter names under Diagnostics. Run Full compatibility test → Pending sources only. Export and review MangaPad-report.txt with all filters set to All.

## Verification

The app now separates series links from chapter links, reads both sites' series headings and loads covers over HTTPS. Image requests use the appropriate site origin for recognized image hosts. Local TLS tests checked signed image query parameters, downloads and offline reopening. Live checks covered these two sites only. MangaHere passed on the first attempt. MangaFox returned no usable chapter list for the first sample and passed on the second, a partial result. Full live offline checks on the device remain pending.
