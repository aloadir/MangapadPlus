# MangaPad+ 1.1.0-beta.8.1

[ARMv7 beta](https://github.com/aloadir/MangapadPlus/actions/runs/52851166892/artifacts/18282901816) · [GitHub Actions](https://github.com/aloadir/MangapadPlus/actions/runs/52851166892)

## Etapa 19

O MangaPill passou no teste do iPad, incluindo as 16 páginas offline do capítulo 276 de Ousama Ranking. O BRScans foi removido. Os quatro capítulos que falharam no iPad também retornaram HTTP 500 no GitHub Actions, antes de fornecerem a lista de páginas. Outro capítulo retornou 23 páginas.

Feche o app, faça uma cópia de segurança de `/var/mobile/Documents/MangaPadPlus`, extraia o ZIP e instale o .deb pelo Filza sobre a versão atual. A nova versão mantém as entradas salvas e os downloads. Os capítulos do BRScans que dependem do site não podem mais ser abertos pelo app. Não há fontes pendentes nesta etapa.

## Stage 19

MangaPill passed the iPad test, including all 16 offline pages of Ousama Ranking chapter 276. BRScans was removed. [Independent checks](https://github.com/aloadir/MangapadPlus/actions/runs/52850848145) reproduced HTTP 500 on the same four chapter links before any page list was available. A control chapter returned 23 pages.

Close the app, back up the data directory above and install the extracted .deb over your current version using Filza. Saved entries and downloads are retained. BRScans chapters requiring online access can no longer open in the app. No pending tests remain for this stage.
