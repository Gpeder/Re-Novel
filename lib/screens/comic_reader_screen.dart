import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfx/pdfx.dart' as pdfx;

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';

class ComicReaderScreen extends StatefulWidget {
  final Book book;
  const ComicReaderScreen({super.key, required this.book});

  @override
  State<ComicReaderScreen> createState() => _ComicReaderScreenState();
}

class _ComicReaderScreenState extends State<ComicReaderScreen> {
  final app = AppState.I;
  late final PageController _ctrl;
  late int _page;
  late bool _rtl;
  bool _bars = true;
  List<String> _files = const [];
  pdfx.PdfDocument? _pdf;
  final _cache = <int, Uint8List>{};

  Book get b => widget.book;
  int get _count => _files.isNotEmpty ? _files.length : b.pageCount;

  @override
  void initState() {
    super.initState();
    _rtl = b.rtl;
    _files = app.comicPages(b);
    _page = b.offset.clamp(0, (_count - 1).clamp(0, 1 << 30));
    _ctrl = PageController(initialPage: _page);
    if (_files.isEmpty) {
      pdfx.PdfDocument.openFile(app.pdfPath(b)).then((d) {
        if (mounted) setState(() => _pdf = d);
      });
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _ctrl.dispose();
    _pdf?.close();
    super.dispose();
  }

  void _onPage(int i) {
    setState(() => _page = i);
    app.saveProgress(b, offset: i, progress: _count <= 1 ? 1 : i / (_count - 1));
  }

  void _go(int delta) {
    final next = (_page + delta).clamp(0, _count - 1);
    if (next != _page) _ctrl.jumpToPage(next);
  }

  void _tap(TapUpDetails d, double width) {
    final x = d.localPosition.dx / width;
    if (x > 0.3 && x < 0.7) {
      setState(() => _bars = !_bars);
      return;
    }
    final right = x >= 0.7;
    _go(right != _rtl ? 1 : -1);
  }

  void _toggleDirection() {
    setState(() => _rtl = !_rtl);
    b.rtl = _rtl;
    app.saveProgress(b);
  }

  Future<Uint8List?> _renderPdf(int i, double width) async {
    final hit = _cache[i];
    if (hit != null) return hit;
    final doc = _pdf;
    if (doc == null) return null;
    final page = await doc.getPage(i + 1);
    final scale = (width * 2) / page.width;
    final img = await page.render(
      width: page.width * scale,
      height: page.height * scale,
      format: pdfx.PdfPageImageFormat.jpeg,
      backgroundColor: '#FFFFFF',
    );
    await page.close();
    if (img == null) return null;
    if (_cache.length > 6) _cache.remove(_cache.keys.first);
    return _cache[i] = img.bytes;
  }

  Widget _pageView(int i, double width) {
    if (_files.isNotEmpty) {
      return Image.file(File(_files[i]), fit: BoxFit.contain, gaplessPlayback: true);
    }
    return FutureBuilder<Uint8List?>(
      future: _renderPdf(i, width),
      builder: (_, snap) => snap.data == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : Image.memory(snap.data!, fit: BoxFit.contain, gaplessPlayback: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = app.palette;
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          GestureDetector(
            onTapUp: (d) => _tap(d, width),
            child: PageView.builder(
              controller: _ctrl,
              reverse: _rtl,
              itemCount: _count,
              onPageChanged: _onPage,
              itemBuilder: (_, i) => InteractiveViewer(
                maxScale: 4,
                child: Center(child: _pageView(i, width)),
              ),
            ),
          ),
          if (_bars) ...[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: p.bg.withValues(alpha: 0.94),
                padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Voltar',
                      icon: Icon(Icons.chevron_left, color: p.text, size: 28),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(b.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(size: 15, weight: FontWeight.w600, color: p.text)),
                    ),
                    TextButton(
                      onPressed: _toggleDirection,
                      child: Text(_rtl ? 'Mangá' : 'HQ', style: sans(size: 14, weight: FontWeight.w600, color: p.accent)),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: p.bg.withValues(alpha: 0.94),
                padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.paddingOf(context).bottom),
                child: Row(
                  children: [
                    Text('${_page + 1} / $_count', style: sans(size: 13, color: p.muted)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: _count <= 1 ? 1 : (_page + 1) / _count,
                          minHeight: 3,
                          color: p.accent,
                          backgroundColor: p.track,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(_rtl ? 'Direita → esquerda' : 'Esquerda → direita',
                        style: sans(size: 12, color: p.muted)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
