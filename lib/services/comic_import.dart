import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pdfx/pdfx.dart' as pdfx;

const _imageExt = {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'};

Future<int> extractComicPages(String zipPath, String outDir) =>
    compute(_extract, [zipPath, outDir]);

String _sortKey(String s) =>
    s.toLowerCase().replaceAllMapped(RegExp(r'\d+'), (m) => m[0]!.padLeft(8, '0'));

int _extract(List<String> args) {
  final arc = ZipDecoder().decodeBytes(File(args[0]).readAsBytesSync());
  final images = arc.files.where((f) {
    if (!f.isFile) return false;
    final name = p.basename(f.name);
    if (name.startsWith('.') || f.name.contains('__MACOSX')) return false;
    return _imageExt.contains(p.extension(name).toLowerCase());
  }).toList()
    ..sort((a, b) => _sortKey(a.name).compareTo(_sortKey(b.name)));

  final dir = Directory(args[1])..createSync(recursive: true);
  for (var i = 0; i < images.length; i++) {
    final ext = p.extension(images[i].name).toLowerCase();
    final name = '${(i + 1).toString().padLeft(4, '0')}$ext';
    File(p.join(dir.path, name)).writeAsBytesSync(images[i].content as List<int>);
  }
  return images.length;
}

Future<int> pdfPageCount(String path) async {
  final doc = await pdfx.PdfDocument.openFile(path);
  final n = doc.pagesCount;
  await doc.close();
  return n;
}
