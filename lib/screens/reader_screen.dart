import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app_state.dart';
import '../models.dart';
import '../services/paginator.dart';
import '../theme.dart';
import 'settings_sheet.dart';

List<Chapter> _decodeChapters(String raw) =>
    ((jsonDecode(raw) as Map<String, dynamic>)['chapters'] as List)
        .map((e) => Chapter.fromJson(e as Map<String, dynamic>))
        .toList();

class ReaderScreen extends StatefulWidget {
  final Book book;
  const ReaderScreen({super.key, required this.book});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  static const _topBar = 64.0;
  static const _bottomBar = 56.0;
  static const _titleGap = 28.0;

  final app = AppState.I;
  List<Chapter>? chapters;
  List<PageSlice> pages = [];
  PageController? _pc;
  int current = 0;
  bool showBars = true;
  String? _layoutKey;
  bool _complete = false; // todas as páginas do livro já calculadas?
  int _gen = 0; // muda quando a paginação precisa recomeçar (fonte, tela...)
  List<int> _charStart = []; // posição de cada capítulo no livro (pra calcular %)
  int _totalChars = 1;
  late int _chapter = widget.book.chapter;
  late int _offset = widget.book.offset;

  Book get book => widget.book;
  double get _hPad => app.marginPx;

  @override
  void initState() {
    super.initState();
    app.addListener(_onSettings);
    _load();
  }

  @override
  void dispose() {
    app.removeListener(_onSettings);
    _pc?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final raw = await File(app.dataPath(book)).readAsString();
    final data = await compute(_decodeChapters, raw);
    if (!mounted) return;
    var acc = 0;
    _charStart = [
      for (final c in data) (acc += c.text.length) - c.text.length,
    ];
    _totalChars = acc == 0 ? 1 : acc;
    setState(() {
      chapters = data;
      if (_chapter >= data.length) {
        _chapter = 0;
        _offset = 0;
      }
    });
  }

  void _onSettings() {
    if (!mounted) return;
    setState(() {});
  }

  // ---------- paginação ----------
  double _titleHeight(String title, double width) {
    final tp = TextPainter(
      text: TextSpan(text: title, style: app.readerTitleStyle(app.palette.text)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: width);
    final h = tp.height + _titleGap;
    tp.dispose();
    return h;
  }

  Future<void> _paginate(Size area, String key) async {
    if (chapters == null) return;
    final gen = ++_gen;
    _layoutKey = key;
    bool stale() => !mounted || gen != _gen;

    final style = app.readerStyle(app.palette.text);
    app.readerTitleStyle(app.palette.text); // dispara o download da fonte do título
    try {
      await GoogleFonts.pendingFonts().timeout(const Duration(seconds: 4)); // mede com a fonte certa
    } catch (_) {}
    if (stale()) return;

    Future<List<PageSlice>> chapterPages(int c) {
      final ch = chapters![c];
      return paginateChapter(c, ch.text, style, area, _titleHeight(ch.title, area.width),
          justify: app.justify, cancelled: stale);
    }

    // 2) Primeiro só o capítulo onde você parou: já dá pra ler.
    final startCh = _chapter.clamp(0, chapters!.length - 1);
    final first = await chapterPages(startCh);
    if (stale()) return;
    _show(first, complete: chapters!.length == 1);

    // 3) O resto do livro em segundo plano, sem travar a leitura.
    final byChapter = <int, List<PageSlice>>{startCh: first};
    for (var c = 0; c < chapters!.length; c++) {
      if (c == startCh) continue;
      byChapter[c] = await chapterPages(c);
      if (stale()) return;
    }
    final all = [for (var c = 0; c < chapters!.length; c++) ...byChapter[c]!];
    _show(all, complete: true);
  }

  /// Troca a lista de páginas mantendo você no mesmo trecho.
  void _show(List<PageSlice> list, {required bool complete}) {
    var idx = list.indexWhere((s) => s.chapter == _chapter && s.end > _offset);
    if (idx < 0) idx = list.lastIndexWhere((s) => s.chapter == _chapter);
    if (idx < 0) idx = 0;
    final old = _pc;
    setState(() {
      pages = list;
      current = idx;
      _complete = complete;
      _pc = PageController(initialPage: idx);
    });
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _saveText();
  }

  double get _bookProgress {
    if (pages.isEmpty || _charStart.isEmpty) return 0;
    final s = pages[current];
    final atEnd = _complete && current == pages.length - 1;
    if (atEnd) return 1;
    return ((_charStart[s.chapter] + s.start) / _totalChars).clamp(0.0, 1.0);
  }

  void _saveText() {
    if (pages.isEmpty) return;
    final s = pages[current];
    _chapter = s.chapter;
    _offset = s.start;
    app.saveProgress(book, chapter: s.chapter, offset: s.start, progress: _bookProgress);
  }

  void _onPage(int i) {
    setState(() => current = i);
    _saveText();
  }

  void _onTap(TapUpDetails d, double width) {
    final x = d.localPosition.dx;
    if (x < width * 0.3) {
      _pc?.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    } else if (x > width * 0.7) {
      _pc?.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    } else {
      setState(() => showBars = !showBars);
    }
  }

  void _goToChapter(int c) {
    final idx = pages.indexWhere((s) => s.chapter == c);
    if (idx >= 0) {
      _pc?.jumpToPage(idx);
    } else {
      // Capítulo ainda não paginado: recomeça a partir dele.
      setState(() {
        _chapter = c;
        _offset = 0;
        pages = [];
        _layoutKey = null;
      });
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final p = app.palette;
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: chapters == null
                ? Center(child: CircularProgressIndicator(color: p.accent))
                : (chapters!.isEmpty ? _noText(p) : _textReader(p)),
          ),
        ],
      ),
    );
  }

  Widget _topBarWidget(Palette p, EdgeInsets pad) {
    final chTitle = chapters!.isEmpty ? '' : chapters![_chapter.clamp(0, chapters!.length - 1)].title;
    return Container(
      height: pad.top + _topBar,
      padding: EdgeInsets.only(top: pad.top, left: 4, right: 4),
      decoration: BoxDecoration(color: p.bg, border: Border(bottom: BorderSide(color: p.border))),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Voltar para a biblioteca',
            icon: Icon(Icons.chevron_left, color: p.text, size: 28),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: chapters!.isEmpty ? null : () => _showChapters(p),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(size: 13, weight: FontWeight.w600, color: p.text)),
                    const SizedBox(height: 2),
                    Text(chTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(size: 12, color: p.muted)),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 48,
            height: 48,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: p.text),
              onPressed: () => showReaderSettings(context),
              child: Semantics(
                label: 'Ajustes de leitura',
                child: Text('Aa', style: serif(size: 18, color: p.text)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textReader(Palette p) {
    return LayoutBuilder(builder: (context, cons) {
      final pad = MediaQuery.paddingOf(context);
      final area = Size(
        cons.maxWidth - _hPad * 2,
        cons.maxHeight - pad.top - pad.bottom - _topBar - _bottomBar - 24,
      );
      final key =
          '${area.width.round()}x${area.height.round()}-${app.fontSize}-${app.serifFont}-${app.lineHeight}-${app.margin}-${app.justify}';
      if (key != _layoutKey) {
        _layoutKey = key; // evita agendar duas vezes no mesmo frame
        WidgetsBinding.instance.addPostFrameCallback((_) => _paginate(area, key));
      }
      if (pages.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: p.accent),
              const SizedBox(height: 14),
              Text('Montando as páginas…', style: sans(size: 13, color: p.muted)),
            ],
          ),
        );
      }

      final body = app.readerStyle(p.text);
      final title = app.readerTitleStyle(p.text);

      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _onTap(d, cons.maxWidth),
              child: PageView.builder(
                controller: _pc,
                itemCount: pages.length,
                onPageChanged: _onPage,
                itemBuilder: (_, i) {
                  final s = pages[i];
                  final ch = chapters![s.chapter];
                  return Padding(
                    padding: EdgeInsets.fromLTRB(_hPad, pad.top + _topBar + 24, _hPad, pad.bottom + _bottomBar),
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        maxHeight: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (s.start == 0) ...[
                              Text(ch.title, style: title, textScaler: TextScaler.noScaling),
                              const SizedBox(height: _titleGap),
                            ],
                            // Linhas já montadas (com sílaba quebrada e espaço controlado).
                            for (final l in s.lines)
                              l.center
                                  ? SizedBox(
                                      width: double.infinity,
                                      child: Text(l.text,
                                          style: body.copyWith(color: p.muted),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          textScaler: TextScaler.noScaling),
                                    )
                                  : Padding(
                                      padding: EdgeInsets.only(left: l.indent),
                                      child: l.justified
                                          // Cada palavra no seu lugar e o Flutter divide o espaço
                                          // que sobra: a linha termina exatamente na borda.
                                          ? SizedBox(
                                              width: l.width,
                                              child: Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                  for (final w in l.text.split(' '))
                                                    Text(w,
                                                        style: body,
                                                        maxLines: 1,
                                                        softWrap: false,
                                                        textScaler: TextScaler.noScaling),
                                                ],
                                              ),
                                            )
                                          : Text(
                                              l.text,
                                              style: body,
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.clip,
                                              textScaler: TextScaler.noScaling,
                                            ),
                                    ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !showBars,
              child: AnimatedOpacity(
                opacity: showBars ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: _topBarWidget(p, pad),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              color: p.bg,
              padding: EdgeInsets.fromLTRB(24, 10, 24, 12 + pad.bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: _bookProgress,
                      minHeight: 3,
                      backgroundColor: p.track,
                      color: p.accent,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DefaultTextStyle(
                    style: sans(size: 12, color: p.muted)
                        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    child: Row(
                      children: [
                        Text(_complete
                            ? 'Pág. ${current + 1} de ${pages.length}'
                            : 'Capítulo ${pages[current].chapter + 1} de ${chapters!.length}'),
                        const Spacer(),
                        Text(_complete
                            ? '${(_bookProgress * 100).round()}% lido'
                            : '${(_bookProgress * 100).round()}% · contando páginas…'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }

  /// PDF escaneado (só imagem): não tem texto pra montar o livro.
  Widget _noText(Palette p) {
    final pad = MediaQuery.paddingOf(context);
    return Column(
      children: [
        _topBarWidget(p, pad),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Esse PDF é só imagem (escaneado), então não dá pra montar o livro com texto.',
                textAlign: TextAlign.center,
                style: sans(size: 15, color: p.muted, height: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Página (do app) onde o capítulo começa, quando já foi calculada.
  int? _chapterPage(int c) {
    if (!_complete) return null;
    final i = pages.indexWhere((s) => s.chapter == c);
    return i < 0 ? null : i + 1;
  }

  void _showChapters(Palette p) {
    showModalBottomSheet(
      context: context,
      backgroundColor: p.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (ctx, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Capítulos', style: serif(size: 22, weight: FontWeight.w600, color: p.text)),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                itemCount: chapters!.length,
                itemBuilder: (_, i) {
                  final active = i == _chapter;
                  return ListTile(
                    title: Text(chapters![i].title,
                        style: serif(
                            size: 16, weight: active ? FontWeight.w600 : FontWeight.w400, color: active ? p.accent : p.text)),
                    trailing: _chapterPage(i) == null
                        ? null
                        : Text('p. ${_chapterPage(i)}', style: sans(size: 12, color: p.muted)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _goToChapter(i);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
