# Stage 18.1 · MangaPad+ 1.1.0-beta.6

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52814892891/artifacts/18267962015) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52814892891)

## Diagnóstico de fontes

O app sorteia uma série entre as 20 primeiras de Populares. Se a leitura falhar, tenta outra série e, se necessário, busca uma terceira em outra página. O MangaLivre usa a lista semanal. O MangaFreak usa destaques e o MangaKatana usa o diretório. O app prefere séries fora das dez últimas escolhas de cada fonte e nunca repete o mesmo identificador no mesmo teste.

A terceira tentativa usa a quantidade de páginas informada pelo catálogo quando disponível. Se houver somente um link para a próxima página, o app tenta uma página entre 2 e 5. Se faltar uma série, usa Recentes, outros títulos da primeira página ou uma busca alternativa. Isso limita o uso de dados e não garante chances iguais para todo o catálogo.

A busca por título procura o identificador original na primeira página. Uma falha de busca ou de capa fica registrada e o app continua pelo identificador do catálogo. Se a leitura funcionar, o resultado é parcial. O app não baixa outro capítulo apenas para repetir uma busca ou uma capa. O teste de capítulo selecionado continua restrito ao capítulo escolhido.

### Conferência no iPad

1. Faça uma cópia de segurança de /var/mobile/Documents/MangaPadPlus e instale o .deb extraído no Filza sobre a versão anterior. Confira a versão em Ajustes.
2. Abra Ajustes → Diagnóstico e registros. Ative Registros detalhados. Para comparar títulos, ative opcionalmente Incluir série online e capítulo nos registros.
3. Execute Teste completo de compatibilidade pelo Wi-Fi. Veja as tentativas, a origem da seleção e os resultados separados de busca, capa, leitura e modo offline. Verifique MangaKatana e Atsumaru mesmo se a capa falhar.
4. Reinicie e rode o teste rápido em uma fonte com várias séries para verificar a mudança de título. Confira Populares do MangaLivre e Diagnosticar capítulo em um capítulo escolhido.
5. Confira a biblioteca, o progresso e os downloads. Exporte MangaPad-report.txt com os filtros em Todos. Revise antes de compartilhar. Desativar a opção de títulos não apaga títulos já registrados.

## Source diagnostics

Quick and full checks draw from the first 20 popular titles, then try another distinct title on reading failure. MangaLivre uses its weekly ranking. MangaFreak uses featured titles and MangaKatana uses the directory. Each source remembers ten recent IDs. Repeats are allowed across runs when necessary, never within one run.

The third attempt samples a deeper page using reported page counts where available, or one page from 2–5 when only a next link exists. Recent listings, remaining first-page titles and backup searches cover sparse catalogs. This is a bounded sample, not a uniform draw from the entire site.

The search check looks for the selected ID on the first result page. Missing IDs and cover errors are recorded independently. Reading continues using the original catalog ID. A successful read with other issues ends the test as partial. A selected chapter never switches to another title.

| Result | Meaning |
|---|---|
| Compatible | All requested checks passed on the first attempt |
| Partial | Reading succeeded after a retry or with other failed checks |
| Failed | The final attempt failed a content or reading check |
| Restricted | Access refusal or browser challenge prevented completion |
| Inconclusive | Insufficient distinct candidates, rate limit, connection or resource error |

### Device check

Back up /var/mobile/Documents/MangaPadPlus, install the extracted .deb over the existing app in Filza and check the version. Run full compatibility over Wi-Fi with detailed logging. Inspect the separate search, cover, reading and offline checks for MangaKatana and Atsumaru. Optionally enable title logging and repeat a quick test after restart to verify rotation. Check MangaLivre Popular, a targeted chapter, library, progress and downloads. Export and review MangaPad-report.txt before sharing.
