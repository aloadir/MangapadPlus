# MangaPad+ 1.1.0-beta.6.1

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52820096862/artifacts/18269303207) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52820096862)

## Fontes pendentes

No teste completo anterior, MangaDex, Weeb Central, MangaLivre, MangaRead, MangaFreak, Manga Demon, MangaHub e MangaBall concluíram a leitura offline. Os testes de rotina agora pulam essas oito fontes. Novas fontes entram nesse grupo depois de concluir a leitura offline no teste completo, mesmo se outra etapa tiver resultado parcial. O teste rápido e o diagnóstico de um capítulo escolhido não alteram o grupo.

1. Faça uma cópia de segurança de /var/mobile/Documents/MangaPadPlus e instale o .deb extraído sobre a versão atual no Filza.
2. Em Ajustes → Diagnóstico e registros, escolha Teste completo de compatibilidade → Somente fontes pendentes. Com as mesmas dez fontes ativas, a fila terá MangaKatana e Atsumaru.
3. Em Resultados por fonte e tentativa, confira o título de cada série selecionada. Toque para ver o título completo. Se a tentativa terminou antes da seleção, não haverá título. Os títulos aparecem na tela mesmo com a opção de inclusão nos registros desativada. Essa opção continua controlando os novos registros e não remove entradas antigas.
4. Reserve Verificação final · todas as ativas para depois da inclusão das novas fontes.

## Pending sources

Routine checks skip the eight sources listed above. New sources qualify when a full compatibility check successfully reopens and reads the entire temporary offline chapter. Search or cover failures can still produce a partial result. Quick checks and targeted chapter checks do not change eligibility.

Back up the app data, install the extracted package with Filza and choose Full compatibility test → Pending sources only. With the same ten enabled sources, the batch contains MangaKatana and Atsumaru. Results show the title for each selected series. Tap a row for the full title. These display names stay in memory. The logging preference still controls new title entries in reports. Use Final check · all enabled after adding the new sources.

Routine live CI checks cover MangaKatana and Atsumaru. Local fixtures remain independent of website access. The live test script accepts MP_FINAL_REGRESSION=1 for the final run.
