import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import 'comic_reader_screen.dart';
import 'reader_screen.dart';
import 'settings_sheet.dart';

class LibraryScreen extends StatefulWidget {
  final String? group;
  const LibraryScreen({super.key, this.group});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final app = AppState.I;
  static bool _resumed = false;

  @override
  void initState() {
    super.initState();
    if (!_resumed && app.autoResume && widget.group == null) {
      _resumed = true;
      final last = app.lastRead;
      if (last != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(last));
    }
    _resumed = true;
  }

  Future<void> _open(Book b) async {
    if (!b.ready) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => b.isComic ? ComicReaderScreen(book: b) : ReaderScreen(book: b)));
    if (mounted) setState(() {});
  }

  String? get _group => widget.group;

  Future<void> _openGroup(String g) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LibraryScreen(group: g)));
    if (mounted) setState(() {});
  }

  // Importar
  Future<void> _import() async {
    final comics = app.comics;
    final files = comics ? await app.pickComics() : await app.pickPdfs();
    if (files.isEmpty || !mounted) return;
    var group = _group;
    if (group == null) {
      final matches = files.map((f) => app.matchGroup(f.name)).toSet();
      if (matches.length == 1 && matches.first != null) {
        group = matches.first;
      } else if (files.length > 1) {
        final existing = matches.whereType<String>();
        final answer = await _askGroupForImport(
            existing.isNotEmpty ? existing.first : app.suggestGroup(files), files.length);
        if (answer == null || !mounted) return;
        group = answer.isEmpty ? null : answer;
      }
    }
    if (!comics) {
      await app.importFiles(files, group: group);
      return;
    }
    if (!mounted) return;
    final rtl = await _askDirection();
    if (rtl == null) return;
    await app.importComics(files, group: group, rtl: rtl);
  }

  Future<bool?> _askDirection() {
    final p = app.palette;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text('Como se lê?', style: serif(size: 20, weight: FontWeight.w600, color: p.text)),
        content: Text('Dá pra trocar depois, dentro do leitor.',
            style: sans(size: 14, color: p.muted, height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('HQ (esquerda → direita)')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mangá')),
        ],
      ),
    );
  }

  void _showHelp() {
    final p = app.palette;
    Widget item(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: p.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: sans(size: 14, weight: FontWeight.w600, color: p.text)),
                    const SizedBox(height: 2),
                    Text(text, style: sans(size: 13, color: p.muted, height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Como funciona', style: serif(size: 22, weight: FontWeight.w600, color: p.text)),
              const SizedBox(height: 18),
              item(Icons.menu_book_outlined, 'Livros',
                  'Importe PDF ou EPUB. O app tira o texto e monta páginas tipo Kindle. PDF escaneado (só imagem) não funciona aqui.'),
              item(Icons.collections_bookmark_outlined, 'Quadrinhos',
                  'Importe CBZ ou PDF de imagens. Mangá lê da direita pra esquerda, HQ da esquerda pra direita.'),
              item(Icons.touch_app_outlined, 'Lendo',
                  'Toque nas laterais pra virar a página e no meio pra mostrar ou esconder as barras.'),
              item(Icons.folder_outlined, 'Grupos',
                  'Volumes da mesma série ficam juntos numa prateleira. Segure um livro pra mudar de grupo.'),
              item(Icons.refresh, 'Atualizar', 'Puxe a biblioteca pra baixo pra recarregar capas e progresso.'),
              item(Icons.cloud_upload_outlined, 'Backup',
                  'Em Ajustes, salve o progresso num arquivo. No celular novo, importe os livros e depois restaure.'),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _askGroupForImport(String suggestion, int count) {
    final p = app.palette;
    final ctrl = TextEditingController(text: suggestion);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text('Juntar num grupo?', style: serif(size: 20, weight: FontWeight.w600, color: p.text)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Os $count arquivos ficam juntos numa pasta, sem misturar com o resto.',
                style: sans(size: 14, color: p.muted, height: 1.45)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: sans(size: 15, color: p.text),
              decoration: const InputDecoration(labelText: 'Nome do grupo'),
            ),
            if (app.groups.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in app.groups)
                    ActionChip(label: Text(g), onPressed: () => Navigator.pop(ctx, g)),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Sem grupo')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Criar grupo'),
          ),
        ],
      ),
    );
  }

  // Grupos
  Future<String?> _askText(String title, String initial, String okLabel) {
    final p = app.palette;
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text(title, style: serif(size: 20, weight: FontWeight.w600, color: p.text)),
        content: TextField(controller: ctrl, autofocus: true, style: sans(size: 15, color: p.text)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(okLabel)),
        ],
      ),
    );
  }

  Future<void> _moveToGroup(Book b, Palette p) async {
    const newGroup = '\u0000novo';
    const noGroup = '\u0000nenhum';
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Mover para grupo', style: serif(size: 18, weight: FontWeight.w600, color: p.text)),
                ),
              ),
              for (final g in app.groups)
                ListTile(
                  leading: Icon(Icons.folder_outlined, color: g == b.group ? p.accent : p.text),
                  title: Text(g, style: sans(size: 15, color: p.text)),
                  trailing: g == b.group ? Icon(Icons.check, color: p.accent) : null,
                  onTap: () => Navigator.pop(ctx, g),
                ),
              ListTile(
                leading: Icon(Icons.create_new_folder_outlined, color: p.text),
                title: Text('Novo grupo…', style: sans(size: 15, color: p.text)),
                onTap: () => Navigator.pop(ctx, newGroup),
              ),
              if (b.group != null)
                ListTile(
                  leading: Icon(Icons.folder_off_outlined, color: p.muted),
                  title: Text('Tirar do grupo', style: sans(size: 15, color: p.muted)),
                  onTap: () => Navigator.pop(ctx, noGroup),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == noGroup) {
      app.setGroup(b, null);
    } else if (choice == newGroup) {
      final name = await _askText('Novo grupo', '', 'Criar');
      if (name != null && name.trim().isNotEmpty) app.setGroup(b, name);
    } else {
      app.setGroup(b, choice);
    }
  }

  Future<void> _groupMenu(String g, Palette p) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(g, style: serif(size: 18, weight: FontWeight.w600, color: p.text)),
              ),
              ListTile(
                leading: Icon(Icons.edit_outlined, color: p.text),
                title: Text('Renomear grupo', style: sans(size: 15, color: p.text)),
                onTap: () => Navigator.pop(ctx, 'rename'),
              ),
              ListTile(
                leading: Icon(Icons.folder_off_outlined, color: p.text),
                title: Text('Desfazer grupo', style: sans(size: 15, color: p.text)),
                subtitle: Text('Os livros voltam soltos pra biblioteca', style: sans(size: 12, color: p.muted)),
                onTap: () => Navigator.pop(ctx, 'dissolve'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'rename') {
      final name = await _askText('Renomear grupo', g, 'Salvar');
      if (name == null || name.trim().isEmpty || !mounted) return;
      app.renameGroup(g, name);
      if (_group == g) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => LibraryScreen(group: name.trim())));
      }
    } else if (action == 'dissolve') {
      app.dissolveGroup(g);
      if (_group == g) Navigator.of(context).pop();
    }
  }

  Future<void> _bookMenu(Book b, Palette p) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(b.title, style: serif(size: 18, weight: FontWeight.w600, color: p.text)),
              ),
              ListTile(
                leading: Icon(Icons.edit_outlined, color: p.text),
                title: Text('Renomear', style: sans(size: 15, color: p.text)),
                onTap: () => Navigator.pop(ctx, 'rename'),
              ),
              ListTile(
                leading: Icon(Icons.folder_outlined, color: p.text),
                title: Text(b.group == null ? 'Mover para grupo' : 'Mudar de grupo', style: sans(size: 15, color: p.text)),
                onTap: () => Navigator.pop(ctx, 'group'),
              ),
              if (b.ready)
                ListTile(
                  leading: Icon(Icons.image_outlined, color: p.text),
                  title: Text(b.hasCover ? 'Refazer capa' : 'Gerar capa', style: sans(size: 15, color: p.text)),
                  onTap: () => Navigator.pop(ctx, 'cover'),
                ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: p.accent),
                title: Text('Remover da biblioteca', style: sans(size: 15, color: p.accent)),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'group') {
      await _moveToGroup(b, p);
    } else if (action == 'cover') {
      final ok = await app.regenerateCover(b);
      if (mounted && !ok) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Não consegui gerar a capa desse PDF.')));
      }
    } else if (action == 'remove') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: p.surface,
          title: Text('Remover livro?', style: serif(size: 20, weight: FontWeight.w600, color: p.text)),
          content: Text('O PDF e o progresso de "${b.title}" saem deste aparelho.',
              style: sans(size: 14, color: p.muted, height: 1.45)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remover')),
          ],
        ),
      );
      if (ok == true) await app.removeBook(b);
    } else if (action == 'rename') {
      final ctrl = TextEditingController(text: b.title);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: p.surface,
          title: Text('Renomear', style: serif(size: 20, weight: FontWeight.w600, color: p.text)),
          content: TextField(controller: ctrl, autofocus: true, style: sans(size: 15, color: p.text)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Salvar')),
          ],
        ),
      );
      if (name != null) app.renameBook(b, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final p = app.palette;
        final inGroup = _group != null;
        final last = app.lastReadIn(_group);
        final books = inGroup ? app.booksIn(_group!) : app.sortedBooks;
        final groups = inGroup ? const <String>[] : app.sortedGroups;
        final itemCount = groups.length + books.length;
        return Scaffold(
          backgroundColor: p.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(inGroup ? 8 : 20, 20, 20, 12),
                  child: Row(
                    children: [
                      if (inGroup)
                        IconButton(
                          tooltip: 'Voltar para a biblioteca',
                          icon: Icon(Icons.chevron_left, color: p.text, size: 30),
                          onPressed: () => Navigator.pop(context),
                        ),
                      Expanded(
                        child: Text(
                          _group ?? 'Biblioteca',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: serif(size: inGroup ? 26 : 30, weight: FontWeight.w600, color: p.text),
                        ),
                      ),
                      if (inGroup)
                        _IconBox(
                          p: p,
                          tooltip: 'Opções do grupo',
                          icon: Icons.more_horiz,
                          onTap: () => _groupMenu(_group!, p),
                        )
                      else
                        _IconBox(
                          p: p,
                          tooltip: 'Como funciona',
                          icon: Icons.info_outline,
                          onTap: _showHelp,
                        ),
                    ],
                  ),
                ),
                if (!inGroup)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: _KindSwitch(
                      p: p,
                      comics: app.comics,
                      onChanged: app.setComics,
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: app.refresh,
                    color: p.accent,
                    child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    children: [
                      if (last != null) ...[
                        _ContinueCard(book: last, p: p, onTap: () => _open(last)),
                        const SizedBox(height: 22),
                      ],
                      _ImportButton(p: p, busy: app.job != null, onTap: _import, comics: app.comics),
                      if (app.job != null) ...[
                        const SizedBox(height: 16),
                        _JobCard(job: app.job!, p: p),
                      ],
                      if (app.lastError != null) ...[
                        const SizedBox(height: 16),
                        _ErrorCard(text: app.lastError!, p: p, onClose: app.dismissError),
                      ],
                      const SizedBox(height: 26),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(inGroup ? 'Volumes' : (app.comics ? 'Seus quadrinhos' : 'Seus livros'),
                              style: serif(size: 20, weight: FontWeight.w600, color: p.text)),
                          const Spacer(),
                          Text(
                            [
                              if (groups.isNotEmpty) '${groups.length} ${groups.length == 1 ? 'grupo' : 'grupos'}',
                              if (books.isNotEmpty || groups.isEmpty)
                                '${books.length} ${books.length == 1 ? 'volume' : 'volumes'}',
                            ].join(' · '),
                            style: sans(size: 13, color: p.muted),
                          ),
                        ],
                      ),
                      if (!inGroup && itemCount > 1) ...[
                        const SizedBox(height: 12),
                        _SortRow(p: p, value: app.sort, onChanged: app.setSort),
                      ],
                      const SizedBox(height: 14),
                      if (itemCount == 0)
                        _EmptyShelf(p: p, comics: app.comics)
                      else if (!inGroup) ...[
                        for (final g in groups)
                          _Shelf(
                            title: g,
                            books: app.booksIn(g),
                            p: p,
                            focus: app.lastReadIn(g),
                            onOpen: _open,
                            onBookMenu: (b) => _bookMenu(b, p),
                            onSeeAll: () => _openGroup(g),
                            onMenu: () => _groupMenu(g, p),
                          ),
                        if (books.isNotEmpty)
                          _Shelf(
                            title: groups.isEmpty ? (app.comics ? 'Seus quadrinhos' : 'Seus livros') : 'Avulsos',
                            books: books,
                            p: p,
                            onOpen: _open,
                            onBookMenu: (b) => _bookMenu(b, p),
                          ),
                      ] else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: itemCount,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 18,
                            childAspectRatio: 0.47,
                          ),
                          itemBuilder: (_, i) {
                            if (i < groups.length) {
                              final g = groups[i];
                              return _GroupTile(
                                name: g,
                                books: app.booksIn(g),
                                p: p,
                                onTap: () => _openGroup(g),
                                onLongPress: () => _groupMenu(g, p),
                              );
                            }
                            final b = books[i - groups.length];
                            return _BookTile(
                              book: b,
                              p: p,
                              onTap: () => _open(b),
                              onLongPress: () => _bookMenu(b, p),
                            );
                          },
                        ),
                    ],
                  ),
                  ),
                ),
                if (!inGroup)
                _BottomNav(
                  p: p,
                  onReading: last == null ? null : () => _open(last),
                  onSettings: () => showReaderSettings(context),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _IconBox extends StatelessWidget {
  final Palette p;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _IconBox({required this.p, required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: p.border)),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: p.text)),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  final double value;
  final Palette p;
  final double height;
  const _Progress({required this.value, required this.p}) : height = 4;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: height,
        backgroundColor: p.track,
        color: p.accent,
      ),
    );
  }
}

class BookCover extends StatelessWidget {
  final Book book;
  final double radius;
  const BookCover({super.key, required this.book, this.radius = 6});

  @override
  Widget build(BuildContext context) {
    final app = AppState.I;
    final color = coverColors[book.id.hashCode.abs() % coverColors.length];
    Widget child;
    if (book.hasCover) {
      child = Image.file(File(app.coverPath(book)), fit: BoxFit.cover);
    } else {
      child = Container(
        color: color,
        alignment: Alignment.bottomLeft,
        padding: const EdgeInsets.all(8),
        child: Text(book.title,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: serif(size: 12, color: const Color(0xFFFFF4E6), height: 1.2)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(aspectRatio: 2 / 3, child: child),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  final Book book;
  final Palette p;
  final VoidCallback onTap;
  const _ContinueCard({required this.book, required this.p, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pct = (book.progress * 100).round();
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              SizedBox(width: 64, child: BookCover(book: book)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CONTINUAR LENDO',
                        style: sans(size: 11, weight: FontWeight.w600, color: p.muted, letterSpacing: 0.7)),
                    const SizedBox(height: 6),
                    Text(book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: serif(size: 18, weight: FontWeight.w600, color: p.text, height: 1.25)),
                    const SizedBox(height: 6),
                    Text(
                      '${book.hasText ? 'Capítulo ${book.chapter + 1} de ${book.chapterCount} · $pct%' : 'Página ${book.offset + 1} de ${book.pageCount} · $pct%'}'
                      ' · ${_ago(book.lastOpened)}',
                      style: sans(size: 13, color: p.muted),
                    ),
                    const SizedBox(height: 8),
                    _Progress(value: book.progress, p: p),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportButton extends StatelessWidget {
  final Palette p;
  final bool busy;
  final VoidCallback onTap;
  final bool comics;
  const _ImportButton({required this.p, required this.busy, required this.onTap, this.comics = false});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorder(p.border == Palette.escuro.border ? const Color(0xFF5A3D39) : const Color(0xFFD9C2A6)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: busy ? null : onTap,
          child: SizedBox(
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.upload_outlined, size: 20, color: busy ? p.muted : p.text),
                const SizedBox(width: 10),
                Text(comics ? 'Importar quadrinho' : 'Importar arquivo',
                    style: sans(size: 15, weight: FontWeight.w500, color: busy ? p.muted : p.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  final Color color;
  _DashedBorder(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12));
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}

class _JobCard extends StatelessWidget {
  final ImportJob job;
  final Palette p;
  const _JobCard({required this.job, required this.p});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(job.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(size: 14, weight: FontWeight.w600, color: p.text)),
              ),
              Text('${(job.progress * 100).round()}%',
                  style: sans(size: 13, color: p.muted).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
          const SizedBox(height: 12),
          _Progress(value: job.progress, p: p),
          const SizedBox(height: 12),
          Text('Extraindo texto e separando capítulos. Fica salvo só neste aparelho.',
              style: sans(size: 13, color: p.muted, height: 1.45)),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String text;
  final Palette p;
  final VoidCallback onClose;
  const _ErrorCard({required this.text, required this.p, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(text, style: sans(size: 13, color: p.text, height: 1.45))),
          IconButton(
            tooltip: 'Fechar aviso',
            onPressed: onClose,
            icon: Icon(Icons.close, size: 18, color: p.muted),
          ),
        ],
      ),
    );
  }
}

class _EmptyShelf extends StatelessWidget {
  final Palette p;
  final bool comics;
  const _EmptyShelf({required this.p, this.comics = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(comics ? Icons.collections_bookmark_outlined : Icons.menu_book_outlined, size: 36, color: p.muted),
          const SizedBox(height: 12),
          Text(comics ? 'Nenhum quadrinho ainda' : 'Nenhum livro ainda',
              style: serif(size: 18, weight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 6),
          Text(
              comics
                  ? 'Toque em "Importar quadrinho" e escolha arquivos CBZ ou PDF de imagens.'
                  : 'Toque em "Importar arquivo" e escolha os volumes que você tem.',
              textAlign: TextAlign.center, style: sans(size: 13, color: p.muted, height: 1.45)),
        ],
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  final Book book;
  final Palette p;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _BookTile({required this.book, required this.p, required this.onTap, required this.onLongPress});

  String get _status {
    if (book.status == 'importando') return 'Importando';
    if (book.status == 'erro') return 'Erro ao importar';
    if (book.progress >= 0.99) return 'Lido';
    if (book.lastOpened > 0) return '${(book.progress * 100).round()}%';
    return 'Novo';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Opacity(
        opacity: book.ready ? 1 : 0.55,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCover(book: book),
            const SizedBox(height: 6),
            if (book.ready && book.lastOpened > 0) ...[
              _Progress(value: book.progress, p: p),
              const SizedBox(height: 6),
            ],
            Text(book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: sans(size: 12, weight: FontWeight.w500, color: p.text, height: 1.3)),
            const SizedBox(height: 2),
            Text(_status, style: sans(size: 11, color: p.muted)),
          ],
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final Palette p;
  final VoidCallback? onReading;
  final VoidCallback onSettings;
  const _BottomNav({required this.p, required this.onReading, required this.onSettings});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String label, bool active, VoidCallback? onTap) => Expanded(
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: active ? p.text : p.muted),
                  const SizedBox(height: 4),
                  Text(label,
                      style: sans(size: 11, weight: active ? FontWeight.w600 : FontWeight.w400, color: active ? p.text : p.muted)),
                ],
              ),
            ),
          ),
        );

    return Container(
      decoration: BoxDecoration(color: p.bg, border: Border(top: BorderSide(color: p.border))),
      padding: EdgeInsets.fromLTRB(12, 6, 12, 6 + MediaQuery.paddingOf(context).bottom),
      child: Row(
        children: [
          item(Icons.collections_bookmark_outlined, 'Biblioteca', true, () {}),
          item(Icons.auto_stories_outlined, 'Lendo', false, onReading),
          item(Icons.tune, 'Ajustes', false, onSettings),
        ],
      ),
    );
  }
}

String _ago(int millis) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(millis));
  if (d.inMinutes < 1) return 'agora';
  if (d.inMinutes < 60) return 'há ${d.inMinutes} min';
  if (d.inHours < 24) return 'há ${d.inHours} h';
  if (d.inDays == 1) return 'ontem';
  if (d.inDays < 30) return 'há ${d.inDays} dias';
  final m = (d.inDays / 30).floor();
  return m == 1 ? 'há 1 mês' : 'há $m meses';
}

class _SortRow extends StatelessWidget {
  final Palette p;
  final SortMode value;
  final ValueChanged<SortMode> onChanged;
  const _SortRow({required this.p, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const labels = {
      SortMode.recentes: 'Recentes',
      SortMode.titulo: 'Título',
      SortMode.adicionados: 'Adicionados',
    };
    return Row(
      children: [
        for (final m in SortMode.values) ...[
          if (m != SortMode.recentes) const SizedBox(width: 8),
          Material(
            color: m == value ? p.text : p.surface,
            shape: StadiumBorder(side: BorderSide(color: m == value ? p.text : p.border)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => onChanged(m),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Text(labels[m]!,
                    style: sans(
                        size: 13,
                        weight: m == value ? FontWeight.w600 : FontWeight.w400,
                        color: m == value ? p.bg : p.text)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _GroupTile extends StatelessWidget {
  final String name;
  final List<Book> books;
  final Palette p;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _GroupTile({
    required this.name,
    required this.books,
    required this.p,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final shown = books.take(3).toList();
    final read = books.where((b) => b.progress >= 0.99).length;
    final progress = books.isEmpty ? 0.0 : books.fold<double>(0, (s, b) => s + b.progress) / books.length;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: LayoutBuilder(builder: (context, c) {
              const step = 6.0;
              final w = c.maxWidth - step * (shown.length - 1);
              return Stack(
                children: [
                  for (var i = shown.length - 1; i >= 0; i--)
                    Positioned(
                      left: step * i,
                      top: step * (shown.length - 1 - i),
                      width: w,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 3)],
                        ),
                        child: Opacity(opacity: i == 0 ? 1 : 0.85, child: BookCover(book: shown[i])),
                      ),
                    ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(10)),
                      child: Text('${books.length}', style: sans(size: 11, weight: FontWeight.w600, color: p.bg)),
                    ),
                  ),
                ],
              );
            }),
          ),
          const SizedBox(height: 6),
          if (progress > 0) ...[
            _Progress(value: progress, p: p),
            const SizedBox(height: 6),
          ],
          Text(name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: sans(size: 12, weight: FontWeight.w600, color: p.text, height: 1.3)),
          const SizedBox(height: 2),
          Text(read > 0 ? '$read de ${books.length} lidos' : '${books.length} volumes',
              style: sans(size: 11, color: p.muted)),
        ],
      ),
    );
  }
}

class _Shelf extends StatefulWidget {
  final String title;
  final List<Book> books;
  final Palette p;
  final Book? focus;
  final void Function(Book) onOpen;
  final void Function(Book) onBookMenu;
  final VoidCallback? onSeeAll;
  final VoidCallback? onMenu;
  const _Shelf({
    required this.title,
    required this.books,
    required this.p,
    required this.onOpen,
    required this.onBookMenu,
    this.focus,
    this.onSeeAll,
    this.onMenu,
  });

  @override
  State<_Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<_Shelf> {
  static const _w = 100.0;
  static const _gap = 14.0;
  late final ScrollController _sc;

  @override
  void initState() {
    super.initState();
    final i = widget.focus == null ? -1 : widget.books.indexOf(widget.focus!);
    _sc = ScrollController(initialScrollOffset: i <= 0 ? 0 : (i * (_w + _gap) - 24).clamp(0, double.infinity));
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final books = widget.books;
    final read = books.where((b) => b.progress >= 0.99).length;
    const coverH = _w * 1.5;
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: widget.onSeeAll,
            onLongPress: widget.onMenu,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: serif(size: 19, weight: FontWeight.w600, color: p.text)),
                      const SizedBox(height: 2),
                      Text(
                        '${books.length} ${books.length == 1 ? 'volume' : 'volumes'}'
                        '${read > 0 ? ' · $read lidos' : ''}',
                        style: sans(size: 12, color: p.muted),
                      ),
                    ],
                  ),
                ),
                if (widget.onSeeAll != null)
                  Row(
                    children: [
                      Text('Ver tudo', style: sans(size: 13, weight: FontWeight.w600, color: p.accent)),
                      Icon(Icons.chevron_right, size: 18, color: p.accent),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: coverH + 14,
            child: Stack(
              children: [
                Positioned(
                  left: -20,
                  right: -20,
                  top: coverH - 2,
                  height: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [p.border, p.track],
                      ),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.10), blurRadius: 8, offset: const Offset(0, 4)),
                      ],
                    ),
                  ),
                ),
                ListView.separated(
                  controller: _sc,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: books.length,
                  separatorBuilder: (_, __) => const SizedBox(width: _gap),
                  itemBuilder: (_, i) {
                    final b = books[i];
                    return Align(
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        onTap: b.ready ? () => widget.onOpen(b) : null,
                        onLongPress: () => widget.onBookMenu(b),
                        child: SizedBox(
                          width: _w,
                          height: coverH,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              boxShadow: [
                                BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18), blurRadius: 6, offset: const Offset(2, 3)),
                              ],
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                BookCover(book: b, radius: 4),
                                if (b.lastOpened > 0 && b.progress < 0.99)
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: ClipRRect(
                                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
                                      child: LinearProgressIndicator(
                                        value: b.progress,
                                        minHeight: 4,
                                        backgroundColor: Colors.black.withValues(alpha: 0.35),
                                        color: p.accent,
                                      ),
                                    ),
                                  ),
                                if (b.progress >= 0.99)
                                  Positioned(
                                    right: 5,
                                    top: 5,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                                      child: const Icon(Icons.check, size: 12, color: Colors.white),
                                    ),
                                  ),
                                if (!b.ready)
                                  Container(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    alignment: Alignment.center,
                                    child: const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KindSwitch extends StatelessWidget {
  final Palette p;
  final bool comics;
  final ValueChanged<bool> onChanged;
  const _KindSwitch({required this.p, required this.comics, required this.onChanged});

  Widget _option(String label, IconData icon, bool selected, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 38,
            decoration: BoxDecoration(
              color: selected ? p.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: selected ? p.onAccent : p.muted),
                const SizedBox(width: 6),
                Text(label,
                    style: sans(
                        size: 14,
                        weight: selected ? FontWeight.w600 : FontWeight.w400,
                        color: selected ? p.onAccent : p.muted)),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          _option('Livros', Icons.menu_book_outlined, !comics, () => onChanged(false)),
          _option('Quadrinhos', Icons.collections_bookmark_outlined, comics, () => onChanged(true)),
        ],
      ),
    );
  }
}
