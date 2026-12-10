import 'dart:io';
import 'dart:async';
import 'dart:math';
import 'package:path_provider/path_provider.dart';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:ffmpeg_kit_min_gpl/ffmpeg_kit.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../models/playlist.dart';
import '../models/song.dart';
import '../models/youtube_search_result.dart';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Default backend server URL. Users can override it in Settings.
const String kDefaultBackendBaseUrl = 'http://192.168.1.66:8000';

/// Method channel for the native side that keeps playback alive and exposes
/// lock-screen / notification media controls.
///
/// Android: handled by the foreground service (PlaybackService) via
/// MainActivity. iOS: handled by the native MediaControlsPlugin
/// (MPNowPlayingInfoCenter + MPRemoteCommandCenter).
const MethodChannel _backgroundAudioChannel =
    MethodChannel('my_spoty_app/background_audio');

/// Method channel used by the native side to forward lock-screen /
/// notification media button presses (play, pause, toggle, next, previous)
/// to Dart.
const MethodChannel _mediaActionChannel =
    MethodChannel('my_spoty_app/media_actions');

class MusicService extends ChangeNotifier {
  static final MusicService _instance = MusicService._internal();
  factory MusicService() => _instance;
  MusicService._internal() {
    _log('MusicService initialized, seeding demo songs');
    // Listen for lock-screen / notification / Control Center media button
    // presses (Android foreground service + iOS MediaControlsPlugin).
    _mediaActionChannel.setMethodCallHandler(_onMediaAction);
    allSongs.addAll([
      Song(
        id: '1',
        title: 'Lush Life',
        artist: 'Zara Larsson',
        youtubeUrl: 'https://www.youtube.com/watch?v=tD4HCZe-tew',
      ),
      Song(
        id: '2',
        title: 'Faded',
        artist: 'Alan Walker',
        youtubeUrl: 'https://www.youtube.com/watch?v=60ItHLz5WEA',
      ),
      Song(
        id: '3',
        title: 'Believer',
        artist: 'Imagine Dragons',
        youtubeUrl: 'https://www.youtube.com/watch?v=7wtfhZwyrcc',
      ),
    ]);
  }

  // Simple log helper
  void _log(String msg) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('[MusicService] $msg');
    }
  }

  // Two players so we can overlap tracks during a crossfade.
  final AudioPlayer _playerA = AudioPlayer();
  final AudioPlayer _playerB = AudioPlayer();
  bool _aActive = true;
  AudioPlayer get _activePlayer => _aActive ? _playerA : _playerB;

  bool _crossfading = false;
  int _crossfadeGen = 0;

  Timer? _sleepTimer;
  DateTime? sleepTimerEndsAt;

  final List<Song> allSongs = [];
  final List<Song> queue = [];
  final List<Playlist> playlists = [];
  Song? currentSong;
  bool isPlaying = false;
  bool isShuffle = false;
  bool isRepeat = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  final Random _random = Random();

  // ---- Settings (persisted) ----
  String backendBaseUrl = kDefaultBackendBaseUrl;
  int crossfadeSeconds = 0;

  void setBackendUrl(String url) {
    final trimmed = url.trim();
    backendBaseUrl = trimmed.isEmpty ? kDefaultBackendBaseUrl : trimmed;
    _log('Backend URL set to: $backendBaseUrl');
    notifyListeners();
    unawaited(saveState());
  }

  void setCrossfadeSeconds(int seconds) {
    crossfadeSeconds = seconds.clamp(0, 12);
    _log('Crossfade set to ${crossfadeSeconds}s');
    notifyListeners();
    unawaited(saveState());
  }

  // ---------------------------------------------------------------------------
  // AUDIO LISTENERS
  // ---------------------------------------------------------------------------
  void attachAudioListeners() {
    _log('Attaching audio listeners');
    _attachPlayer(_playerA);
    _attachPlayer(_playerB);
  }

  void _attachPlayer(AudioPlayer player) {
    player.onPositionChanged.listen((p) {
      // Only track position from the active player, and freeze it while a
      // crossfade is in progress (the incoming player is still silent).
      if (player != _activePlayer || _crossfading) return;
      position = p;
      if (p.inSeconds % 5 == 0) {
        _log('Position changed: ${p.inSeconds}s');
      }
      notifyListeners();
      _maybeStartCrossfade(p);
    });
    player.onDurationChanged.listen((d) {
      if (player != _activePlayer || _crossfading) return;
      duration = d;
      _log('Duration set: ${d.inSeconds}s');
      notifyListeners();
    });
    player.onPlayerComplete.listen((_) {
      if (player != _activePlayer || _crossfading) return;
      _log('Playback complete');
      if (isRepeat && currentSong != null) {
        _log('Repeat is ON, replaying current song: ${currentSong!.title}');
        playSong(currentSong!);
      } else {
        _log('Going to next()');
        next();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // YOUTUBE SEARCH VIA BACKEND
  // ---------------------------------------------------------------------------
  Future<List<YoutubeSearchResult>> searchOnYoutube(String query) async {
    final uri = Uri.parse(
        '$backendBaseUrl/search?q=${Uri.encodeQueryComponent(query)}');
    _log('Calling backend search: $uri');

    final resp = await http.get(uri);
    if (resp.statusCode != 200) {
      _log('Search error: statusCode=${resp.statusCode}, body=${resp.body}');
      throw Exception('Search failed: ${resp.statusCode}');
    }

    final List<dynamic> data = jsonDecode(resp.body) as List<dynamic>;
    final results = data
        .map((e) => YoutubeSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();

    _log('Search returned ${results.length} results');
    return results;
  }

  // ---------------------------------------------------------------------------
  // PLAYBACK
  // ---------------------------------------------------------------------------
  /// Starts the Android foreground service so audio keeps playing when the
  /// app is backgrounded. No-op on other platforms (iOS uses the
  /// UIBackgroundModes audio key instead).
  Future<void> _startBackgroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _backgroundAudioChannel.invokeMethod('start');
    } catch (e) {
      _log('Could not start background service: $e');
    }
  }

  Future<void> _stopBackgroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _backgroundAudioChannel.invokeMethod('stop');
    } catch (e) {
      _log('Could not stop background service: $e');
    }
  }

  /// Pushes the current track's title/artist/duration to the native
  /// MediaSession (Android) / NowPlayingInfoCenter (iOS) so the lock screen
  /// and notification show the right info.
  Future<void> _updateMediaMetadata() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final song = currentSong;
    if (song == null) return;
    try {
      await _backgroundAudioChannel.invokeMethod('updateMetadata', {
        'id': song.id,
        'title': song.title,
        'artist': song.artist,
        'durationMs': duration.inMilliseconds,
      });
    } catch (e) {
      _log('Could not update media metadata: $e');
    }
  }

  /// Pushes the current play/pause state to the native MediaSession
  /// (Android) / NowPlayingInfoCenter (iOS) so the lock screen shows the
  /// right button.
  Future<void> _updateMediaPlaybackState() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await _backgroundAudioChannel.invokeMethod('updatePlaybackState', {
        'playing': isPlaying,
        'positionMs': position.inMilliseconds,
      });
    } catch (e) {
      _log('Could not update media playback state: $e');
    }
  }

  /// Handles media button presses coming from the lock screen / notification
  /// / Control Center.
  Future<void> _onMediaAction(MethodCall call) async {
    final action = call.arguments as String? ?? call.method;
    _log('Media action from system: $action');
    try {
      switch (action) {
        case 'play':
          if (!isPlaying) await pauseResume();
          break;
        case 'pause':
          if (isPlaying) await pauseResume();
          break;
        case 'toggle':
          // iOS Control Center sends a single toggle button.
          await pauseResume();
          break;
        case 'next':
          next();
          break;
        case 'previous':
          previous();
          break;
        default:
          _log('Unknown media action: $action');
      }
    } catch (e) {
      // Never let a player error escape into the channel handler: it would
      // surface as an unhandled async exception and could wedge the native
      // media button state.
      _log('Error handling media action "$action": $e');
    }
  }

  Future<void> playSong(Song song) async {
    _log(
      'playSong called for "${song.title}" (id=${song.id}), localPath=${song.localPath}',
    );
    if (song.localPath == null) {
      _log('Cannot play song, localPath is null');
      return;
    }
    try {
      // A manual selection cancels any in-progress crossfade and resets to
      // player A so state stays predictable.
      _cancelCrossfade();
      await _playerA.stop();
      await _playerB.stop();
      await _playerA.setVolume(1.0);
      await _playerB.setVolume(1.0);
      _aActive = true;

      await _activePlayer.play(DeviceFileSource(song.localPath!));
      currentSong = song;
      isPlaying = true;
      _log('Playback started for "${song.title}"');
      notifyListeners();
      await _startBackgroundService();
      await _updateMediaMetadata();
      await _updateMediaPlaybackState();
    } catch (e) {
      _log('Error in playSong: $e');
    }
  }

  Future<void> pauseResume() async {
    _log('pauseResume called, isPlaying=$isPlaying');
    if (isPlaying) {
      await _activePlayer.pause();
      isPlaying = false;
      _log('Playback paused');
      // Keep the foreground service (and its notification) alive while
      // paused so the user can resume from the lock screen.
      await _updateMediaPlaybackState();
    } else {
      await _activePlayer.resume();
      isPlaying = true;
      _log('Playback resumed');
      await _startBackgroundService();
      await _updateMediaPlaybackState();
    }
    notifyListeners();
  }

  Future<void> seek(Duration d) async {
    _log('Seeking to ${d.inSeconds}s');
    await _activePlayer.seek(d);
  }

  void toggleShuffle() {
    isShuffle = !isShuffle;
    _log('Shuffle toggled: $isShuffle');
    notifyListeners();
  }

  void toggleRepeat() {
    isRepeat = !isRepeat;
    _log('Repeat toggled: $isRepeat');
    notifyListeners();
  }

  /// Returns the song that [next] would play, without playing it.
  /// Used by the crossfade engine to preload the upcoming track.
  Song? peekNextSong() {
    if (queue.isEmpty || currentSong == null) return null;
    final idx = queue.indexOf(currentSong!);
    if (idx < 0) return null;
    int nextIdx;
    if (isShuffle && queue.length > 1) {
      do {
        nextIdx = _random.nextInt(queue.length);
      } while (nextIdx == idx);
    } else {
      nextIdx = (idx + 1) % queue.length;
    }
    return queue[nextIdx];
  }

  void next() {
    _log('next() called');
    final song = peekNextSong();
    if (song == null) {
      _log('Cannot go next: queue empty or currentSong is null');
      return;
    }
    _log('Going next: "${song.title}"');
    playSong(song);
  }

  void previous() {
    _log('previous() called');
    if (queue.isEmpty || currentSong == null) {
      _log('Cannot go previous: queue empty or currentSong is null');
      return;
    }
    final idx = queue.indexOf(currentSong!);
    final prevIdx = (idx - 1 + queue.length) % queue.length;
    _log('Previous index: $prevIdx (from $idx)');
    playSong(queue[prevIdx]);
  }

  // ---------------------------------------------------------------------------
  // QUEUE MANAGEMENT
  // ---------------------------------------------------------------------------
  void removeFromQueue(Song song) {
    queue.remove(song);
    _log('Removed "${song.title}" from queue. Queue length: ${queue.length}');
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    if (newIndex < 0 || newIndex > queue.length) return;
    final song = queue.removeAt(oldIndex);
    queue.insert(newIndex, song);
    _log('Queue reordered: $oldIndex -> $newIndex');
    notifyListeners();
  }

  /// Inserts [song] right after the currently playing one.
  void playNext(Song song) {
    if (currentSong == null) {
      queue.insert(0, song);
    } else {
      final idx = queue.indexOf(currentSong!);
      queue.insert(idx + 1, song);
    }
    _log('Added "${song.title}" after current song');
    notifyListeners();
  }

  void clearQueue() {
    queue.clear();
    _log('Queue cleared');
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // SLEEP TIMER
  // ---------------------------------------------------------------------------
  /// Remaining time before the sleep timer pauses playback, or null if no
  /// timer is active.
  Duration? get sleepTimerRemaining {
    final end = sleepTimerEndsAt;
    if (end == null) return null;
    final remaining = end.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  void setSleepTimer(Duration d) {
    _sleepTimer?.cancel();
    if (d <= Duration.zero) {
      cancelSleepTimer();
      return;
    }
    sleepTimerEndsAt = DateTime.now().add(d);
    _sleepTimer = Timer(d, _onSleepTimerFired);
    _log('Sleep timer set for ${d.inMinutes} minutes');
    notifyListeners();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepTimerEndsAt = null;
    _log('Sleep timer cancelled');
    notifyListeners();
  }

  Future<void> _onSleepTimerFired() async {
    _sleepTimer = null;
    sleepTimerEndsAt = null;
    _log('Sleep timer fired, pausing playback');
    try {
      if (isPlaying) {
        await _activePlayer.pause();
        isPlaying = false;
        await _stopBackgroundService();
      }
    } catch (e) {
      _log('Error pausing on sleep timer: $e');
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // CROSSFADE
  // ---------------------------------------------------------------------------
  void _cancelCrossfade() {
    _crossfadeGen++;
    _crossfading = false;
  }

  void _maybeStartCrossfade(Duration pos) {
    if (crossfadeSeconds <= 0 || _crossfading || !isPlaying) return;
    if (duration <= Duration.zero) return;
    final remaining = duration - pos;
    if (remaining > Duration(seconds: crossfadeSeconds)) return;
    final nextSong = peekNextSong();
    if (nextSong == null || nextSong.localPath == null) return;
    unawaited(_startCrossfade(nextSong, remaining));
  }

  Future<void> _startCrossfade(Song nextSong, Duration remaining) async {
    final gen = ++_crossfadeGen;
    _crossfading = true;
    _log('Starting crossfade to "${nextSong.title}"');

    final incoming = _aActive ? _playerB : _playerA;
    final outgoing = _activePlayer;

    try {
      await incoming.setVolume(0.0);
      await incoming.play(DeviceFileSource(nextSong.localPath!));

      // Fade over the shorter of: remaining track time, configured crossfade.
      final fadeMs =
          remaining.inMilliseconds.clamp(0, crossfadeSeconds * 1000);
      const steps = 20;
      final stepMs = fadeMs ~/ steps;

      for (var i = 1; i <= steps; i++) {
        if (gen != _crossfadeGen) return; // cancelled by user action
        await Future<void>.delayed(Duration(milliseconds: stepMs));
        if (gen != _crossfadeGen) return;
        final t = i / steps;
        await incoming.setVolume(t);
        await outgoing.setVolume(1.0 - t);
      }
      if (gen != _crossfadeGen) return;

      await outgoing.stop();
      await outgoing.setVolume(1.0);
      _aActive = !_aActive;
      currentSong = nextSong;
      _crossfading = false;
      _log('Crossfade complete, now playing "${nextSong.title}"');
      notifyListeners();
      unawaited(_updateMediaMetadata());
    } catch (e) {
      _log('Crossfade error: $e');
      _cancelCrossfade();
      try {
        await incoming.stop();
        await incoming.setVolume(1.0);
        await outgoing.setVolume(1.0);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // FAVORITES / PLAYLISTS
  // ---------------------------------------------------------------------------
  void toggleFavorite(Song song) {
    song.isFavorite = !song.isFavorite;
    _log('Favorite toggled for "${song.title}": ${song.isFavorite}');
    notifyListeners();
    unawaited(saveState());
  }

  List<Song> get favorites => allSongs.where((s) => s.isFavorite).toList();

  void addToQueue(Song song) {
    if (!queue.contains(song)) {
      queue.add(song);
      _log('Added "${song.title}" to queue. Queue length: ${queue.length}');
    } else {
      _log('"${song.title}" already in queue');
    }
    notifyListeners();
  }

  void addToPlaylist(String name, Song song) {
    _log('addToPlaylist called: playlist="$name", song="${song.title}"');
    final found = playlists.where((p) => p.name == name).toList();
    if (found.isEmpty) {
      _log('Playlist not found, creating new');
      playlists.add(Playlist(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        songIds: [song.id],
      ));
    } else {
      final p = found.first;
      if (!p.songIds.contains(song.id)) {
        p.songIds.add(song.id);
        _log('Added song to existing playlist "$name"');
      } else {
        _log('Song already in playlist "$name"');
      }
    }
    notifyListeners();
    unawaited(saveState());
  }

  Playlist createPlaylist(String name) {
    _log('createPlaylist called: "$name"');
    final pl = Playlist(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      songIds: [],
    );
    playlists.add(pl);
    notifyListeners();
    unawaited(saveState());
    return pl;
  }

  /// Songs of [p] in the order stored in the playlist (not library order).
  List<Song> songsInPlaylist(Playlist p) {
    final byId = {for (final s in allSongs) s.id: s};
    return p.songIds.map((id) => byId[id]).whereType<Song>().toList();
  }

  void removeFromPlaylist(Playlist p, Song song) {
    p.songIds.remove(song.id);
    _log('Removed "${song.title}" from playlist "${p.name}"');
    notifyListeners();
    unawaited(saveState());
  }

  void reorderPlaylist(Playlist p, int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= p.songIds.length) return;
    if (newIndex < 0 || newIndex > p.songIds.length) return;
    final id = p.songIds.removeAt(oldIndex);
    p.songIds.insert(newIndex, id);
    _log('Playlist "${p.name}" reordered: $oldIndex -> $newIndex');
    notifyListeners();
    unawaited(saveState());
  }

  void renamePlaylist(Playlist p, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    p.name = trimmed;
    _log('Playlist renamed to "$trimmed"');
    notifyListeners();
    unawaited(saveState());
  }

  void deletePlaylist(Playlist p) {
    playlists.remove(p);
    _log('Playlist "${p.name}" deleted');
    notifyListeners();
    unawaited(saveState());
  }

  void setPlaylistStyle(Playlist p, {String? icon, int? colorValue}) {
    if (icon != null) p.icon = icon;
    if (colorValue != null) p.colorValue = colorValue;
    _log('Playlist "${p.name}" style updated');
    notifyListeners();
    unawaited(saveState());
  }

  // ---------------------------------------------------------------------------
  // DOWNLOAD (BACKEND)
  // ---------------------------------------------------------------------------
  Future<void> downloadSong(Song song) async {
    _log('downloadSong called for "${song.title}" (id=${song.id})');
    song.isDownloading = true;
    song.downloadProgress = 0.0;
    notifyListeners();

    try {
      final songsDir = await _getSongsDirectory();
      final outPath = '${songsDir.path}/${song.id}.mp3';

      if (File(outPath).existsSync()) {
        _log('File already exists, skipping download. Marking song as ready.');
        song.localPath = outPath;
        song.isDownloading = false;
        song.downloadProgress = 1.0;
        notifyListeners();
        await saveState();
        return;
      }

      // 👉 estrai videoId da YouTube URL
      final videoId = Uri.parse(song.youtubeUrl).queryParameters['v'] ?? '';
      if (videoId.isEmpty) {
        throw Exception('Invalid YouTube URL: missing video id');
      }

      final downloadedPath = await _downloadFromBackend(videoId, song);

      song.localPath = downloadedPath;
      song.downloadProgress = 1.0;
      song.isDownloading = false;
      _log('Download completed successfully for "${song.title}"');
      notifyListeners();
      await saveState();
    } catch (e) {
      song.isDownloading = false;
      song.downloadProgress = 0.0;
      notifyListeners();
      await saveState();
      _log('Download error (backend): $e');
    }
  }

  // ---------------------------------------------------------------------------
  // DOWNLOAD (YOUTUBE DIRECT + FFMPEG)
  // ---------------------------------------------------------------------------
  Future<void> downloadSongYouTube(Song song) async {
    _log('downloadSongYouTube called for "${song.title}" (id=${song.id})');
    song.isDownloading = true;
    song.downloadProgress = 0.0;
    notifyListeners();

    try {
      final songsDir = await _getSongsDirectory();
      _log('Songs directory: ${songsDir.path}');
      final outPath = '${songsDir.path}/${song.id}.mp3';
      _log('Target mp3 path: $outPath');

      if (File(outPath).existsSync()) {
        _log('File already exists, skipping download. Marking song as ready.');
        song.localPath = outPath;
        song.isDownloading = false;
        song.downloadProgress = 1.0;
        notifyListeners();
        await saveState();
        return;
      }

      final uri = Uri.parse(song.youtubeUrl);
      _log('Parsed URI: $uri');

      late final String downloadedPath;

      if (uri.host.contains('youtube.com') || uri.host.contains('youtu.be')) {
        _log('Detected YouTube URL, calling _downloadFromYoutube');
        downloadedPath = await _downloadFromYoutube(song);
      } else {
        _log('Detected direct URL, calling _downloadDirect');
        downloadedPath = await _downloadDirect(uri, song);
      }

      _log(
        'Download finished, path: $downloadedPath, '
        'exists=${File(downloadedPath).existsSync()}',
      );

      if (!File(downloadedPath).existsSync()) {
        throw Exception(
          'Failed to download source media (file does not exist).',
        );
      }

      final cmd =
          '-y -i "$downloadedPath" -vn -acodec libmp3lame -b:a 192k "$outPath"';
      _log('Starting FFmpeg conversion with command: $cmd');
      final session = await FFmpegKit.execute(cmd);
      final rc = await session.getReturnCode();
      _log('FFmpeg return code: ${rc?.getValue()}');
      if (rc == null || !rc.isValueSuccess()) {
        throw Exception('FFmpeg conversion failed (code: ${rc?.getValue()}).');
      }

      try {
        _log('Deleting temporary file: $downloadedPath');
        File(downloadedPath).deleteSync();
      } catch (e) {
        _log('Failed to delete temporary file: $e');
      }

      song.localPath = outPath;
      song.downloadProgress = 1.0;
      song.isDownloading = false;
      _log(
        'Download + conversion completed successfully for "${song.title}"',
      );
      notifyListeners();
      await saveState();
    } catch (e) {
      song.isDownloading = false;
      song.downloadProgress = 0.0;
      notifyListeners();
      _log('Download/convert error: $e');
    }
  }

  Future<String> _downloadFromBackend(String videoId, Song song) async {
    final uri = Uri.parse('$backendBaseUrl/download/$videoId');
    _log('_downloadFromBackend: GET $uri');

    final songsDir = await _getSongsDirectory();
    final outPath = '${songsDir.path}/${song.id}.mp3';

    final request = await HttpClient().getUrl(uri);
    final response = await request.close();

    if (response.statusCode != 200) {
      throw Exception('Backend returned status ${response.statusCode}');
    }

    final file = File(outPath);
    final sink = file.openWrite();

    final total = response.contentLength;
    var received = 0;

    await for (final chunk in response) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) {
        song.downloadProgress = received / total;
        notifyListeners();
      }
    }

    await sink.close();

    _log('_downloadFromBackend completed, saved to $outPath');
    return outPath;
  }

  // ---------------------------------------------------------------------------
  // YOUTUBE + DIRECT DOWNLOAD HELPERS
  // ---------------------------------------------------------------------------
  Future<String> _downloadFromYoutube(Song song) async {
    _log(
      '_downloadFromYoutube started for "${song.title}" (${song.youtubeUrl})',
    );
    final youtube = yt.YoutubeExplode();
    try {
      final videoId = yt.VideoId(song.youtubeUrl);
      _log('Parsed VideoId: $videoId');

      final manifest = await youtube.videos.streamsClient.getManifest(videoId);
      _log(
        'Got manifest. AudioOnly streams count: ${manifest.audioOnly.length}',
      );

      final audioOnly = manifest.audioOnly;
      if (audioOnly.isEmpty) {
        throw Exception('No audio stream available for this URL.');
      }

      yt.AudioOnlyStreamInfo bestAudio;
      final m4aCandidates = audioOnly.where(
        (s) => s.audioCodec.toLowerCase().contains('mp4a'),
      );
      if (m4aCandidates.isNotEmpty) {
        bestAudio = m4aCandidates.reduce(
          (a, b) => a.bitrate.bitsPerSecond >= b.bitrate.bitsPerSecond ? a : b,
        );
      } else {
        bestAudio = audioOnly.withHighestBitrate();
      }

      final bitrateKbps = (bestAudio.bitrate.bitsPerSecond / 1000).round();
      _log(
        'Chosen audio stream: '
        'itag=${bestAudio.tag}, '
        'bitrate=${bitrateKbps}kbps, '
        'container=${bestAudio.container.name}, '
        'size=${bestAudio.size.totalMegaBytes.toStringAsFixed(2)}MB',
      );
      _log('Stream URL: ${bestAudio.url}');

      final tmpDir = await getTemporaryDirectory();
      _log('Temporary directory: ${tmpDir.path}');
      final ext = bestAudio.container.name;
      final tmpAudioPath = '${tmpDir.path}/${song.id}_audio.$ext';
      _log('Temporary audio file path: $tmpAudioPath');

      final rawStream = youtube.videos.streamsClient.get(bestAudio);

      final timedStream = rawStream.timeout(
        const Duration(seconds: 20),
        onTimeout: (sink) {
          _log(
            'Timeout while downloading audio stream (no data received for 20s)',
          );
          sink.close();
        },
      );

      final file = File(tmpAudioPath);
      final sink = file.openWrite();
      final total = bestAudio.size.totalBytes;
      var received = 0;

      _log('Starting to download audio stream...');
      var lastLoggedPercent = -1;

      try {
        await for (final data in timedStream) {
          received += data.length;
          sink.add(data);

          if (total > 0) {
            final progress = received / total;
            song.downloadProgress = progress * 0.85;
            notifyListeners();

            final percent = (progress * 100).floor();
            if (percent ~/ 10 != lastLoggedPercent ~/ 10) {
              lastLoggedPercent = percent;
              _log(
                'YouTube audio download progress: $percent% '
                '(received=$received / total=$total bytes)',
              );
            }
          } else {
            if (received ~/ (1024 * 1024) != lastLoggedPercent) {
              lastLoggedPercent = received ~/ (1024 * 1024);
              _log(
                'YouTube audio download received ~${lastLoggedPercent}MB '
                '(total unknown)',
              );
            }
          }
        }
        await sink.close();

        if (received == 0) {
          throw Exception(
            'No data received from audio stream (received=0 bytes)',
          );
        }

        _log('YouTube audio download completed. Saved to $tmpAudioPath');
        return tmpAudioPath;
      } on TimeoutException catch (e) {
        _log('TimeoutException while reading audio stream: $e');
        try {
          await sink.close();
        } catch (_) {}
        rethrow;
      } catch (e, st) {
        _log('ERROR while reading audio stream: $e');
        _log('Stacktrace:\n$st');
        try {
          await sink.close();
        } catch (_) {}
        rethrow;
      }
    } finally {
      youtube.close();
      _log('_downloadFromYoutube finished for "${song.title}"');
    }
  }

  Future<String> _downloadDirect(Uri uri, Song song) async {
    _log('_downloadDirect started for "${song.title}" from $uri');
    final tmpDir = await getTemporaryDirectory();
    _log('Temporary directory: ${tmpDir.path}');
    final tmpVideoPath = '${tmpDir.path}/${song.id}_source';
    _log('Temporary source file path: $tmpVideoPath');

    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      _log('HTTP GET sent');
      final response = await request.close();
      _log(
        'HTTP response status: ${response.statusCode}, '
        'contentLength: ${response.contentLength}',
      );

      final file = File(tmpVideoPath);
      final sink = file.openWrite();
      final total = response.contentLength;
      var received = 0;
      var lastLoggedPercent = -1;

      await for (final data in response) {
        sink.add(data);
        received += data.length;
        if (total > 0) {
          final progress = received / total;
          song.downloadProgress = progress * 0.85;
          notifyListeners();

          final percent = (progress * 100).floor();
          if (percent ~/ 10 != lastLoggedPercent ~/ 10) {
            lastLoggedPercent = percent;
            _log('Direct download progress: $percent%');
          }
        }
      }
      await sink.close();
      _log('Direct download completed. Saved to $tmpVideoPath');
      return tmpVideoPath;
    } finally {
      client.close();
      _log('_downloadDirect finished for "${song.title}"');
    }
  }

  // ---------------------------------------------------------------------------
  // PERSISTENT SONGS DIRECTORY + RESTORE
  // ---------------------------------------------------------------------------
  Future<Directory> _getSongsDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final songsDir = Directory('${docsDir.path}/songs');
    if (!songsDir.existsSync()) {
      songsDir.createSync(recursive: true);
      _log('Created songs directory at: ${songsDir.path}');
    }
    return songsDir;
  }

  /// Da chiamare una volta all'avvio dell'app
  Future<void> restoreDownloadedSongs() async {
    _log('restoreDownloadedSongs() called');

    final songsDir = await _getSongsDirectory();
    if (!songsDir.existsSync()) {
      _log('Songs directory does not exist yet, nothing to restore');
      return;
    }

    final entities = songsDir.listSync();
    _log('Found ${entities.length} entries in songs directory');

    for (final entity in entities) {
      if (entity is! File) continue;
      if (!entity.path.endsWith('.mp3')) continue;

      final fileName = entity.uri.pathSegments.last; // es: "1.mp3"
      final songId = fileName.substring(0, fileName.length - 4); // "1"

      try {
        final song = allSongs.firstWhere((s) => s.id == songId);
        song.localPath = entity.path;
        song.downloadProgress = 1.0;
        song.isDownloading = false;
        _log('Restored localPath for song "${song.title}" (id=$songId)');
      } catch (_) {
        _log(
          'No Song in allSongs for file "$fileName" (id=$songId) – skipping',
        );
      }
    }

    notifyListeners();
  }

  Future<File> _getStateFile() async {
    final docsDir = await getApplicationDocumentsDirectory();
    return File('${docsDir.path}/music_state.json');
  }

  Map<String, dynamic> _playlistToJson(Playlist p) {
    return {
      'id': p.id,
      'name': p.name,
      'songIds': p.songIds,
      'icon': p.icon,
      'colorValue': p.colorValue,
    };
  }

  Playlist _playlistFromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id'] as String,
      name: json['name'] as String,
      songIds: List<String>.from(json['songIds'] as List<dynamic>),
      icon: json['icon'] as String? ?? '🎵',
      colorValue: json['colorValue'] as int? ?? 0xFF1DB954,
    );
  }

  Song _songFromJson(Map<String, dynamic> json) {
    return Song(
      id: json['id'] as String,
      title: json['title'] as String,
      artist: json['artist'] as String,
      youtubeUrl: json['youtubeUrl'] as String,
      localPath: json['localPath'] as String?,
      isDownloading: json['isDownloading'] as bool? ?? false,
      downloadProgress: (json['downloadProgress'] as num?)?.toDouble() ?? 0.0,
      isFavorite: json['isFavorite'] as bool? ?? false,
    );
  }

  Map<String, dynamic> _songToJson(Song s) {
    return {
      'id': s.id,
      'title': s.title,
      'artist': s.artist,
      'youtubeUrl': s.youtubeUrl,
      'localPath': s.localPath,
      'isDownloading': s.isDownloading,
      'downloadProgress': s.downloadProgress,
      'isFavorite': s.isFavorite,
    };
  }

  // ---- SALVA STATO SU DISCO ----
  Future<void> saveState() async {
    try {
      final file = await _getStateFile();
      final data = {
        'songs': allSongs.map(_songToJson).toList(),
        'playlists': playlists.map(_playlistToJson).toList(),
        'backendBaseUrl': backendBaseUrl,
        'crossfadeSeconds': crossfadeSeconds,
      };
      await file.writeAsString(jsonEncode(data), flush: true);
      _log('State saved to ${file.path}');
    } catch (e) {
      _log('Error saving state: $e');
    }
  }

  // ---- CARICA STATO DA DISCO ----
  Future<void> loadState() async {
    try {
      final file = await _getStateFile();
      if (!file.existsSync()) {
        _log('State file does not exist, keeping demo songs');
        // ma riallineiamo gli mp3 eventualmente già esistenti
        await restoreDownloadedSongs();
        return;
      }

      final text = await file.readAsString();
      final decoded = jsonDecode(text) as Map<String, dynamic>;

      final songsJson = (decoded['songs'] as List<dynamic>? ?? []);
      final playlistsJson = (decoded['playlists'] as List<dynamic>? ?? []);

      allSongs
        ..clear()
        ..addAll(
          songsJson
              .map((e) => _songFromJson(e as Map<String, dynamic>))
              .toList(),
        );

      playlists
        ..clear()
        ..addAll(
          playlistsJson
              .map((e) => _playlistFromJson(e as Map<String, dynamic>))
              .toList(),
        );

      backendBaseUrl =
          decoded['backendBaseUrl'] as String? ?? kDefaultBackendBaseUrl;
      crossfadeSeconds =
          (decoded['crossfadeSeconds'] as num?)?.toInt() ?? 0;

      _log(
        'State loaded: ${allSongs.length} songs, '
        '${playlists.length} playlists',
      );

      // Assicuriamoci che localPath punti solo a file che esistono davvero
      await restoreDownloadedSongs();

      notifyListeners();
    } catch (e) {
      _log('Error loading state: $e');
    }
  }
}
