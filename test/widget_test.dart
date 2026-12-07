import 'package:flutter_test/flutter_test.dart';
import 'package:leitor_novels/services/pdf_import.dart';

void main() {
  test('junta linhas e detecta capítulos', () {
    final chapters = buildChapters([
      'Capítulo 1\nO começo\nEle abriu os olhos e viu\na loja de frutas.\n12',
      'Era tudo estranho.',
    ]);
    expect(chapters.length, 1);
    expect(chapters.first['title'], 'Capítulo 1 — O começo');
    expect((chapters.first['text'] as String).contains('viu a loja'), true);
  });
}
