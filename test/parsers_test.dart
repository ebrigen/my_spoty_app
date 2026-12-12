import 'package:flutter_test/flutter_test.dart';
import 'package:my_spoty_app/models/lyrics.dart';
import 'package:my_spoty_app/services/cover_service.dart';

void main() {
  group('Lyrics.parse', () {
    test('reads synced LRC, skips tag lines, sorts repeated stamps', () {
      final l = Lyrics.parse(
          '[ar:Adele]\n[00:06.04]Hello\n[00:11.7] World\n[01:02.50][00:30.5]Chorus')!;
      expect(l.synced, isTrue);
      expect(l.lines.map((e) => e.text), ['Hello', 'World', 'Chorus', 'Chorus']);
      expect(l.lines.first.time, const Duration(seconds: 6, milliseconds: 40));
    });

    test('currentIndex follows the position', () {
      final l = Lyrics.parse('[00:06.00]a\n[00:30.00]b')!;
      expect(l.currentIndex(const Duration(seconds: 1)), -1);
      expect(l.currentIndex(const Duration(seconds: 7)), 0);
      expect(l.currentIndex(const Duration(seconds: 31)), 1);
    });

    test('plain text and empty input', () {
      final l = Lyrics.parse('[ti:x]\nline one\nline two')!;
      expect(l.synced, isFalse);
      expect(l.lines.map((e) => e.text), ['line one', 'line two']);
      expect(Lyrics.parse('   '), isNull);
    });
  });

  group('CoverService.parse', () {
    test('splits "Artist - Song" and strips noise', () {
      final (artist, track) =
          CoverService.parse('SomeChannel', 'Adele - Hello (Official Video) [HD]');
      expect(artist, 'Adele');
      expect(track, 'Hello');
    });

    test('uses the cleaned channel when the title has no artist', () {
      final (artist, track) = CoverService.parse('Adele - Topic', 'Hello');
      expect(artist, 'Adele');
      expect(track, 'Hello');
    });

    test('drops featured artists', () {
      final (_, track) = CoverService.parse('X', 'A - Song ft. Someone');
      expect(track, 'Song');
    });
  });
}
