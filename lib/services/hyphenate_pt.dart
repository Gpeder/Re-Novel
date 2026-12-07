/// Separação de sílabas em português, pra quebrar palavra no fim da linha
/// ("ime-diatamente") como livro de verdade. Regras simples e seguras:
/// - nunca separa vogais (evita errar em hiato/ditongo);
/// - consoante antes de vogal começa sílaba: ca-sa, pe-dra;
/// - grupos que não se separam ficam juntos: br, cr, pl, tr, ch, lh, nh…
/// - os outros pares de consoantes se separam: car-ro, pas-so, ap-to;
/// - sobra no mínimo 2 letras antes e 3 depois do hífen.
library;

const _vowels = 'aeiouáéíóúâêôãõàüy';
const _together = {
  'bl', 'br', 'cl', 'cr', 'dl', 'dr', 'fl', 'fr', 'gl', 'gr', 'kl', 'kr', 'pl', 'pr', //
  'tl', 'tr', 'vl', 'vr', 'ch', 'lh', 'nh',
};

bool _isVowel(String c) => _vowels.contains(c);

final _wordRe = RegExp(r'^([^A-Za-zÀ-ÿ]*)([A-Za-zÀ-ÿ]+(?:-[A-Za-zÀ-ÿ]+)*)([^A-Za-zÀ-ÿ]*)$');

/// Um ponto onde a palavra pode quebrar.
/// [hyphen] = precisa desenhar "-" no fim da linha (falso quando a palavra
/// já tem hífen, tipo "xeque-mate": quebra depois do hífen dela).
class HyphenPoint {
  final int pos;
  final bool hyphen;
  const HyphenPoint(this.pos, this.hyphen);
}

final _cache = <String, List<HyphenPoint>>{};

List<HyphenPoint> hyphenPoints(String token) => _cache.putIfAbsent(token, () => _compute(token));

List<HyphenPoint> _compute(String token) {
  final m = _wordRe.firstMatch(token);
  if (m == null) return const [];
  final pre = m[1]!.length;
  final core = m[2]!;
  final out = <HyphenPoint>[];
  var base = pre;
  final parts = core.split('-');
  for (var k = 0; k < parts.length; k++) {
    final w = parts[k];
    for (final b in _syllables(w.toLowerCase())) {
      out.add(HyphenPoint(base + b, true));
    }
    base += w.length;
    if (k < parts.length - 1) {
      base += 1; // o "-" da palavra composta
      out.add(HyphenPoint(base, false));
    }
  }
  return out;
}

Iterable<int> _syllables(String s) sync* {
  final n = s.length;
  if (n < 6) return;
  var last = 0;
  for (var i = 2; i < n - 2; i++) {
    final c = s[i];
    if (_isVowel(c) || !_isVowel(s[i + 1])) continue; // queremos consoante + vogal
    final prev = s[i - 1];
    int b;
    if (_isVowel(prev)) {
      b = i; // V-CV
    } else if (_together.contains(prev + c)) {
      b = i - 1; // V-CCV (pe-dra, ma-lha)
    } else {
      b = i; // VC-CV (car-ro, pas-so)
    }
    if (b >= 2 && n - b >= 3 && b > last) {
      last = b;
      yield b;
    }
  }
}
