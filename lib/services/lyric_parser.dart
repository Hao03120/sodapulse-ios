/// SodaPulse iOS — lyric parsers (LRC / enhanced LRC / TTML).
library;

import '../core/models.dart';

final RegExp _tagRe = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
final RegExp _metaRe = RegExp(r'^\[(ti|ar|al|by|offset):(.*)\]$');
final RegExp _wordRe = RegExp(
  r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>([^<]*)',
);

class LyricParser {
  static List<LyricLine> parseLrc(String raw) {
    final lines = <LyricLine>[];
    final trans = <int, String>{};

    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final meta = _metaRe.firstMatch(line);
      if (meta != null) continue;

      final stamps = <int>[];
      var rest = line;
      while (true) {
        final m = _tagRe.firstMatch(rest);
        if (m == null || m.start != 0) break;
        stamps.add(_toMs(m));
        rest = rest.substring(m.end).trimLeft();
      }
      if (stamps.isEmpty) continue;

      if (rest.isEmpty) continue;

      final words = _parseWords(rest);
      final text = words.isEmpty ? rest : words.map((w) => w.text).join();

      for (final ms in stamps) {
        lines.add(LyricLine(timeMs: ms, text: text, words: words));
      }
      // Translation pair: same timestamp appearing twice is merged below.
      for (final ms in stamps) {
        trans[ms] = text;
      }
    }

    lines.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    return _mergeTranslations(lines);
  }

  static List<LyricLine> _mergeTranslations(List<LyricLine> lines) {
    // Duplicate timestamps: first line wins, second becomes the translation.
    final out = <LyricLine>[];
    for (final l in lines) {
      if (out.isNotEmpty &&
          out.last.timeMs == l.timeMs &&
          out.last.translation == null) {
        final prev = out.removeLast();
        out.add(
          LyricLine(
            timeMs: prev.timeMs,
            text: prev.text,
            translation: l.text,
            words: prev.words,
          ),
        );
      } else {
        out.add(l);
      }
    }
    return out;
  }

  static List<LyricWord> _parseWords(String text) {
    final words = <LyricWord>[];
    for (final m in _wordRe.allMatches(text)) {
      final ms = _toMs(m);
      words.add(LyricWord(m.group(4) ?? '', ms, 0));
    }
    if (words.length > 1) {
      for (var i = 0; i < words.length - 1; i++) {
        final dur = words[i + 1].startMs - words[i].startMs;
        words[i] = LyricWord(
          words[i].text,
          words[i].startMs,
          dur < 0 ? 0 : dur,
        );
      }
    }
    return words;
  }

  static int _toMs(RegExpMatch m) {
    final min = int.tryParse(m.group(1) ?? '0') ?? 0;
    final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
    final fracRaw = m.group(3) ?? '0';
    final frac = int.tryParse(fracRaw.padRight(3, '0').substring(0, 3)) ?? 0;
    return min * 60000 + sec * 1000 + frac;
  }

  /// Minimal TTML (Apple Music style) parser: <p begin=".." end="..">text</p>.
  static List<LyricLine> parseTtml(String xml) {
    final out = <LyricLine>[];
    final pRe = RegExp(
      r'<p[^>]*begin="([^"]+)"[^>]*>(.*?)</p>',
      dotAll: true,
      caseSensitive: false,
    );
    for (final m in pRe.allMatches(xml)) {
      final ms = _parseClock(m.group(1) ?? '');
      final body = (m.group(2) ?? '').replaceAll(RegExp(r'<[^>]+>'), '').trim();
      if (body.isEmpty) continue;
      out.add(LyricLine(timeMs: ms, text: body));
    }
    out.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    return out;
  }

  static int _parseClock(String s) {
    // "1:23.456" or "00:01:23.456"
    final parts = s.split(':');
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]) ?? 0;
      final secParts = parts[1].split('.');
      final sec = int.tryParse(secParts[0]) ?? 0;
      final ms = secParts.length > 1
          ? int.tryParse(secParts[1].padRight(3, '0').substring(0, 3)) ?? 0
          : 0;
      return m * 60000 + sec * 1000 + ms;
    }
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      final secParts = parts[2].split('.');
      final sec = int.tryParse(secParts[0]) ?? 0;
      final ms = secParts.length > 1
          ? int.tryParse(secParts[1].padRight(3, '0').substring(0, 3)) ?? 0
          : 0;
      return h * 3600000 + m * 60000 + sec * 1000 + ms;
    }
    return 0;
  }
}
