# Leitor de Novels

Leitor de light novels em PDF, estilo Kindle. Tudo fica salvo só no aparelho.

## Rodar

Dentro desta pasta:

```
flutter create . --project-name leitor_novels --platforms android,ios,windows
flutter pub get
flutter run
```

O `flutter create .` só gera as pastas de plataforma (android, ios, windows); não mexe no `lib/` nem no `pubspec.yaml`.

## Como funciona

- **Importar arquivo:** copia o PDF pra pasta do app, extrai o texto numa isolate (não trava a tela), junta as linhas quebradas em parágrafos, tira número de página e separa os capítulos ("Capítulo", "Prólogo", "Epílogo", "Interlúdio"...). Se não achar capítulos, divide em partes de 20 páginas.
- **Modo texto:** pagina de verdade com `TextPainter`, conforme o tamanho da tela e da fonte. Toque na direita avança, na esquerda volta, no meio esconde a barra. Tocar no nome do capítulo abre a lista de capítulos.
- **Modo PDF original:** mostra a página como foi impressa (bom pras ilustrações). Ao trocar de modo, ele tenta abrir perto de onde você parou.
- **Ajustes:** tamanho da fonte, espaçamento entre linhas, margem, alinhamento, fonte serifada ou sem serifa.
- **Temas:** claro, sépia, escuro ou Auto (segue o celular). Brilho próprio do app (escurece só a leitura).
- **Progresso:** salvo por livro (capítulo + posição), então trocar a fonte não perde onde você estava. Opção de abrir direto no último livro.
- **Biblioteca:** capa da 1ª página, barra de progresso em cada livro, ordenar por Recentes / Título (Vol 2 antes de Vol 10) / Adicionados.
- Segure um livro na biblioteca pra renomear, refazer a capa ou remover.

## Arquivos

- `lib/app_state.dart`: biblioteca, preferências, importação
- `lib/services/pdf_import.dart`: extração e limpeza do texto, capa
- `lib/services/paginator.dart`: quebra em páginas
- `lib/screens/`: Biblioteca, Leitura, Ajustes

## Observações

- PDF escaneado (imagem, sem texto selecionável) abre só no modo PDF original.
- As fontes (Source Serif 4 e Inter) vêm do `google_fonts` e são baixadas na primeira abertura; depois ficam em cache.
- `syncfusion_flutter_pdf` é grátis pra uso pessoal (licença community).
