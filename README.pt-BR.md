# MangaPad+ 1.1.0

[English](README.md) · [Baixar a versão 1.1.0](https://github.com/aloadir/MangapadPlus/releases/tag/v1.1.0) · [Compilações](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml)

Leitor de mangás, quadrinhos e PDFs para **iPad 2 com jailbreak e iOS 9.3.5**. O pacote usa ARMv7 de 32 bits e exige o iOS 9.0 ou superior. A versão 1.1.0-rc.3 foi testada no aparelho. [Novidades e testes](docs/STAGE22.md)

## Instalação e atualização

1. Feche o MangaPad+ e faça uma cópia de segurança de `/var/mobile/Documents/MangaPadPlus` antes de atualizar. Mantenha a instalação existente. Os arquivos do iCloud ficam separados.
2. Baixe [MangaPadPlus_1.1.0_iphoneos-arm.deb](https://github.com/aloadir/MangapadPlus/releases/download/v1.1.0/MangaPadPlus_1.1.0_iphoneos-arm.deb) e [SHA256SUMS](https://github.com/aloadir/MangapadPlus/releases/download/v1.1.0/SHA256SUMS) na mesma pasta. No Linux, execute `sha256sum -c SHA256SUMS` nessa pasta. Prossiga somente se a verificação for bem-sucedida.
3. Transfira o .deb para o iPad, abra-o no Filza e toque em **Instalar**. Se o ícone não aparecer, faça um respring. Abra Ajustes no aplicativo e confira a versão 1.1.0.
4. Confira a biblioteca, os capítulos baixados e a última posição de leitura. O identificador do pacote é `io.github.mangapadplus`. O MangaPad original usa outra pasta. A instalação não migra a biblioteca dele.

## Leitura e organização

- **Biblioteca** reúne séries on-line, pastas fixadas e livros importados. Mantenha o dedo sobre um livro para gerenciá-lo. Renomeie e agrupe volumes pelo aplicativo para atualizar os caminhos salvos. Continuar retoma a leitura ou abre o capítulo seguinte se você já terminou o anterior.
- **Explorar** pesquisa nas fontes ativas. Mantenha o dedo sobre um capítulo ou deslize para a esquerda e toque em **Ações**. As opções **Marcar como lidos até aqui** e **Marcar como não lidos até aqui** incluem a versão selecionada e os capítulos anteriores da edição e dos idiomas exibidos, independentemente da ordenação. Confira a quantidade antes de confirmar. Um capítulo concluído e marcado como não lido volta à primeira página.
- **Downloads** permite selecionar capítulos, baixar os próximos 5 ou 20 não lidos ou baixar todos os não lidos. O aplicativo dá preferência ao idioma e ao grupo de tradução atuais. Aguarde a conclusão para ler sem internet. Limpar o cache preserva livros, progresso e downloads. Para liberar o espaço dos capítulos, apague-os em Downloads.
- **Arquivos** abre CBZ, ZIP, PDF e pastas de imagens. Use o iCloud Drive, a opção Abrir em ou copie os arquivos para `/var/mobile/Documents/MangaPadPlus/Manga`. O aplicativo aceita JPEG, PNG, GIF, WebP, AVIF, BMP e TIFF. CBR e PDFs protegidos por senha não são compatíveis.
- **Atualizações** verifica as séries salvas manualmente ou ao abrir o aplicativo após três horas. A primeira consulta bem-sucedida serve de referência. Puxe a tela para baixo para atualizar. Se todas as consultas falharem, a data da última verificação bem-sucedida será mantida.
- **Ajustes** permite escolher o idioma, os idiomas dos capítulos, o tema, a cor de destaque, as fontes e as preferências de leitura. Toque em Tema para visualizar as cores antes de aplicar. O app aceita português do Brasil, inglês, espanhol latino-americano, italiano, polonês, francês e alemão. Em instalações novas, usa o idioma preferido compatível do iPad ou inglês.

### Leitor

Toque no centro para mostrar os controles. Use 🕮 para escolher uma ou duas páginas em qualquer direção ou rolagem vertical. Use ░ para escolher margens pretas, brancas ou automáticas. Páginas largas aparecem sozinhas. Em duas páginas, use **Página em branco** para ajustar os pares sem editar o livro. As preferências ficam salvas.

Em PDFs, escolha entre remover margens brancas, exibir a página inteira, ajustar à largura ou preencher a tela. Use a pinça para ampliar e dois toques para voltar ao ajuste escolhido. A ampliação vale para todo o arquivo durante a sessão. A renderização mais nítida usa até 2048 pixels no lado maior. O ajuste de página fica salvo ao fechar.

### Transferência pelo computador

Em uma rede Wi-Fi confiável, abra **Arquivos → Enviar arquivos do PC** e digite o endereço exibido no navegador do computador. Arraste arquivos ou pastas e acompanhe o resumo. **Parar tudo** interrompe a fila. **Limpar concluídos** remove apenas as linhas do navegador. Feche a tela de transferência ao terminar. **Qualquer pessoa com acesso ao endereço pode adicionar, renomear e apagar arquivos enquanto a tela estiver aberta.** O servidor HTTP local não utiliza senha.

### Disponibilidade das fontes

Em instalações novas, o app ativa as 13 fontes. A atualização preserva suas escolhas. As fontes são MangaDex, Weeb Central, MangaLivre, MangaRead, MangaFreak, Manga Demon, MangaHub, MangaKatana, Atsumaru, MangaBall, MangaPill, MangaFox e MangaHere.

O Cubari abre links diretos. Os sites podem mudar ou recusar o acesso a capítulos específicos. Use **Ajustes → Diagnóstico e registros** para investigar. Os registros técnicos ficam em inglês. Confira os dados antes de compartilhar. Acesse apenas conteúdo autorizado.

## Compilação em uma cópia limpa

Use um computador Linux de 64 bits com acesso à internet. No Debian 13, instale o Git e baixe a versão em um caminho sem espaços.

```sh
sudo apt-get update && sudo apt-get install -y git
git clone --branch v1.1.0 https://github.com/aloadir/MangapadPlus.git
cd MangapadPlus
```

Nessa pasta, execute os dois comandos a seguir no **Debian 13**.

```sh
sudo apt-get install -y podman
bash tools/debian.sh
```

O script usa um contêiner com Ubuntu 24.04, monta o código-fonte em modo de leitura e grava o pacote e a soma de verificação em `dist/`. Para compilar diretamente no **Ubuntu 24.04**, o GitHub Actions usa os dois comandos a seguir.

```sh
bash tools/host.sh
bash build.sh
```

O primeiro instala as dependências. O segundo prepara o [SDK do iOS 9.3](https://github.com/xybp888/iOS-SDKs/tree/master/iPhoneOS9.3.sdk), compila as bibliotecas, gera o executável, assina com ldid e verifica o pacote. Use o SDK somente se tiver autorização. Ele fica fora do Git. Em computadores com pouca memória, defina `JOBS=1`. Após a compilação nativa, execute `bash tools/build.sh` para recompilar apenas o aplicativo.

## Testes

Execute `python3 -m unittest discover -v -s tests` com Pillow, Python 3, compilador C e dpkg instalados. Alguns testes exigem pikepdf ou Chrome e Playwright. Para a bateria completa, use o [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/workflows/stage1.yml). O teste do núcleo usa GNUstep e servidores TLS locais em outra cópia do projeto. As consultas a sites externos são informativas. A compilação verifica o pacote, a assinatura, a versão mínima do sistema e os símbolos importados. Execuções manuais geram arquivos sem publicar uma versão.

No iPad, instale sobre a versão anterior, gire a tela em modo de duas páginas, amplie um PDF grande, reinicie sem Wi-Fi e abra um capítulo baixado. Transfira um arquivo e confira se o navegador perde o acesso ao sair da tela. Consulte o [histórico e os testes detalhados em inglês](docs/TESTING.md).

## Licença e créditos

[MIT](LICENSE) · [Avisos de terceiros](THIRD_PARTY.md). Baseado no [MangaPad](https://github.com/aloadir/MangaPad) de aloadir. Os créditos dos catálogos e das traduções pertencem às fontes e aos colaboradores.
