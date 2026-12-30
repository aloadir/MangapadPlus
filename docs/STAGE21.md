# MangaPad+ 1.1.0-rc.1

[ARMv7 package](https://github.com/aloadir/MangapadPlus/actions/runs/52862139969/artifacts/18288146416) · [Build and live results](https://github.com/aloadir/MangapadPlus/actions/runs/52862139969) · [Chapter list investigation](https://github.com/aloadir/MangapadPlus/actions/runs/52861863779)

## Verificação final no iPad

1. Feche o app e faça uma cópia de segurança de `/var/mobile/Documents/MangaPadPlus`. Extraia o ZIP, confira o arquivo SHA256SUMS e instale o .deb pelo Filza sobre a versão atual. Confirme a versão em Ajustes.
2. Em Ajustes → Fontes, ative os 13 catálogos da tabela abaixo. O Cubari usa links diretos e fica fora do teste. As preferências de fontes existentes são mantidas na atualização.
3. Em Ajustes → Diagnóstico e registros, ative Registros detalhados e Incluir série online e capítulo nos registros. Execute **Teste completo de compatibilidade → Verificação final · todas as ativas**. Confira se o total é 13. Mantenha a tela do teste aberta e o Wi-Fi ligado. O app baixa e reabre um capítulo temporário por tentativa bem-sucedida de leitura.
4. Confira o resultado de 13/13 fontes testadas e exporte MangaPad-report.txt com os filtros em Todos. Revise antes de compartilhar. Não é preciso repetir os testes manualmente para cada fonte.
5. Confira a busca por Dandadan, Populares e Recentes em Todas as fontes. Confira a biblioteca, os grupos, os downloads, o progresso e as preferências após reiniciar. Sem Wi-Fi, abra um capítulo já baixado. Teste o zoom em um PDF grande, um CBZ em duas páginas com uma página em branco e uma transferência por Wi-Fi.

## iPad checks

Back up the data directory above, extract the ZIP, verify SHA256SUMS and install the .deb over the current version. Confirm the version and enable all 13 catalogs. Cubari handles direct links separately. Enable detailed logging and series and chapter names under Diagnostics. Run **Full compatibility test → Final check · all enabled**. Keep the app in the foreground with Wi-Fi connected. Verify the counter reaches 13/13 and export MangaPad-report.txt with all filters set to All. Review before sharing.

Check combined search and feeds, saved data after restart, offline reopening of an existing download, large PDF zoom, two-page CBZ reading with a virtual blank and Wi-Fi transfer.

## Live samples on GitHub Actions

| Result | Sources | Observations |
|---|---|---|
| Passed | MangaDex, MangaPill, MangaLivre, MangaHere, MangaFreak, MangaHub, MangaKatana | Search, cover and sampled reading succeeded on the first attempt. |
| Partial | MangaRead, Manga Demon | Reading worked. Search did not confirm the selected series on the first results page. |
| Partial | Weeb Central | First chapter list failed. Reading succeeded on retry with a search mismatch. |
| Partial | MangaFox | First page list returned HTTP 404. A second series worked. |
| Restricted | Atsumaru, MangaBall | Catalog HTTP 403 on the runner, including MangaBall in Portuguese. Check on the iPad. |

Both combined feeds returned 11 of 13 catalogs. Combined Dandadan search found nine matches. MangaFox and MangaHere returned no parseable matches and the two restricted catalogs returned 403. The MangaRead chapter 1 sample passed for first, middle and last pages. Live results are reported separately from package verification. They depend on the series, network and time.

## Diagnostics and memory

In 18 sampled MangaFox and MangaHere listings, the three missing lists had a dedicated restriction block. The other 15 contained chapter links. RC.1 recognizes the explicit block separately from unknown markup. The beta.9 report alone cannot establish why a specific series failed.

Detailed reports include elapsed time and sampled process resident memory in bytes per source. Samples can miss short peaks. Catalog caches are released between full checks. Memory warnings clear in-memory catalog and cover caches. Full checks keep the device awake while running. The release candidate still needs physical device validation.
