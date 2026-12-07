import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'hyphenate_pt.dart';

const _scene = '⁂';
const _indentChars = '  ';

/// Uma linha já montada, pronta pra desenhar.
class LaidLine {
  final String text; // como aparece (com "-" quando a palavra foi quebrada)
  final int start; // posição no texto do capítulo (pra salvar onde parou)
  final int end;
  final double indent; // recuo da 1ª linha do parágrafo
  final bool justified; // espalha as palavras até a borda
  final double width; // largura da linha (já sem o recuo)
  final bool center; // troca de cena (⁂)
  const LaidLine(this.text, this.start, this.end,
      {this.indent = 0, this.justified = false, this.width = 0, this.center = false});
}

class PageSlice {
  final int chapter;
  final int start;
  final int end;
  final List<LaidLine> lines;
  const PageSlice(this.chapter, this.start, this.end, [this.lines = const []]);
}

class _Tok {
  String text;
  int start;
  final int end;
  _Tok(this.text, this.start, this.end);
}

/// Monta as linhas como um leitor de livro: enche a linha, quebra a palavra
/// em sílabas quando não cabe ("ime-diatamente") e estica os espaços só um
/// pouco pra justificar. Se a linha ficaria muito esticada, deixa sem esticar.
class LineComposer {
  final TextStyle style;
  final double width;
  final bool justify;
  final TextPainter _tp = TextPainter(textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling, maxLines: 1);
  final Map<String, double> _w = {};
  late final double space = _measure('a a') - 2 * _measure('a');
  late final double hyphen = _measure('-');
  late final double indent = _measure('a$_indentChars') - _measure('a');
  late final double lineHeight = _lineHeight();
  late final double maxStretch = (style.fontSize ?? 16) * 0.45; // espaço extra máximo por espaço

  LineComposer(this.style, this.width, this.justify);

  double _measure(String s) {
    _tp.text = TextSpan(text: s, style: style);
    _tp.layout();
    return _tp.width;
  }

  double _word(String s) => _w.putIfAbsent(s, () => _measure(s));

  double _lineHeight() {
    _tp.text = TextSpan(text: 'Ág', style: style);
    _tp.layout();
    return _tp.height;
  }

  void dispose() => _tp.dispose();

  /// Todas as linhas de um capítulo. Devolve a vez pra tela a cada
  /// poucos milissegundos, então nunca trava, nem em capítulo enorme.
  Future<List<LaidLine>> layoutChapter(String text, {bool Function()? cancelled}) async {
    final out = <LaidLine>[];
    var pos = 0;
    final sw = Stopwatch()..start();
    for (final para in text.split('\n')) {
      if (sw.elapsedMilliseconds > 6) {
        await Future<void>.delayed(Duration.zero);
        if (cancelled?.call() ?? false) return const [];
        sw.reset();
      }
      final start = pos;
      pos += para.length + 1;
      if (para.trim().isEmpty) continue;
      if (para.trim() == _scene) {
        out.add(LaidLine(_scene, start, start + para.length, center: true));
        continue;
      }
      _layoutParagraph(para, start, out);
    }
    return out;
  }

  void _layoutParagraph(String para, int base, List<LaidLine> out) {
    var first = true;
    var body = para;
    var offset = base;
    if (body.startsWith(_indentChars)) {
      body = body.substring(_indentChars.length);
      offset += _indentChars.length;
    } else {
      first = false; // sem recuo (começo de capítulo / depois de ⁂)
    }
    final hasIndent = first;

    // Palavras com a posição de cada uma. O travessão de diálogo fica
    // grudado na palavra seguinte, pra nunca virar um buraco esticado.
    final toks = <_Tok>[];
    for (final m in RegExp(r'[^ ]+').allMatches(body)) {
      final t = _Tok(m[0]!, offset + m.start, offset + m.end);
      if (toks.isNotEmpty && (toks.last.text == '—' || toks.last.text == '–')) {
        toks.last = _Tok('${toks.last.text} ${t.text}', toks.last.start, t.end);
      } else {
        toks.add(t);
      }
    }
    if (toks.isEmpty) return;

    var line = <String>[];
    var lineStart = toks.first.start;
    var lineW = 0.0;
    var avail = width - (hasIndent ? indent : 0);
    var isFirstLine = true;

    void emit(String text, int end, {required bool last}) {
      final words = text.split(' ');
      final gaps = words.length - 1;
      var just = false;
      if (justify && !last && gaps > 0) {
        var natural = gaps * space;
        for (final w in words) {
          natural += _word(w);
        }
        final extra = (avail - natural) / gaps;
        // Muito esticado fica feio: nesse caso deixa solto à esquerda.
        just = extra >= 0 && extra <= maxStretch;
      }
      out.add(LaidLine(text, lineStart, end,
          indent: isFirstLine && hasIndent ? indent : 0, justified: just, width: avail, center: false));
      isFirstLine = false;
      avail = width;
    }

    var i = 0;
    while (i < toks.length) {
      final t = toks[i];
      final tw = _word(t.text);
      final add = line.isEmpty ? tw : space + tw;
      if (lineW + add <= avail) {
        line.add(t.text);
        lineW += add;
        i++;
        continue;
      }
      // Não coube: tenta quebrar a palavra em sílabas.
      final room = avail - lineW - (line.isEmpty ? 0 : space);
      HyphenPoint? best;
      for (final hp in hyphenPoints(t.text)) {
        final piece = t.text.substring(0, hp.pos) + (hp.hyphen ? '-' : '');
        if (_word(piece) <= room) best = hp;
      }
      if (best != null) {
        final piece = t.text.substring(0, best.pos) + (best.hyphen ? '-' : '');
        line.add(piece);
        emit(line.join(' '), t.start + best.pos, last: false);
        toks[i] = _Tok(t.text.substring(best.pos), t.start + best.pos, t.end);
        lineStart = t.start + best.pos;
        line = [];
        lineW = 0;
      } else if (line.isEmpty) {
        // Palavra maior que a linha (raro): vai sozinha.
        line.add(t.text);
        emit(t.text, t.end, last: i == toks.length - 1);
        i++;
        line = [];
        lineW = 0;
        if (i < toks.length) lineStart = toks[i].start;
      } else {
        emit(line.join(' '), toks[i - 1].end, last: false);
        line = [];
        lineW = 0;
        lineStart = t.start;
      }
    }
    if (line.isNotEmpty) emit(line.join(' '), toks.last.end, last: true);
  }
}

/// Quebra um capítulo em páginas de linhas inteiras.
/// É assíncrono: devolve a vez pra tela de tempos em tempos, então a
/// leitura não trava. [cancelled] abandona no meio (ex.: mudou a fonte).
Future<List<PageSlice>> paginateChapter(
  int chapter,
  String text,
  TextStyle style,
  Size size,
  double firstPageReserved, {
  bool justify = true,
  bool Function()? cancelled,
}) async {
  // 2px de folga: nunca encosta nem passa da borda.
  final comp = _composerFor(style, math.max(40, size.width - 2), justify);
  {
    final lines = await comp.layoutChapter(text, cancelled: cancelled);
    if (cancelled?.call() ?? false) return const [];
    if (lines.isEmpty) return [PageSlice(chapter, 0, 0)];

    final lh = comp.lineHeight;
    final firstCap = math.max(1, ((size.height - firstPageReserved) / lh).floor());
    final cap = math.max(1, (size.height / lh).floor());
    final out = <PageSlice>[];
    var i = 0;
    while (i < lines.length) {
      final n = out.isEmpty ? firstCap : cap;
      final chunk = lines.sublist(i, math.min(lines.length, i + n));
      // 1ª página começa em 0: é onde o título do capítulo aparece.
      out.add(PageSlice(chapter, out.isEmpty ? 0 : chunk.first.start, chunk.last.end, chunk));
      i += n;
    }
    return out;
  }
}

// Reaproveita o mesmo medidor entre capítulos (guarda a largura das
// palavras já medidas), em vez de começar do zero a cada capítulo.
LineComposer? _lastComp;
String? _lastKey;
LineComposer _composerFor(TextStyle style, double width, bool justify) {
  final key = '${style.hashCode}|${style.fontFamily}|${style.fontSize}|${style.height}|$width|$justify';
  if (_lastComp != null && _lastKey == key) return _lastComp!;
  _lastKey = key;
  return _lastComp = LineComposer(style, width, justify);
}
