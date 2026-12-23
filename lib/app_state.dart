import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'services/comic_import.dart';
import 'services/epub_import.dart';
import 'services/pdf_import.dart';
import 'theme.dart';

class ImportJob {
  final String name;
  double progress = 0;
  ImportJob(this.name);
}

enum SortMode { recentes, titulo, adicionados }

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState._();
  static final AppState I = AppState._();

  late SharedPreferences _prefs;
  late Directory _dir;

  List<Book> books = [];
  ReaderTheme theme = ReaderTheme.claro;
  bool autoTheme = false;
  double fontSize = 18;
  bool serifFont = true;
  bool textMode = true;
  double lineHeight = 1.6;
  int margin = 1;
  bool justify = true;
  bool autoResume = false;
  SortMode sort = SortMode.recentes;
  ImportJob? job;
  bool comics = false;
  String? lastError;

  Palette get palette {
    if (autoTheme) {
      final dark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
      return dark ? Palette.escuro : Palette.of(theme == ReaderTheme.escuro ? ReaderTheme.claro : theme);
    }
    return Palette.of(theme);
  }

  double get marginPx => const [16.0, 28.0, 44.0][margin.clamp(0, 2)];

  @override
  void didChangePlatformBrightness() {
    if (autoTheme) notifyListeners();
  }

  Iterable<Book> get _shelf => books.where((b) => b.isComic == comics);

  void setComics(bool v) {
    if (comics == v) return;
    comics = v;
    notifyListeners();
  }

  List<Book> get sortedBooks => sortBooks(_shelf.where((b) => b.group == null));

  List<String> get groups {
    final g = _shelf.map((b) => b.group).whereType<String>().toSet().toList()..sort(naturalCompare);
    return g;
  }

  List<Book> booksIn(String group) =>
      _shelf.where((b) => b.group == group).toList()..sort((a, b) => naturalCompare(a.title, b.title));

  Book? lastReadIn(String? group, {bool anyKind = false}) {
    final read = (anyKind ? books : _shelf)
        .where((b) => b.ready && b.lastOpened > 0 && (group == null || b.group == group))
        .toList()
      ..sort((a, b) => b.lastOpened.compareTo(a.lastOpened));
    return read.isEmpty ? null : read.first;
  }

  int _groupLastOpened(String g) =>
      books.where((b) => b.group == g).fold(0, (m, b) => b.lastOpened > m ? b.lastOpened : m);

  List<String> get sortedGroups {
    final g = groups;
    if (sort == SortMode.recentes) {
      g.sort((a, b) => _groupLastOpened(b).compareTo(_groupLastOpened(a)));
    }
    return g;
  }

  List<Book> sortBooks(Iterable<Book> items) {
    final list = [...items];
    switch (sort) {
      case SortMode.recentes:
        list.sort((a, b) {
          final c = b.lastOpened.compareTo(a.lastOpened);
          return c != 0 ? c : _added(b).compareTo(_added(a));
        });
      case SortMode.titulo:
        list.sort((a, b) => naturalCompare(a.title, b.title));
      case SortMode.adicionados:
        list.sort((a, b) => _added(b).compareTo(_added(a)));
    }
    return list;
  }

  static int _added(Book b) => int.tryParse(b.id) ?? 0;

  String pdfPath(Book b) => p.join(_dir.path, '${b.id}.pdf');
  String dataPath(Book b) => p.join(_dir.path, '${b.id}.json');
  String coverPath(Book b) => p.join(_dir.path, '${b.id}.jpg');
  String pagesPath(Book b) => p.join(_dir.path, '${b.id}.pages.json');
  String comicDir(Book b) => p.join(_dir.path, '${b.id}_paginas');

  List<String> comicPages(Book b) {
    final d = Directory(comicDir(b));
    if (!d.existsSync()) return const [];
    return d.listSync().whereType<File>().map((f) => f.path).toList()..sort(naturalCompare);
  }

  Book? get lastRead => lastReadIn(null, anyKind: true);

  TextStyle readerStyle(Color color) => serifFont
      ? serif(size: fontSize, color: color, height: lineHeight)
      : sans(size: fontSize * 0.94, color: color, height: lineHeight + 0.05);

  TextStyle readerTitleStyle(Color color) => serif(size: fontSize * 1.35, weight: FontWeight.w600, color: color, height: 1.25);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final docs = await getApplicationDocumentsDirectory();
    _dir = Directory(p.join(docs.path, 'leitor_novels'));
    await _dir.create(recursive: true);

    theme = ReaderTheme.values[_prefs.getInt('theme') ?? 0];
    fontSize = (_prefs.getDouble('fontSize') ?? 18).clamp(14, 25).toDouble();
    serifFont = _prefs.getBool('serif') ?? true;
    textMode = _prefs.getBool('textMode') ?? true;
    autoTheme = _prefs.getBool('autoTheme') ?? false;
    lineHeight = _prefs.getDouble('lineHeight') ?? 1.6;
    margin = _prefs.getInt('margin') ?? 1;
    justify = _prefs.getBool('justify') ?? true;
    autoResume = _prefs.getBool('autoResume') ?? false;
    sort = SortMode.values[(_prefs.getInt('sort') ?? 0).clamp(0, SortMode.values.length - 1)];
    WidgetsBinding.instance.addObserver(this);

    final raw = _prefs.getString('books');
    if (raw != null) {
      books = (jsonDecode(raw) as List).map((e) => Book.fromJson(e as Map<String, dynamic>)).toList();
      for (final b in books) {
        if (b.status == 'importando') b.status = 'erro';
      }
    }
  }

  Future<void> refresh() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    for (final b in books) {
      if (b.status == 'importando') continue;
      b.hasCover = await File(coverPath(b)).exists();
    }
    notifyListeners();
  }

  void _saveBooks() => _prefs.setString('books', jsonEncode(books.map((b) => b.toJson()).toList()));

  // Preferências
  void setTheme(ReaderTheme t) {
    theme = t;
    _prefs.setInt('theme', t.index);
    notifyListeners();
  }

  void setFontSize(double v) {
    fontSize = v;
    _prefs.setDouble('fontSize', v);
    notifyListeners();
  }

  void setSerif(bool v) {
    serifFont = v;
    _prefs.setBool('serif', v);
    notifyListeners();
  }

  void setAutoTheme(bool v) {
    autoTheme = v;
    _prefs.setBool('autoTheme', v);
    notifyListeners();
  }

  void setLineHeight(double v) {
    lineHeight = v;
    _prefs.setDouble('lineHeight', v);
    notifyListeners();
  }

  void setMargin(int v) {
    margin = v;
    _prefs.setInt('margin', v);
    notifyListeners();
  }

  void setJustify(bool v) {
    justify = v;
    _prefs.setBool('justify', v);
    notifyListeners();
  }

  void setAutoResume(bool v) {
    autoResume = v;
    _prefs.setBool('autoResume', v);
    notifyListeners();
  }

  void setSort(SortMode v) {
    sort = v;
    _prefs.setInt('sort', v.index);
    notifyListeners();
  }

  void setTextMode(bool v) {
    textMode = v;
    _prefs.setBool('textMode', v);
    notifyListeners();
  }

  // Progresso
  void saveProgress(Book b, {int? chapter, int? offset, double? progress, int? pdfPage}) {
    if (chapter != null) b.chapter = chapter;
    if (offset != null) b.offset = offset;
    if (progress != null) b.progress = progress;
    if (pdfPage != null) b.pdfPage = pdfPage;
    b.lastOpened = DateTime.now().millisecondsSinceEpoch;
    _saveBooks();
  }

  // Backup
  static String _norm(String t) => t.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<String> saveBackup() async {
    final data = {
      'app': 'leitor_novels',
      'version': 1,
      'settings': {
        'theme': theme.index,
        'fontSize': fontSize,
        'serif': serifFont,
        'autoTheme': autoTheme,
        'lineHeight': lineHeight,
        'margin': margin,
        'justify': justify,
        'autoResume': autoResume,
        'sort': sort.index,
      },
      'books': [
        for (final b in books)
          {
            'title': b.title,
            'group': b.group,
            'chapter': b.chapter,
            'offset': b.offset,
            'progress': b.progress,
            'lastOpened': b.lastOpened,
          },
      ],
    };
    final d = DateTime.now();
    final name = 'leitor_backup_${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}.json';
    final path = await FilePicker.saveFile(
      fileName: name,
      bytes: utf8.encode(const JsonEncoder.withIndent(' ').convert(data)),
    );
    if (path == null) return '';
    return 'Backup salvo (${books.length} livros).';
  }

  Future<String> restoreBackup() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return '';
    final src = files.first.path;
    if (src == null) return 'Não deu pra ler esse arquivo de backup.';
    final data = jsonDecode(await File(src).readAsString()) as Map<String, dynamic>;
    if (data['app'] != 'leitor_novels') return 'Esse arquivo não é um backup do app.';

    final st = (data['settings'] as Map?)?.cast<String, dynamic>() ?? {};
    if (st['theme'] is int) setTheme(ReaderTheme.values[(st['theme'] as int).clamp(0, ReaderTheme.values.length - 1)]);
    if (st['fontSize'] is num) setFontSize((st['fontSize'] as num).toDouble().clamp(14, 25).toDouble());
    if (st['serif'] is bool) setSerif(st['serif'] as bool);
    if (st['autoTheme'] is bool) setAutoTheme(st['autoTheme'] as bool);
    if (st['lineHeight'] is num) setLineHeight((st['lineHeight'] as num).toDouble());
    if (st['margin'] is int) setMargin(st['margin'] as int);
    if (st['justify'] is bool) setJustify(st['justify'] as bool);
    if (st['autoResume'] is bool) setAutoResume(st['autoResume'] as bool);

    final byTitle = {for (final b in books) _norm(b.title): b};
    final pending = <String, dynamic>{};
    var matched = 0;
    for (final e in (data['books'] as List? ?? const [])) {
      final m = (e as Map).cast<String, dynamic>();
      final key = _norm(m['title'] as String? ?? '');
      if (key.isEmpty) continue;
      final b = byTitle[key];
      if (b != null) {
        _applySaved(b, m);
        matched++;
      } else {
        pending[key] = m;
      }
    }
    _prefs.setString('pendingBackup', jsonEncode(pending));
    _saveBooks();
    notifyListeners();
    final rest = pending.isEmpty ? '' : ' Os outros ${pending.length} entram quando você importar.';
    return 'Restaurado: $matched livros.$rest';
  }

  void _applySaved(Book b, Map<String, dynamic> m) {
    b.chapter = m['chapter'] as int? ?? b.chapter;
    b.offset = m['offset'] as int? ?? b.offset;
    b.progress = (m['progress'] as num?)?.toDouble() ?? b.progress;
    b.lastOpened = m['lastOpened'] as int? ?? b.lastOpened;
    final g = m['group'] as String?;
    if (g != null) b.group = g;
  }

  void _applyPending(Book b) {
    final raw = _prefs.getString('pendingBackup');
    if (raw == null) return;
    final pending = (jsonDecode(raw) as Map).cast<String, dynamic>();
    final m = pending.remove(_norm(b.title));
    if (m == null) return;
    _applySaved(b, (m as Map).cast<String, dynamic>());
    _prefs.setString('pendingBackup', jsonEncode(pending));
  }

  // Biblioteca
  Future<List<PlatformFile>> pickPdfs() async {
    if (job != null) return [];
    return FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'epub']);
  }

  Future<List<PlatformFile>> pickComics() async {
    if (job != null) return [];
    return FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['cbz', 'zip', 'pdf']);
  }

  Future<void> importComics(List<PlatformFile> files, {String? group, required bool rtl}) async {
    if (job != null || files.isEmpty) return;
    lastError = null;
    final sorted = [...files]..sort((a, b) => naturalCompare(a.name, b.name));
    for (final f in sorted) {
      await _importComic(f, group, rtl);
    }
  }

  Future<void> _importComic(PlatformFile f, String? group, bool rtl) async {
    final book = Book(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: _cleanTitle(f.name),
      group: group,
      kind: 'quadrinho',
      rtl: rtl,
    );
    books.insert(0, book);
    job = ImportJob(f.name);
    _saveBooks();
    notifyListeners();
    try {
      final src = pdfPath(book);
      if (f.path != null) {
        await File(f.path!).copy(src);
      } else {
        final sink = File(src).openWrite();
        await sink.addStream(f.readAsByteStream());
        await sink.close();
      }
      job?.progress = 0.3;
      notifyListeners();
      if (isEpubFile(src)) {
        final count = await extractComicPages(src, comicDir(book));
        await File(src).delete();
        book.pageCount = count;
        final pages = comicPages(book);
        if (pages.isNotEmpty) {
          await File(pages.first).copy(coverPath(book));
          book.hasCover = true;
        }
      } else {
        book.pageCount = await pdfPageCount(src);
        book.hasCover = await renderCover(src, coverPath(book));
      }
      if (book.pageCount == 0) throw Exception('vazio');
      book.hasText = false;
      book.status = 'pronto';
      _applyPending(book);
    } catch (_) {
      book.status = 'erro';
      lastError = 'Não consegui abrir "${f.name}". Use CBZ ou PDF de imagens.';
    }
    job = null;
    _saveBooks();
    notifyListeners();
  }

  Future<void> importFiles(List<PlatformFile> files, {String? group}) async {
    if (job != null || files.isEmpty) return;
    lastError = null;
    final sorted = [...files]..sort((a, b) => naturalCompare(a.name, b.name));
    for (final f in sorted) {
      await _importOne(f, group);
    }
  }

  String suggestGroup(List<PlatformFile> files) {
    final titles = files.map((f) => _cleanTitle(f.name)).toList();
    var prefix = titles.first;
    for (final t in titles.skip(1)) {
      var i = 0;
      while (i < prefix.length && i < t.length && prefix[i].toLowerCase() == t[i].toLowerCase()) {
        i++;
      }
      prefix = prefix.substring(0, i);
    }
    prefix = prefix
        .replaceAll(RegExp(r'\b(vol(ume)?|livro|book|tomo|parte|arco|cap[ií]tulo)\.?\s*\d*\s*$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\s\-–—_:.,(#]+$'), '')
        .trim();
    return prefix.isEmpty ? titles.first : prefix;
  }

  static String seriesKey(String title) {
    var t = title.toLowerCase();
    final cut = RegExp(r'(\s[-–—_:,(]\s*|\s)(vol(ume)?\.?|livro|tomo|book|parte|arco|cap[ií]tulo|cap\.?|v)\s*\d')
        .firstMatch(t);
    if (cut != null) t = t.substring(0, cut.start);
    t = t.replaceFirst(RegExp(r'[\s\-–—_:.,(#]*\d+\s*$'), '');
    return t.replaceAll(RegExp(r'[^a-z0-9à-ú]'), '');
  }

  String? matchGroup(String fileName) {
    final key = seriesKey(_cleanTitle(fileName));
    if (key.isEmpty) return null;
    for (final g in groups) {
      if (seriesKey(g) == key) return g;
      if (booksIn(g).any((b) => seriesKey(b.title) == key)) return g;
    }
    return null;
  }

  // Grupos
  void setGroup(Book b, String? group) {
    final g = group?.trim();
    b.group = (g == null || g.isEmpty) ? null : g;
    _saveBooks();
    notifyListeners();
  }

  void renameGroup(String from, String to) {
    final t = to.trim();
    if (t.isEmpty) return;
    for (final b in books.where((b) => b.group == from)) {
      b.group = t;
    }
    _saveBooks();
    notifyListeners();
  }

  void dissolveGroup(String group) {
    for (final b in books.where((b) => b.group == group)) {
      b.group = null;
    }
    _saveBooks();
    notifyListeners();
  }

  Future<void> _importOne(PlatformFile f, String? group) async {
    final name = f.name;
    final book = Book(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: _cleanTitle(name),
      group: group,
    );
    books.insert(0, book);
    job = ImportJob(name);
    _saveBooks();
    notifyListeners();

    try {
      final src = f.path;
      if (src != null) {
        await File(src).copy(pdfPath(book));
      } else {
        final sink = File(pdfPath(book)).openWrite();
        await sink.addStream(f.readAsByteStream());
        await sink.close();
      }
      List<Map<String, dynamic>> chapters;
      if (isEpubFile(pdfPath(book))) {
        job?.progress = 0.5;
        notifyListeners();
        final ep = await readEpub(pdfPath(book));
        chapters = ep.chapters;
        if (ep.cover != null) {
          await File(coverPath(book)).writeAsBytes(ep.cover!);
          book.hasCover = true;
        }
      } else {
        chapters = await extractChapters(pdfPath(book), (v) {
          job?.progress = v;
          notifyListeners();
        });
        book.hasCover = await renderCover(pdfPath(book), coverPath(book));
      }
      await File(dataPath(book)).writeAsString(jsonEncode({'chapters': chapters}));
      book.chapterCount = chapters.length;
      book.hasText = chapters.isNotEmpty;
      book.status = 'pronto';
      _applyPending(book);
      if (!book.hasText) {
        job = null;
        lastError = '"${book.title}" é só imagem (PDF escaneado), não dá pra montar o livro com texto.';
        await removeBook(book);
        return;
      }
    } catch (e) {
      book.status = 'erro';
      lastError = 'Não consegui ler "$name". Confere se o PDF abre normal e tenta de novo.';
    }
    job = null;
    _saveBooks();
    notifyListeners();
  }

  Future<void> removeBook(Book b) async {
    books.remove(b);
    for (final path in [pdfPath(b), dataPath(b), coverPath(b), pagesPath(b)]) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
    final dir = Directory(comicDir(b));
    if (await dir.exists()) await dir.delete(recursive: true);
    _saveBooks();
    notifyListeners();
  }

  Future<bool> regenerateCover(Book b) async {
    var ok = false;
    final pages = b.isComic ? comicPages(b) : const <String>[];
    if (pages.isNotEmpty) {
      await File(pages.first).copy(coverPath(b));
      ok = true;
    } else if (isEpubFile(pdfPath(b))) {
      final cover = (await readEpub(pdfPath(b))).cover;
      if (cover != null) {
        await File(coverPath(b)).writeAsBytes(cover);
        ok = true;
      }
    } else {
      ok = await renderCover(pdfPath(b), coverPath(b));
    }
    if (ok) {
      await FileImage(File(coverPath(b))).evict();
      b.hasCover = true;
      _saveBooks();
      notifyListeners();
    }
    return ok;
  }

  void renameBook(Book b, String title) {
    if (title.trim().isEmpty) return;
    b.title = title.trim();
    _saveBooks();
    notifyListeners();
  }

  void dismissError() {
    lastError = null;
    notifyListeners();
  }

  static String _cleanTitle(String file) {
    var t = file.replaceAll(RegExp(r'\.(pdf|epub)$', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'[_]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.isEmpty ? 'Sem título' : t;
  }
}

int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final ta = re.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final tb = re.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
  for (var i = 0; i < ta.length && i < tb.length; i++) {
    final na = int.tryParse(ta[i]);
    final nb = int.tryParse(tb[i]);
    final c = (na != null && nb != null) ? na.compareTo(nb) : ta[i].compareTo(tb[i]);
    if (c != 0) return c;
  }
  return ta.length.compareTo(tb.length);
}
