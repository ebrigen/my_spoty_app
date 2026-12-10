import 'package:flutter_test/flutter_test.dart';
import 'package:my_spoty_app/models/song.dart';
import 'package:my_spoty_app/services/music_service.dart';

Song _testSong(String id) => Song(
      id: id,
      title: 'Test $id',
      artist: 'Tester',
      youtubeUrl: 'https://youtube.com/watch?v=$id',
    );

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

  group('peekNextSong', () {
    testWidgets('returns the following song in sequential mode',
        (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = music.queue.first;
      music.isShuffle = false;

      expect(music.peekNextSong(), same(music.queue[1]));
    });

    testWidgets('wraps around at the end of the queue', (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = music.queue.last;
      music.isShuffle = false;

      expect(music.peekNextSong(), same(music.queue.first));
    });

    testWidgets('returns null when the queue is empty', (tester) async {
      final music = MusicService();
      music.queue.clear();
      music.currentSong = null;
      expect(music.peekNextSong(), isNull);
    });

    testWidgets('returns null when currentSong is not in the queue',
        (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = _testSong('not-in-queue');
      expect(music.peekNextSong(), isNull);
    });
  });

  group('Queue management', () {
    testWidgets('removeFromQueue removes the song', (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      final song = music.queue.first;
      final len = music.queue.length;

      music.removeFromQueue(song);

      expect(music.queue, isNot(contains(song)));
      expect(music.queue.length, len - 1);
    });

    testWidgets('reorderQueue moves a song to the new index', (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      final first = music.queue.first;

      music.reorderQueue(0, music.queue.length - 1);

      expect(music.queue.last, same(first));
      expect(music.queue.length, greaterThan(1));
    });

    testWidgets('reorderQueue ignores out-of-range indices', (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      final snapshot = List.of(music.queue);

      music.reorderQueue(-1, 0);
      music.reorderQueue(0, music.queue.length + 5);

      expect(music.queue, snapshot);
    });

    testWidgets('playNext inserts right after the current song',
        (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = music.queue.first;
      final extra = _testSong('play-next-extra');

      music.playNext(extra);

      expect(music.queue[1], same(extra));
    });

    testWidgets('playNext inserts at the front when nothing is playing',
        (tester) async {
      final music = MusicService();
      music.queue.clear();
      music.currentSong = null;
      final extra = _testSong('play-next-front');

      music.playNext(extra);

      expect(music.queue.first, same(extra));
    });

    testWidgets('clearQueue empties the queue', (tester) async {
      final music = MusicService();
      music.queue
        ..clear()
        ..addAll(music.allSongs);

      music.clearQueue();

      expect(music.queue, isEmpty);
    });
  });

  group('Sleep timer', () {
    testWidgets('setSleepTimer sets end time and remaining', (tester) async {
      final music = MusicService();
      music.setSleepTimer(const Duration(minutes: 30));

      expect(music.sleepTimerEndsAt, isNotNull);
      final remaining = music.sleepTimerRemaining;
      expect(remaining, isNotNull);
      expect(remaining!.inMinutes, inInclusiveRange(28, 30));

      music.cancelSleepTimer(); // avoid a pending timer at test end
    });

    testWidgets('cancelSleepTimer clears the timer', (tester) async {
      final music = MusicService();
      music.setSleepTimer(const Duration(minutes: 15));

      music.cancelSleepTimer();

      expect(music.sleepTimerEndsAt, isNull);
      expect(music.sleepTimerRemaining, isNull);
    });

    testWidgets('timer fires and clears itself', (tester) async {
      final music = MusicService();
      music.setSleepTimer(const Duration(milliseconds: 100));

      await tester.pump(const Duration(milliseconds: 150));

      expect(music.sleepTimerEndsAt, isNull);
      expect(music.sleepTimerRemaining, isNull);
      // Nothing was playing, so playback state is untouched.
      expect(music.isPlaying, isFalse);
    });

    testWidgets('non-positive duration cancels an existing timer',
        (tester) async {
      final music = MusicService();
      music.setSleepTimer(const Duration(minutes: 10));

      music.setSleepTimer(Duration.zero);

      expect(music.sleepTimerEndsAt, isNull);
      expect(music.sleepTimerRemaining, isNull);
    });
  });

  group('Playlist management', () {
    testWidgets('songsInPlaylist returns songs in stored order',
        (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Order Test');
      final songs = music.allSongs.take(3).toList();
      for (final s in songs) {
        music.addToPlaylist(p.name, s);
      }

      expect(music.songsInPlaylist(p).map((s) => s.id),
          songs.map((s) => s.id));
    });

    testWidgets('reorderPlaylist moves song ids', (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Reorder Test');
      final songs = music.allSongs.take(3).toList();
      for (final s in songs) {
        music.addToPlaylist(p.name, s);
      }

      music.reorderPlaylist(p, 0, 2);

      expect(p.songIds, [songs[1].id, songs[2].id, songs[0].id]);
    });

    testWidgets('removeFromPlaylist removes the song', (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Remove Test');
      final song = music.allSongs.first;
      music.addToPlaylist(p.name, song);

      music.removeFromPlaylist(p, song);

      expect(p.songIds, isNot(contains(song.id)));
    });

    testWidgets('renamePlaylist updates the name', (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Old Name');

      music.renamePlaylist(p, '  New Name  ');

      expect(p.name, 'New Name');
    });

    testWidgets('renamePlaylist ignores blank names', (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Keep Me');

      music.renamePlaylist(p, '   ');

      expect(p.name, 'Keep Me');
    });

    testWidgets('deletePlaylist removes the playlist', (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Doomed');

      music.deletePlaylist(p);

      expect(music.playlists, isNot(contains(p)));
    });

    testWidgets('setPlaylistStyle updates icon and color', (tester) async {
      final music = MusicService();
      final p = music.createPlaylist('Style Test');

      music.setPlaylistStyle(p, icon: '🔥', colorValue: 0xFF123456);

      expect(p.icon, '🔥');
      expect(p.colorValue, 0xFF123456);
    });
  });

  group('Settings', () {
    testWidgets('setCrossfadeSeconds clamps to 0..12', (tester) async {
      final music = MusicService();

      music.setCrossfadeSeconds(99);
      expect(music.crossfadeSeconds, 12);

      music.setCrossfadeSeconds(-5);
      expect(music.crossfadeSeconds, 0);

      music.setCrossfadeSeconds(6);
      expect(music.crossfadeSeconds, 6);
    });

    testWidgets('setBackendUrl stores the trimmed url', (tester) async {
      final music = MusicService();

      music.setBackendUrl('  http://example.com:8000  ');
      expect(music.backendBaseUrl, 'http://example.com:8000');
    });

    testWidgets('setBackendUrl falls back to default when blank',
        (tester) async {
      final music = MusicService();

      music.setBackendUrl('   ');
      expect(music.backendBaseUrl, kDefaultBackendBaseUrl);
    });
  });
}