# Stage 17.1 · MangaPad+ 1.1.0-beta.4.1

[Download ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52798773188/artifacts/18262200058) · [Build and native tests](https://github.com/aloadir/MangapadPlus/actions/runs/52798773188)

## Progresso dos testes

A versão 1.1.0-beta.4.1 mostra a porcentagem e o número de fontes já testadas na largura da tela. O texto pode ocupar mais de uma linha. O contador avança uma vez por fonte, mesmo que sejam necessárias três tentativas. Ao interromper, a porcentagem permanece visível.

Para conferir a alteração, inicie o teste completo, gire o iPad durante um download e verifique se o nome da fonte, a tentativa e a página continuam legíveis. Com sete fontes, a última começa em 86% (6/7). O resultado final mostra 100% (7/7).

## Progress display

The status below the title logging switch uses the available table width and wraps longer messages. Quick, experimental and full batches count each completed source once, including mixed and failed outcomes. Page counts and retries do not change the percentage. Cancelling keeps the last completed count. Rotate the iPad during testing to check readability.

## Teste no iPad

1. Faça uma cópia de segurança de /var/mobile/Documents/MangaPadPlus. Extraia o ZIP e instale o .deb pelo Filza sobre a versão atual. Confira a versão em Ajustes.
2. Ative MangaHub em **Ajustes → Fontes**. Abra **Ajustes → Diagnóstico e registros**. Ative **Registros detalhados**. Se quiser identificar os capítulos no relatório, ative também **Incluir série online e capítulo nos registros**.
3. Execute **Teste completo de compatibilidade** em uma rede Wi-Fi. A cada tentativa, o teste pode baixar um capítulo inteiro. Toque em **Parar testes** para interromper.
4. Veja **Resultados por fonte e tentativa** no fim da tela. Toque em uma linha para consultar as etapas e as mensagens de erro. Um resultado parcial indica uma falha seguida de sucesso em outra série ou um problema em Populares ou Recentes.
5. No MangaHub, abra **Naruto** e puxe a lista para atualizar. Pressione o capítulo com problema e escolha **Diagnosticar capítulo → Testar este capítulo**. Essa opção testa somente a edição escolhida. Se a fila ainda tiver um item com falha da versão anterior, cancele apenas esse item e baixe novamente pela lista atualizada.
6. Desative os registros detalhados e a identificação de títulos. Deixe os filtros em **Todos**, confira o relatório e use **Compartilhar por Wi-Fi** em uma rede confiável. Desativar a identificação não remove títulos já gravados. Para apagá-los, use **Limpar registros** depois de salvar o relatório desejado.

## How automatic checks work

Quick checks, individual full chapter checks and the full compatibility batch try at most three searches per source. The first complete series pass ends the sequence. Repeated series identifiers are skipped. If a search returns no unused candidate, that attempt records a search failure. Rate limits (429), legal restrictions (451), inactive providers and local storage failures stop the sequence. Stopping a test cancels pending work. The catalog-only experimental check makes no series selection.

| Source | First search | Second | Third |
| --- | --- | --- | --- |
| MangaHub | Naruto | Dandadan | One Piece |
| MangaFreak | Dandadan | Naruto | One Piece |
| Manga Demon | Absolute Sword Sense | Eleceed | Infinite Mage |
| Other enabled providers | One Piece | Naruto | Dandadan |

The full batch checks Popular and Recent once per source. For each series it checks search, details, cover, chapter list and the first, middle and last available internal chapters in the returned feed. Short feeds use only distinct positions. Each chapter samples its first, middle and last pages. The final sampled chapter goes through the real download queue in a separate temporary directory. The offline check reopens that local copy, compares its page count to the download and decodes every image sequentially. It cannot detect pages the source omitted or check iOS rendering and gestures. Cubari requires a user-supplied link and is excluded from automatic batches.

Local download tests do not add entries to the library, reading history or normal download queue. Temporary files are removed after completion or cancellation. Launch also clears abandoned test directories. The results table is for the current run. The log retains individual outcomes until cleared or rotated.

## MangaHub regression

The Naruto listing can present a second link labeled 699 that points to 223071.5 and returns a series page. The parser ignores a numbered link whose label and destination disagree. A matching link must still be present. This does not establish which chapter failed on the original device. Refresh the chapter list before retrying. An old queued entry retains its original destination.

## Short device checklist

- [ ] Run the full batch and inspect individual results, including any mixed outcomes.
- [ ] Stop a run during download. Check that the regular queue and saved chapters are unchanged.
- [ ] Refresh Naruto and run the selected chapter diagnostic on the previously failing chapter.
- [ ] Save the same chapter normally. Turn off Wi-Fi, restart and verify page order and the ending.
- [ ] Confirm that a report shows localized errors and respects the optional title setting.
