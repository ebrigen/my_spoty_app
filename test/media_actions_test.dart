import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_spoty_app/services/music_service.dart';

/// Tests for the native -> Dart media-action channel
/// ("my_spoty_app/media_actions"), which forwards lock-screen / notification /
/// Control Center button presses (play, pause, toggle, next, previous) to
/// MusicService._onMediaAction.
///
/// This lives in its own file so it gets a fresh isolate: MusicService is a
/// per-isolate singleton, and the audioplayers platform channels must be
/// mocked *before* the first MusicService() construction, otherwise the
/// players' internal `create` future never completes and pause/resume hang.
///
/// The demo songs have no localPath, so playSong() returns early and no real
/// audio is touched. The background-audio channel helpers are guarded by
/// Platform.isAndroid/isIOS and are no-ops on the Linux test host.
///
/// NOTE: the play/pause/toggle assertions live in a single testWidgets on
/// purpose. They drive the real AudioPlayer.resume()/pause() platform calls,
/// and re-using the singleton's players across separate tests leaves the
/// player/position-updater in a state where a later resume() never completes.
/// Keeping the whole resume/pause sequence inside one test (fresh singleton,
/// mocks in place, ends paused) avoids that cross-test wedge. The audio-free
/// actions (next/previous/unknown) are safe to test separately.
void main() {
  const playerChannel = MethodChannel('xyz.luan/audioplayers');
  const globalChannel = MethodChannel('xyz.luan/audioplayers.global');
  const mediaActionChannel = MethodChannel('my_spoty_app/media_actions');
  const codec = StandardMethodCodec();

  /// Pretends the native side (Android PlaybackService / iOS
  /// MediaControlsPlugin) pressed a media button, matching the real wire
  /// format: invokeMethod("mediaAction", arguments: "<action>").
  Future<void> sendMediaAction(WidgetTester tester, String action) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      mediaActionChannel.name,
      codec.encodeMethodCall(MethodCall('mediaAction', action)),
      (ByteData? _) {},
    );
  }

  /// audioplayers talks to two method channels; both must answer or the
  /// player's create/resume futures never complete in the test binding.
  void mockAudioplayers(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      playerChannel,
      (call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      globalChannel,
      (call) async => null,
    );
  }

  group('media action channel', () {
    // Runs first so the singleton is built with mocks in place and the whole
    // resume/pause sequence happens inside one test.
    testWidgets('play, pause and toggle drive playback state',
        (tester) async {
      mockAudioplayers(tester);
      final music = MusicService();
      await tester.pump();

      expect(music.isPlaying, isFalse);

      // iOS Control Center sends a single toggle button: resume.
      await sendMediaAction(tester, 'toggle');
      await tester.pump();
      expect(music.isPlaying, isTrue, reason: 'toggle should resume');

      // Toggle again to pause; this also stops the position updater so the
      // test tears down cleanly (no lingering frame callback).
      await sendMediaAction(tester, 'toggle');
      await tester.pump();
      expect(music.isPlaying, isFalse, reason: 'toggle should pause');

      // Android lock screen sends explicit play/pause: play resumes.
      await sendMediaAction(tester, 'play');
      await tester.pump();
      expect(music.isPlaying, isTrue, reason: 'play should resume');

      // A second 'play' must not flip the state back.
      await sendMediaAction(tester, 'play');
      await tester.pump();
      expect(music.isPlaying, isTrue, reason: 'play while playing is a no-op');

      // Pause pauses.
      await sendMediaAction(tester, 'pause');
      await tester.pump();
      expect(music.isPlaying, isFalse, reason: 'pause should pause');
    });

    testWidgets('next and previous dispatch without throwing',
        (tester) async {
      mockAudioplayers(tester);
      final music = MusicService();
      await tester.pump();

      music.queue
        ..clear()
        ..addAll(music.allSongs);
      music.currentSong = music.queue.first;

      // Demo songs have no localPath, so playSong() returns early: this
      // verifies the channel reaches next()/previous() without real audio.
      await sendMediaAction(tester, 'next');
      await tester.pump();
      await sendMediaAction(tester, 'previous');
      await tester.pump();

      expect(music.isPlaying, isFalse);
    });

    testWidgets('unknown action is ignored', (tester) async {
      mockAudioplayers(tester);
      final music = MusicService();
      await tester.pump();

      await sendMediaAction(tester, 'some-unknown-action');
      await tester.pump();

      expect(music.isPlaying, isFalse);
    });
  });
}