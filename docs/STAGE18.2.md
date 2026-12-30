# MangaPad+ 1.1.0-beta.7

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52827164200/artifacts/18272063470) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52827164200)

## Teste no iPad

1. Feche o app. Faça uma cópia de segurança de /var/mobile/Documents/MangaPadPlus. Extraia o ZIP e instale o .deb no Filza sobre a versão atual. Confira a versão em Ajustes.
2. Transfira AVIF-check.cbz pelo Wi-Fi e abra em Arquivos. O livro funciona sem internet. As três páginas têm uma borda vermelha fina, linhas verticais e, em ordem, um bloco vermelho com um círculo preto abaixo, um verde com dois círculos e um azul com três. Confira a capa, o zoom e a rotação.
3. Em Ajustes → Diagnóstico e registros, ative Registros detalhados e execute Teste completo de compatibilidade → Somente fontes pendentes. Não é necessário repetir as oito fontes já aprovadas.
4. Se o MangaKatana falhar na leitura, abra Ajustes → Fontes → MangaKatana → Servidor de imagens. O servidor 1 é o padrão do site. Selecione 2 ou 3, feche o capítulo e abra de novo para obter uma nova lista de páginas. O ajuste não altera as capas nem os capítulos já baixados. O site pode recusar o acesso em todos os servidores.
5. Exporte MangaPad-report.txt com os filtros em Todos. Revise antes de compartilhar. Se houver falhas, informe também qual servidor foi usado.

## Device checks

Back up the app data and install the extracted .deb over the existing version. Transfer AVIF-check.cbz by Wi-Fi. Open it offline and verify the red, green and blue panels with one, two and three black dots respectively. Check the cover, zoom and rotation.

Enable detailed logging and run Full compatibility test → Pending sources only. If MangaKatana reading fails, select a different image server under the source settings and reopen the same chapter. The choice affects new page lists only. Server 1 is the default. Selecting another server cannot guarantee availability. Export and review MangaPad-report.txt.

## Implementation limits

The app decodes the primary still AVIF image with libavif and dav1d. Decoding is serialized with one decoder thread. Input is capped at 24 MiB, 16,384 pixels per dimension and 6 million pixels for ordinary 8-bit images. High bit depth and alpha reduce that budget. Output is scaled before conversion to premultiplied BGRA, with at most 160,000 cover pixels or 3 million page pixels. These limits reduce memory pressure but cannot guarantee performance on the iPad 2. Animation, HDR rendering and orientation metadata are outside this test.

The native test generates original images, checks color order, resizing, zoom and rejection of truncated input. Local TLS fixtures check the two optional server parameters, site origin and AVIF detection. Live network checks remain limited to Atsumaru and MangaKatana.
