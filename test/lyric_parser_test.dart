import 'package:flutter_test/flutter_test.dart';
import 'package:sodapulse_ios/services/lyric_parser.dart';

void main() {
  test('parses basic LRC', () {
    final lines = LyricParser.parseLrc('[00:12.34]Hello\n[00:15.00]World');
    expect(lines.length, 2);
    expect(lines.first.timeMs, 12340);
    expect(lines.first.text, 'Hello');
  });

  test('merges translation pairs', () {
    final lines = LyricParser.parseLrc(
      '[00:10.00]Hello\n[00:10.00]你好\n[00:20.00]Bye',
    );
    expect(lines.length, 2);
    expect(lines.first.translation, '你好');
  });

  test('parses enhanced LRC words', () {
    final lines = LyricParser.parseLrc(
      '[00:01.00]<00:01.00>Hi <00:01.50>there',
    );
    expect(lines.first.words.length, 2);
    expect(lines.first.words.first.text.trim(), 'Hi');
    expect(lines.first.words.first.durationMs, 500);
  });

  test('parses TTML', () {
    final lines = LyricParser.parseTtml(
      '<p begin="00:01.000" end="00:02.000">Line one</p>',
    );
    expect(lines.length, 1);
    expect(lines.first.timeMs, 1000);
    expect(lines.first.text, 'Line one');
  });
}
