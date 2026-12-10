import 'package:flutter_test/flutter_test.dart';
import 'package:my_spoty_app/services/music_service.dart';

void main() {
  // MusicService is a singleton; these tests set up their own state so they
  // stay independent of each other and of execution order.
  //
  // testWidgets (not plain test) is required because constructing MusicService
  // builds an AudioPlayer, whose constructor kicks off async platform-channel
  // work that the widget-test binding manages for us.
  group('MusicService playback controls', () {
    testWidgets('toggleShuffle flips the flag', (tester) async {
      final music = MusicService();
      final before = music.isShuffle;
      music.toggleShuffle();
      expect(music.isShuffle, isNot(before));
    });

    testWidgets('next() runs the shuffle branch without throwing',
        (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = music.queue.first;
      music.isShuffle = true;

      // Demo library has >1 song, so the random-selection branch executes.
      // Songs have no localPath, so playSong() returns early (no real audio).
      expect(() => music.next(), returnsNormally);
    });

    testWidgets('next() runs the sequential branch without throwing',
        (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = music.queue.first;
      music.isShuffle = false;

      expect(() => music.next(), returnsNormally);
    });

    testWidgets('next() is a no-op when the queue is empty', (tester) async {
      final music = MusicService();
      music.queue.clear();
      music.currentSong = null;
      expect(() => music.next(), returnsNormally);
    });
  });
}
