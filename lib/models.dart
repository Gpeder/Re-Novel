class Book {
  final String id;
  String title;
  String status; // importando | pronto | erro
  bool hasText;
  bool hasCover;
  int chapterCount;
  int chapter; // capítulo onde parou
  int offset; // posição (caractere) dentro do capítulo
  double progress; // 0..1
  int pdfPage; // página no modo PDF original (1-based, 0 = nunca abriu)
  int lastOpened; // millis
  String? group; // coleção (ex.: "Re:Zero"); null = solto na biblioteca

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
  });

  bool get ready => status == 'pronto';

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
      );
}

class Chapter {
  final String title;
  final String text; // parágrafos separados por \n
  final int startPage; // página do PDF (0-based) onde começa

  const Chapter({required this.title, required this.text, required this.startPage});

  factory Chapter.fromJson(Map<String, dynamic> j) => Chapter(
        title: j['title'] as String,
        text: j['text'] as String,
        startPage: j['startPage'] as int? ?? 0,
      );
}
