class Book {
  final String id;
  String title;
  String status;
  bool hasText;
  bool hasCover;
  int chapterCount;
  int chapter;
  int offset;
  double progress;
  int pdfPage;
  int lastOpened;
  String? group;
  String kind;
  bool rtl;
  int pageCount;

  Book({
    required this.id,
    required this.title,
    this.status = 'importando',
    this.hasText = true,
    this.hasCover = false,
    this.chapterCount = 0,
    this.chapter = 0,
    this.offset = 0,
    this.progress = 0,
    this.pdfPage = 0,
    this.lastOpened = 0,
    this.group,
    this.kind = 'livro',
    this.rtl = true,
    this.pageCount = 0,
  });

  bool get ready => status == 'pronto';
  bool get isComic => kind == 'quadrinho';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'status': status,
        'hasText': hasText,
        'hasCover': hasCover,
        'chapterCount': chapterCount,
        'chapter': chapter,
        'offset': offset,
        'progress': progress,
        'pdfPage': pdfPage,
        'lastOpened': lastOpened,
        'group': group,
        'kind': kind,
        'rtl': rtl,
        'pageCount': pageCount,
      };

  factory Book.fromJson(Map<String, dynamic> j) => Book(
        id: j['id'] as String,
        title: j['title'] as String,
        status: j['status'] as String? ?? 'pronto',
        hasText: j['hasText'] as bool? ?? true,
        hasCover: j['hasCover'] as bool? ?? false,
        chapterCount: j['chapterCount'] as int? ?? 0,
        chapter: j['chapter'] as int? ?? 0,
        offset: j['offset'] as int? ?? 0,
        progress: (j['progress'] as num?)?.toDouble() ?? 0,
        pdfPage: j['pdfPage'] as int? ?? 0,
        lastOpened: j['lastOpened'] as int? ?? 0,
        group: j['group'] as String?,
        kind: j['kind'] as String? ?? 'livro',
        rtl: j['rtl'] as bool? ?? true,
        pageCount: j['pageCount'] as int? ?? 0,
      );
}

class Chapter {
  final String title;
  final String text;
  final int startPage;

  const Chapter({required this.title, required this.text, required this.startPage});

  factory Chapter.fromJson(Map<String, dynamic> j) => Chapter(
        title: j['title'] as String,
        text: j['text'] as String,
        startPage: j['startPage'] as int? ?? 0,
      );
}
