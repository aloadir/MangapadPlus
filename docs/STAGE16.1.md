# Stage 16.1 · MangaPad+ 1.1.0-beta.2

Download the [verified ARMv7 build](https://github.com/aloadir/MangapadPlus/actions/runs/52770363821/artifacts/18249841499), extract the ZIP and install the .deb over beta.1 with Filza after backing up /var/mobile/Documents/MangaPadPlus. The Debian version is 1.1.0~beta.2. The app keeps the same package identifier and library directory.

## Como enviar o relatório

1. Abra **Ajustes → Sobre → Diagnóstico e registros**. Se precisar preservar registros anteriores, exporte uma cópia antes de limpar.
2. Ative **Registros detalhados** e execute **Testar todas as fontes ativas**. Aguarde o resumo. Depois execute **Testar fontes experimentais**. Uma falha também é um resultado útil.
3. Desative **Registros detalhados**. Deixe os três filtros em **Todos**. Confira o resultado em **Ver registros**.
4. Em uma rede confiável, toque em **Compartilhar por Wi-Fi**. No navegador do PC, abra o endereço exibido e clique em **Baixar relatório (.txt)**. Saia da tela de compartilhamento e anexe o arquivo à conversa.
5. Para um trecho curto, use **Copiar registros** e cole o texto na conversa. Para outros aplicativos, use **Exportar arquivo de texto**.

Apenas o relatório filtrado fica disponível na tela de compartilhamento. Qualquer pessoa na mesma rede com o endereço pode baixá-lo enquanto a tela estiver aberta. A transferência normal de livros não inclui relatórios.

## Sending a report

In **Settings → About → Diagnostics and logs**, enable detailed logging. Run the enabled and experimental batches separately. To diagnose another issue, reproduce it with logging enabled. Switch detailed logging off afterwards. Review the log, then copy, export or share the text over trusted Wi-Fi. Send the report with a short description of what happened. The app never sends a report automatically.

The report is a snapshot. Filters apply to all outputs. The on-screen viewer shows the most recent 64,000 characters for large reports. Copy and export include all matching retained entries. Wi-Fi sharing offers a read-only download while that screen is active. It stops when leaving the screen or suspending the app. Anyone on the network with the address can download it during that window.

## What the results mean

- **Test** records one quick or full test result for each provider. The enabled batch selects the quick test. Cubari requires a user-supplied link. Full chapter checks remain available from individual source settings.
- **Experimental** measures catalog access from this iPad for Manga Demon, MangaHub, MangaFreak, MangaKatana, Atsumaru and MangaBall. A positive count means the parser recognized series links or JSON entries. Search, covers, page delivery and offline support still require provider implementation and testing.
- **Network** records HTTP errors and connection failures. Codes -9, -10, -11, -12 and -2 identify DNS, connection, timeout, TLS handshake and certificate failures. Code -5 can indicate an unrecognized response. A 403 means access was refused.
- **App, Source, Image, Reader, Download, Storage and WiFi** capture app events, provider stages, image decoding, page and PDF loading, downloads, imports and uploads. Detailed mode includes successful request timings and progress. A dash in the source column denotes an event with no identified provider. Choose All to include those events.
- Two rotating 1 MiB files retain the newest entries. Clearing logs removes both files regardless of filters. The separate source-specific test history, clipboard, exported copies, books and progress are unaffected. Reports contain timestamps, device model, OS and app version, language, estimated free memory and free disk space. Event fields omit queries, titles, filenames, URLs, cookies, tokens and response bodies.

## Device checklist

- [x] Logs survive restarting on iPad 2 with iOS 9.3.5, confirmed by the owner.
- [ ] Install over beta.1 and verify the version, library, downloads and progress.
- [ ] Confirm that detailed logging starts off and the switch survives a restart.
- [ ] Run both batches. Stop a batch partway through, then restart it.
- [ ] Reproduce an offline error and verify the source, category and severity filters.
- [ ] Copy and export the report. Verify the Wi-Fi download on Debian and check that leaving the screen stops access.
- [ ] Clear the log and restart. Only new events such as launch should appear.
- [ ] Verify PDF zoom, online and offline reading, and normal Wi-Fi book uploads.
