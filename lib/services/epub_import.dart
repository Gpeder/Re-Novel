import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import 'pdf_import.dart' show formatParagraphs;

/// Livro lido de um EPUB: capítulos no formato do app + capa (se tiver).
class EpubResult {
  final List<Map<String, dynamic>> chapters;
  final List<int>? cover;
  EpubResult(this.chapters, this.cover);
}

/// EPUB é um .zip com os capítulos em HTML: o texto já vem separado em
/// parágrafos, então não precisa adivinhar nada como no PDF.
Future<EpubResult> readEpub(String path) => compute(_readEpub, path);

bool isEpubFile(String path) {
  try {
    final raf = File(path).openSync();
    final head = raf.readSync(2);
    raf.closeSync();
    return head.length == 2 && head[0] == 0x50 && head[1] == 0x4B; // "PK" = zip
  } catch (_) {
    return false;
  }
}

EpubResult _readEpub(String path) {
  final arc = ZipDecoder().decodeBytes(File(path).readAsBytesSync());

  List<int>? bytes(String name) {
    final f = arc.findFile(name);
    return f == null ? null : (f.content as List<int>);
  }

  String? read(String name) {
    final b = bytes(name);
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }

  final container = read('META-INF/container.xml') ?? '';
  final opfPath = RegExp(r'full-path="([^"]+)"').firstMatch(container)?.group(1) ?? 'OEBPS/content.opf';
  final opf = read(opfPath) ?? '';
  final base = opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';

  // manifest: id → (arquivo, tipo, propriedades)
  final items = <String, (String, String, String)>{};
  for (final m in RegExp(r'<item\b[^>]*>', caseSensitive: false).allMatches(opf)) {
    final tag = m.group(0)!;
    String attr(String n) => RegExp('\\b$n="([^"]*)"').firstMatch(tag)?.group(1) ?? '';
    items[attr('id')] = (attr('href'), attr('media-type'), attr('properties'));
  }
  final spine = RegExp(r'<itemref\b[^>]*idref="([^"]+)"').allMatches(opf).map((m) => m.group(1)!).toList();

  String resolve(String href) => base + Uri.decodeFull(href.split('#').first);

  // capa
  String? coverHref;
  for (final it in items.values) {
    if (it.$3.contains('cover-image')) coverHref = it.$1;
  }
  if (coverHref == null) {
    final id = RegExp(r'<meta\s+name="cover"\s+content="([^"]+)"').firstMatch(opf)?.group(1);
    if (id != null) coverHref = items[id]?.$1;
  }
  final cover = coverHref == null ? null : bytes(resolve(coverHref));

  // capítulos, na ordem do livro
  final chapters = <Map<String, dynamic>>[];
  final blockRe = RegExp(r'<(h[1-3]|p)\b[^>]*>([\s\S]*?)</\1>', caseSensitive: false);
  for (final id in spine) {
    final it = items[id];
    if (it == null || !it.$2.contains('html') || it.$3.contains('nav')) continue;
    final xhtml = read(resolve(it.$1));
    if (xhtml == null) continue;
    final body = RegExp(r'<body[^>]*>([\s\S]*)</body>', caseSensitive: false).firstMatch(xhtml)?.group(1) ?? xhtml;
    String? title;
    final paras = <String>[];
    for (final m in blockRe.allMatches(body)) {
      final tag = m.group(1)!.toLowerCase();
      final t = _plain(m.group(2)!);
      if (t.isEmpty) continue;
      if (tag.startsWith('h') && title == null && paras.isEmpty) {
        title = t;
        continue;
      }
      paras.add(t);
    }
    if (paras.isEmpty) continue; // capa, página em branco
    chapters.add({
      'title': title ?? 'Parte ${chapters.length + 1}',
      'startPage': chapters.length,
      'text': formatParagraphs(paras),
    });
  }
  return EpubResult(chapters, cover);
}

/// HTML do parágrafo → texto puro.
String _plain(String html) {
  var t = html.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ').replaceAll(RegExp(r'<[^>]+>'), '');
  t = t.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)));
  t = t.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));
  t = t
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}
