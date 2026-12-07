import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Extrai o texto do PDF numa isolate separada (não trava a tela)
/// e devolve a lista de capítulos já limpa.
Future<List<Map<String, dynamic>>> extractChapters(String pdfPath, void Function(double) onProgress) async {
  final port = ReceivePort();
  await Isolate.spawn(_worker, [port.sendPort, pdfPath]);
  await for (final msg in port) {
    if (msg is double) {
      onProgress(msg);
    } else if (msg is List) {
      port.close();
      return msg.cast<Map<String, dynamic>>();
    } else if (msg is String) {
      port.close();
      throw Exception(msg);
    }
  }
  throw Exception('A leitura do PDF parou sem resposta.');
}

void _worker(List<dynamic> args) {
  final send = args[0] as SendPort;
  final path = args[1] as String;
  try {
    final doc = PdfDocument(inputBytes: File(path).readAsBytesSync());
    final extractor = PdfTextExtractor(doc);
    final total = doc.pages.count;
    final pages = <String>[];
    for (var i = 0; i < total; i++) {
      pages.add(cleanExtracted(_pageText(extractor, i)));
      if (i % 4 == 0) send.send((i + 1) / total);
    }
    doc.dispose();
    send.send(1.0);
    send.send(buildChapters(pages));
  } catch (e) {
    send.send('$e');
  }
}

class _Word {
  final String text;
  final double left, right, top, bottom;
  _Word(this.text, this.left, this.right, this.top, this.bottom);
  double get h => bottom - top;
  double get cy => (top + bottom) / 2;
}

/// Monta o texto da página pela posição das palavras.
/// Alguns PDFs guardam cada palavra solta, e o extractText() devolvia
/// uma palavra por linha. Aqui as palavras são agrupadas por altura (linha),
/// ordenadas da esquerda pra direita, e parágrafos viram linha em branco
/// (recuo na 1ª linha ou espaço maior entre linhas).
String _pageText(PdfTextExtractor ex, int i) {
  final words = <_Word>[];
  try {
    for (final line in ex.extractTextLines(startPageIndex: i, endPageIndex: i)) {
      final ws = line.wordCollection;
      if (ws.isEmpty) {
        final b = line.bounds;
        if (line.text.trim().isNotEmpty) words.add(_Word(line.text.trim(), b.left, b.right, b.top, b.bottom));
        continue;
      }
      for (final w in ws) {
        final t = w.text.trim();
        if (t.isEmpty) continue;
        final b = w.bounds;
        words.add(_Word(t, b.left, b.right, b.top, b.bottom));
      }
    }
  } catch (_) {
    return ex.extractText(startPageIndex: i, endPageIndex: i);
  }
  if (words.isEmpty) return ex.extractText(startPageIndex: i, endPageIndex: i);

  // Agrupa em linhas pela altura.
  words.sort((a, b) => a.cy.compareTo(b.cy));
  final rows = <List<_Word>>[];
  for (final w in words) {
    if (rows.isNotEmpty) {
      final ref = rows.last.first;
      if ((w.cy - ref.cy).abs() <= math.max(2.0, ref.h * 0.5)) {
        rows.last.add(w);
        continue;
      }
    }
    rows.add([w]);
  }

  final heights = words.map((w) => w.h).toList()..sort();
  final hMed = heights[heights.length ~/ 2];
  // Margem mais comum da página (alguns PDFs recuam todas as linhas do parágrafo).
  final leftCount = <int, int>{};
  for (final r in rows) {
    final k = (r.map((w) => w.left).reduce(math.min) / 3).round();
    leftCount[k] = (leftCount[k] ?? 0) + 1;
  }
  final minLeft = leftCount.entries.reduce((a, b) => b.value > a.value ? b : a).key * 3.0;

  // Espaço normal entre linhas = mediana das distâncias.
  final gaps = <double>[
    for (var k = 1; k < rows.length; k++) rows[k].first.top - rows[k - 1].first.top,
  ]..sort();
  final lineStep = gaps.isEmpty ? hMed * 1.2 : gaps[gaps.length ~/ 2];

  final maxRight = rows.map((r) => r.map((w) => w.right).reduce(math.max)).reduce(math.max);
  var prevRight = 0.0;
  var prevLine = '';
  final out = StringBuffer();
  for (var k = 0; k < rows.length; k++) {
    final r = rows[k]..sort((a, b) => a.left.compareTo(b.left));
    final line = StringBuffer(r.first.text);
    for (var j = 1; j < r.length; j++) {
      // Espaço só quando há distância de verdade (evita "Q u a n d o").
      // Distância grande = outro bloco na mesma altura (ex.: cabeçalho e título).
      final gap = r[j].left - r[j - 1].right;
      if (gap > r[j].h * 1.5) {
        line.write('\n');
      } else if (gap > r[j].h * 0.12) {
        line.write(' ');
      }
      line.write(r[j].text);
    }
    final text = line.toString();
    final indented = r.first.left - minLeft > hMed * 0.8;
    final scene = _sceneRe.hasMatch(text);
    if (k > 0) {
      final step = r.first.top - rows[k - 1].first.top;
      // Linha anterior terminou antes da margem e fechou a frase = fim de parágrafo.
      final ends = _paraEndRe.hasMatch(prevLine);
      final short = prevRight < maxRight - hMed * 2.5 && ends;
      // Recuo só abre parágrafo se a frase de cima já fechou.
      if (step > lineStep * 1.5 || (indented && ends) || short || scene) out.write('\n');
    }
    out.write(text);
    out.write('\n');
    if (scene) out.write('\n');
    prevRight = scene ? -1e9 : r.map((w) => w.right).reduce(math.max);
    prevLine = text;
  }
  return out.toString();
}

final _sceneRe = RegExp(r'^[\s※*◇◆❖✦✧•·~=#⁂☆★◎○●♦-]+$');
final _paraEndRe = RegExp(r'([.!?…"”»)\]:—―~]|\.\.\.|\s[-–])\s*$');
final _endSentRe = RegExp(r'[.!?…”"»)\]』」―—]$');

/// Deixa o parágrafo com cara de livro: sem espaços sobrando,
/// reticências e travessões certinhos, aspas grudadas no texto.
String normalizePara(String t) {
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  t = t.replaceAll('ー ー', '——').replaceAll('ーー', '——').replaceAll('――', '——');
  t = t.replaceAll(RegExp(r'(?:\.\s*){3,}'), '…'); // ".....", ". . ." → …
  t = t.replaceAll(RegExp(r'…(\s*…)+'), '……');
  t = t.replaceAll(RegExp(r'(?<=\w)…(?=\w)'), '… '); // "multidão…mas"
  t = t.replaceAllMapped(RegExp(r'(?<=[a-zà-ú]{2})([.!?])(?=[A-ZÀ-Ú][a-zà-ú])'), (m) => '${m[1]} '); // "fim.Começo"
  t = t.replaceAll(RegExp(r'(?<=[a-zà-ú]{3})(?=[A-ZÀ-Ú][a-zà-ú]{2})'), ' '); // "palavraMagia"
  t = t.replaceAll(RegExp(r'(?<=\w)- (?=[A-ZÀ-Ú])'), '-'); // "Não- Satella"
  t = t.replaceFirst(RegExp(r'^[-–]\s*'), '— '); // travessão de diálogo
  t = t.replaceAll(RegExp(r'(?<=\s)[-–](?=\s)'), '—');
  t = t.replaceAllMapped(RegExp(r'\s+([,;:!?)\]}»”』」])'), (m) => m[1]!); // sem espaço antes da pontuação
  t = t.replaceAll(RegExp(r'(?<=\w)\s+\.(?=\s|$|["”»])'), '.');
  t = t.replaceAll(RegExp(r'(?<=\w)\s+…'), '…');
  t = t.replaceAllMapped(RegExp(r'([(\[{«“『「])\s+'), (m) => m[1]!); // sem espaço depois de abrir
  t = t.replaceAll(RegExp(r'\s*—\s*$'), '—');
  t = t.replaceAllMapped(RegExp(r'([”»』」])(?=\w)'), (m) => '${m[1]} '); // espaço depois de fechar
  t = t.replaceAll(RegExp(r'\s+"$'), '"').replaceAll(RegExp(r'^"\s+'), '"');
  return t.replaceAll(RegExp(r' {2,}'), ' ').trim();
}

/// Marca de troca de cena (fica centralizada no leitor).
const sceneBreak = '⁂';

/// Recuo da 1ª linha do parágrafo, como no Kindle (~1,5 letra "M").
const paraIndent = '  ';

/// Junta os parágrafos do capítulo no formato do leitor:
/// recuo na 1ª linha (menos no começo e depois de troca de cena).
String formatParagraphs(List<String> raw) => _formatChapter(raw);

String _formatChapter(List<String> raw) {
  final out = <String>[];
  for (final r in raw) {
    var n = normalizePara(r);
    if (n.isEmpty) continue;
    if (_sceneRe.hasMatch(n)) n = sceneBreak;
    if (n == sceneBreak && (out.isEmpty || out.last == sceneBreak)) continue;
    final noIndent = out.isEmpty || out.last == sceneBreak || n == sceneBreak;
    out.add(noIndent ? n : '$paraIndent$n');
  }
  while (out.isNotEmpty && out.last == sceneBreak) {
    out.removeLast();
  }
  return out.join('\n');
}

/// Caracteres invisíveis/de controle que alguns PDFs (texto em itálico,
/// fontes embutidas sem mapa de Unicode) jogam entre as letras.
/// No leitor eles aparecem como quadradinhos: "▯Q▯u▯a▯n▯d▯o▯".
final _junkRe = RegExp(
  r'(?![\n\t])[\p{Cc}\p{Cf}\p{Co}\p{Cn}\p{Cs}\uFFFD]',
  unicode: true,
);

String cleanExtracted(String t) => t.replaceAll(_junkRe, '').replaceAll(RegExp(r'[ \t]{2,}'), ' ');

final _chapterRe = RegExp(
  r'^(cap[ií]tulo|chapter|pr[óo]logo|prologue|ep[íi]logo|epilogue|interl[úu]dio|interlude|posf[áa]cio|afterword)\b',
  caseSensitive: false,
);
/// Cabeçalho tipo "Re:Zero Kara Hajimeru Isekai Seikatsu – Arco 5 – Capítulo 74"
/// no topo da página (PDFs de capítulos juntados num volume só).
final _headerRe = RegExp(
  r'\s[–—-]\s*((?:cap[ií]tulo|chapter|pr[óo]logo|ep[íi]logo|interl[úu]dio|intermiss[ãa]o|extra|ap[êe]ndice)\b[^.!?]{0,40})$',
  caseSensitive: false,
);
final _urlRe = RegExp(r'^https?://\S+$');
/// Página de editora/créditos (não é história): some inteira na importação.
final _frontMatterRe = RegExp(
  r'comece a ler|digitaliza[çc][ãa]o, upload|upload e distribui|boletim informativo|yen ?press|yen on\b'
  r'|direitos? autora(l|is)|todos os direitos reservados|folha de rosto|lccn\.loc\.gov|\bisbn\b'
  r'|trabalho de fic[çc][ãa]o|tradu[çc][ãa]o de [A-Z]|capa de [A-Z]|edi[çc][ãa]o do primeiro iene|onlinedoctranslator'
  r'|facebook\.com/|twitter\.com/|instagram\.com/|p[áa]ginas de personagens',
  caseSensitive: false,
);

/// Nota do autor no fim do volume ("Após a palavra"): daqui pra frente não é história.
final _afterwordRe = RegExp(r'^(ap[óo]s a palavra|posf[áa]cio|p[óo]s-escrito|afterword)\b', caseSensitive: false);

/// Linhas de "crédito"/cabeçalho que se repetem e não são história.
final _noiseRe = RegExp(
  r'^((p[áa]gina\s*)?\d*\s*goldenagato\b|(https?://)?(www\.)?(mp4directs|jnovels)\.com/?$|p[áa]gina\s*\d+$'
  r'|traduzido d[oa] .* para o portugu|junte-se ao nosso discord'
  r'|(livro da web|novel web),? volume \d+$|cap[ií]tulo de romance original|tradu[çc][ãa]o original|re: ?zero kara hajimeru|livro da web volume'
  r'|adapta[çc][ãa]o de romance|e volume \d+, cap[ií]tulo)',
  caseSensitive: false,
);

/// Cabeçalho de página tipo "Capítulo 61—1175 / 1701 páginas".
final _runningRe = RegExp(
  r'^cap[ií]tulo\s*\d+\s*[—–-]\s*(p[áa]ginas?\s*)?[\d.]+\s*/\s*[\d.]+(\s*p[áa]ginas?)?$',
  caseSensitive: false,
);

/// "Arco 7 Capítulo 1 - Iniciação" / "Arc 5, Capítulo 39 - ..."
final _arcHeadRe = RegExp(
  r'^arco?\s*\d+\s*,?\s*((?:cap[ií]tulo|interl[úu]dio|extra|pr[óo]logo|ep[íi]logo)\b.*)$',
  caseSensitive: false,
);
final _partsRe = RegExp(r'partes? \d', caseSensitive: false);
final _tocLeaderRe = RegExp(r'\.{5,}\s*(p[áa]gina\s*)?\d+\s*$', caseSensitive: false);
final _numKeyRe = RegExp(r'^\S+\s*\d+');

/// Chave pra reconhecer o mesmo capítulo repetido no topo de várias páginas.
String _headKey(String t) => (_numKeyRe.firstMatch(t)?.group(0) ?? t).toLowerCase();

bool _isHeading(String l) => l.length <= 60 && _chapterRe.hasMatch(l) && !_partsRe.hasMatch(l);

final _pageNumRe = RegExp(r'^\s*[-–]?\s*\d{1,4}\s*[-–]?\s*$');
final _endsSentence = RegExp(r'[.!?…"”»」』)\]]$');

/// Junta as linhas quebradas do PDF em parágrafos e separa em capítulos.
List<Map<String, dynamic>> buildChapters(List<String> pages) {
  final chapters = <Map<String, dynamic>>[];
  var title = 'Início';
  var start = 0;
  var paras = <(int, String)>[]; // (página, parágrafo)
  final cur = StringBuffer();
  var curPage = 0;

  void flushPara() {
    final t = cur.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isNotEmpty) paras.add((curPage, t));
    cur.clear();
  }

  void flushChapter() {
    flushPara();
    if (paras.isNotEmpty) {
      chapters.add({
        'title': title,
        'startPage': start,
        'text': _formatChapter(paras.map((e) => e.$2).toList()),
        '_paras': paras,
      });
    }
    paras = [];
  }

  var lastKey = '';
  var lastHeadPage = -9;

  for (var p = 0; p < pages.length; p++) {
    final lines = pages[p]
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => !_noiseRe.hasMatch(l) && !_runningRe.hasMatch(l))
        .toList();
    // Página de sumário: vários títulos ou linhas "...... 24". Some inteira.
    final isToc = lines.where((l) => _isHeading(l) || _arcHeadRe.hasMatch(l)).length >= 3 ||
        lines.where(_tocLeaderRe.hasMatch).length >= 3 ||
        RegExp(r'^(conte[úu]do|[íi]ndice)\b', caseSensitive: false).hasMatch(lines.where((l) => l.isNotEmpty).take(2).join(' '));
    if (isToc && p > 0) continue;
    // Créditos/editora: pouca prosa e cheio de "direitos autorais", "Yen Press"...
    final pageText = lines.join('\n');
    final hits = _frontMatterRe.allMatches(pageText).map((m) => m[0]!.toLowerCase()).toSet().length;
    if (hits >= 3 || (hits >= 1 && lines.where((l) => l.length > 60).length < 8)) continue;
    // "Após a palavra": acabou a história deste volume.
    final top = lines.where((l) => l.isNotEmpty).take(3).join(' ');
    if ((chapters.isNotEmpty || paras.isNotEmpty) && _afterwordRe.hasMatch(top)) break;
    var firstLine = true;
    var pageStart = true; // 1ª linha de texto da página (pode continuar o parágrafo anterior)
    var pendingBreak = false; // linha vazia vista: parágrafo novo se vier mais texto nesta página

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty) {
        if (!pageStart) pendingBreak = true;
        continue;
      }
      if (pendingBreak) {
        flushPara();
        pendingBreak = false;
      }
      if (_pageNumRe.hasMatch(line)) continue;
      if (_urlRe.hasMatch(line)) continue; // link do site embaixo do título

      if (firstLine) {
        firstLine = false;
        final h = line.length <= 120 ? _headerRe.firstMatch(line) : null;
        if (h != null) {
          flushChapter();
          final t = h.group(1)!.trim();
          title = t[0].toUpperCase() + t.substring(1);
          start = p;
          pageStart = false;
          continue;
        }
      }

      final arc = (!isToc && line.length <= 100) ? _arcHeadRe.firstMatch(line) : null;
      if (!isToc && (arc != null || _isHeading(line))) {
        final head = arc?.group(1)!.trim() ?? line;
        final key = _headKey(head);
        if (key == lastKey && p - lastHeadPage <= 3) {
          lastHeadPage = p; // mesmo capítulo repetido no topo da página
          continue;
        }
        lastKey = key;
        lastHeadPage = p;
        flushChapter();
        title = head;
        if (arc != null) {
          start = p;
          pageStart = false;
          continue;
        }
        start = p;
        // Subtítulo na linha seguinte ("Capítulo 1" + "O fim do começo")
        if (i + 1 < lines.length) {
          final next = lines[i + 1];
          if (next.isNotEmpty && next.length <= 60 && !_endsSentence.hasMatch(next) && !_pageNumRe.hasMatch(next)) {
            title = '$line — $next';
            i++;
          }
        }
        pageStart = false;
        continue;
      }

      if (cur.isEmpty) {
        curPage = p;
        cur.write(line);
      } else {
        final prev = cur.toString().trimRight();
        final c0 = line[0];
        final startsNew = (c0.toUpperCase() == c0 && c0.toLowerCase() != c0) || '—-–"“[«'.contains(c0);
        final startsLower = c0.toLowerCase() == c0 && c0.toUpperCase() != c0;
        if (pageStart && _endSentRe.hasMatch(prev) && startsNew) {
          // virou a página e a frase anterior já tinha acabado: parágrafo novo
          flushPara();
          curPage = p;
          cur.write(line);
        } else if (prev.endsWith('-') && !prev.endsWith(' -') && startsLower) {
          // palavra quebrada com hífen no fim da linha
          cur
            ..clear()
            ..write(prev.substring(0, prev.length - 1))
            ..write(line);
        } else {
          cur.write(' ');
          cur.write(line);
        }
      }
      pageStart = false;
    }
  }
  flushChapter();


  // Sem capítulos detectados: divide em partes de ~20 páginas.
  if (chapters.length == 1 && pages.length > 30) {
    final all = chapters.first['_paras'] as List<(int, String)>;
    chapters.clear();
    for (var s = 0; s < pages.length; s += 20) {
      final part = all.where((e) => e.$1 >= s && e.$1 < s + 20).toList();
      if (part.isEmpty) continue;
      chapters.add({
        'title': 'Parte ${chapters.length + 1}',
        'startPage': part.first.$1,
        'text': _formatChapter(part.map((e) => e.$2).toList()),
      });
    }
  }
  // Tira sobras: "Início" só com crédito e capítulos que são só aviso de "não traduzido".
  chapters.removeWhere((c) {
    final t = c['text'] as String;
    if (c['title'] == 'Início' && t.length < 300) return true;
    return t.length < 400 && RegExp(r'ainda n[ãa]o traduzid|n[ãa]o possui tradu', caseSensitive: false).hasMatch(t);
  });
  for (final c in chapters) {
    c.remove('_paras');
  }
  return chapters;
}

/// Renderiza a primeira página do PDF como capa (jpg).
Future<bool> renderCover(String pdfPath, String outPath) async {
  try {
    final doc = await pdfx.PdfDocument.openFile(pdfPath);
    final page = await doc.getPage(1);
    final scale = 520 / page.width;
    final img = await page.render(
      width: page.width * scale,
      height: page.height * scale,
      format: pdfx.PdfPageImageFormat.png,
      backgroundColor: '#FFFFFF',
    );
    await page.close();
    await doc.close();
    if (img == null) return false;
    // Se a 1ª página é uma ilustração (capa), corta a margem branca em volta
    // e usa só a imagem. Se é só texto, fica a página inteira.
    final bytes = await _cropToArtwork(img.bytes) ?? img.bytes;
    await File(outPath).writeAsBytes(bytes);
    return true;
  } catch (_) {
    return false;
  }
}

/// Acha a área "desenhada" da página (o que não é branco) e recorta.
/// Devolve null quando não vale a pena (página de texto, ou já sem margem).
Future<Uint8List?> _cropToArtwork(Uint8List encoded) async {
  try {
    final codec = await ui.instantiateImageCodec(encoded);
    final im = (await codec.getNextFrame()).image;
    final data = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final w = im.width, h = im.height;
    final px = data.buffer.asUint8List();

    bool ink(int x, int y) {
      final i = (y * w + x) * 4;
      return px[i] < 238 || px[i + 1] < 238 || px[i + 2] < 238;
    }

    // Linha/coluna conta como desenho se ≥3% dos pixels não forem brancos.
    bool rowHas(int y) {
      var n = 0;
      for (var x = 0; x < w; x += 2) {
        if (ink(x, y)) n++;
      }
      return n * 2 > w * 0.03;
    }

    bool colHas(int x, int top, int bottom) {
      var n = 0;
      for (var y = top; y < bottom; y += 2) {
        if (ink(x, y)) n++;
      }
      return n * 2 > (bottom - top) * 0.03;
    }

    var top = 0, bottom = h;
    while (top < h && !rowHas(top)) {
      top++;
    }
    while (bottom > top && !rowHas(bottom - 1)) {
      bottom--;
    }
    var left = 0, right = w;
    while (left < w && !colHas(left, top, bottom)) {
      left++;
    }
    while (right > left && !colHas(right - 1, top, bottom)) {
      right--;
    }

    final cw = right - left, ch = bottom - top;
    if (cw < w * 0.35 || ch < h * 0.35) return null; // quase vazio
    if (cw > w * 0.97 && ch > h * 0.97) return null; // já ocupa a página toda

    // Ilustração = muitos pixels coloridos/escuros. Página de texto tem pouca tinta.
    var inked = 0, total = 0;
    for (var y = top; y < bottom; y += 4) {
      for (var x = left; x < right; x += 4) {
        total++;
        if (ink(x, y)) inked++;
      }
    }
    if (total == 0 || inked / total < 0.45) return null;

    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(
      im,
      ui.Rect.fromLTRB(left.toDouble(), top.toDouble(), right.toDouble(), bottom.toDouble()),
      ui.Rect.fromLTWH(0, 0, cw.toDouble(), ch.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final out = await rec.endRecording().toImage(cw, ch);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}
