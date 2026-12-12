import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/lyrics.dart';
import '../models/song.dart';
import 'cover_service.dart';

/// Lyrics timed from the audio by the server (Whisper).
class ServerLyrics {
  final Lyrics lyrics;

  /// "aligned": real lyrics text with timing taken from the audio.
  /// "transcribed": no lyrics text found, these are Whisper's own words.
  final String source;
  const ServerLyrics(this.lyrics, this.source);
}

/// Lyrics for a song, from (1) the MP3's own tags, (2) the on-disk cache,
/// (3) LRCLIB (free, no key). "Not found" is cached too.
class LyricsService {
  LyricsService._();
  static final LyricsService instance = LyricsService._();

  final Map<String, String> _cache = {}; // key -> raw LRC/plain text, '' = none
  final Map<String, Future<Lyrics?>> _inFlight = {};
  Future<void>? _loading;

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/lyrics_cache.json');
  }

  Future<void> _load() => _loading ??= () async {
        try {
          final f = await _file();
          if (f.existsSync()) {
            final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
            _cache.addAll(m.map((k, v) => MapEntry(k, v as String)));
          }
        } catch (e) {
          debugPrint('[Lyrics] load failed: $e');
        }
      }();

  Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_cache), flush: true);
    } catch (e) {
      debugPrint('[Lyrics] save failed: $e');
    }
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// [duration] is the real length of the audio file: it is used to pick the
  /// lyrics version whose timing matches this recording.
  Future<Lyrics?> lyricsFor(Song song, {required Duration duration}) async {
    final (artist, track) = CoverService.parse(song.artist, song.title);
    if (track.isEmpty) return null;
    final key = '${_norm(artist)}|${_norm(track)}|${duration.inSeconds}';

    await _load();
    final cached = _cache[key];
    if (cached != null) return cached.isEmpty ? null : Lyrics.parse(cached);

    return _inFlight[key] ??=
        _find(song, artist, track, key, duration).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<Lyrics?> _find(Song song, String artist, String track, String key,
      Duration duration) async {
    // 1) lyrics embedded in the file's tags
    final embedded = await _fromTags(song);
    if (embedded != null) return _store(key, embedded);

    // 2) LRCLIB
    try {
      final raw = await _lrclib(artist, track, duration);
      return _store(key, raw ?? '');
    } catch (e) {
      debugPrint('[Lyrics] lookup failed for "$artist - $track": $e');
      return null; // network problem: not cached, retried next time
    }
  }

  Lyrics? _store(String key, String raw) {
    _cache[key] = raw;
    unawaited(_save());
    return raw.isEmpty ? null : Lyrics.parse(raw);
  }

  Future<String?> _fromTags(Song song) async {
    final path = song.localPath;
    if (path == null) return null;
    try {
      final meta = readMetadata(File(path), getImage: false);
      final text = meta.lyrics?.trim();
      return (text == null || text.isEmpty) ? null : text;
    } catch (e) {
      debugPrint('[Lyrics] no readable tags in $path: $e');
      return null;
    }
  }

  /// Raw LRC (preferred) or plain lyrics; null if LRCLIB has nothing.
  Future<String?> _lrclib(String artist, String track, Duration duration) async {
    String? pick(Map<String, dynamic> m) {
      final s = (m['syncedLyrics'] as String?)?.trim();
      if (s != null && s.isNotEmpty) return s;
      final p = (m['plainLyrics'] as String?)?.trim();
      return (p != null && p.isNotEmpty) ? p : null;
    }

    final get = Uri.https('lrclib.net', '/api/get', {
      'artist_name': artist,
      'track_name': track,
      if (duration.inSeconds > 0) 'duration': '${duration.inSeconds}',
    });
    final res = await http.get(get).timeout(const Duration(seconds: 8));
    if (res.statusCode == 200) {
      final found = pick(jsonDecode(res.body) as Map<String, dynamic>);
      if (found != null) return found;
    } else if (res.statusCode != 404) {
      throw HttpException('lrclib ${res.statusCode}');
    }

    // exact match failed: search, accepting only a close title/artist match
    final search = Uri.https(
        'lrclib.net', '/api/search', {'q': '$artist $track'.trim()});
    final sres = await http.get(search).timeout(const Duration(seconds: 8));
    if (sres.statusCode != 200) throw HttpException('lrclib ${sres.statusCode}');
    // among close name matches, take the version whose length is nearest to
    // this recording (a different cut has different timing); give up if none
    // is within 20 s.
    Map<String, dynamic>? best;
    var bestDiff = 1 << 30;
    for (final e in (jsonDecode(sres.body) as List)) {
      final m = e as Map<String, dynamic>;
      final t = _norm(m['trackName'] as String? ?? '');
      final a = _norm(m['artistName'] as String? ?? '');
      final wantT = _norm(track), wantA = _norm(artist);
      final okT = t.isNotEmpty && (t.contains(wantT) || wantT.contains(t));
      final okA = wantA.isEmpty || a.contains(wantA) || wantA.contains(a);
      if (!okT || !okA || pick(m) == null) continue;
      final d = (m['duration'] as num?)?.toDouble();
      final diff = d == null || duration.inSeconds == 0
          ? 15 // unknown length: acceptable but not preferred
          : (d - duration.inSeconds).abs().round();
      // prefer synced versions on equal timing
      final score = diff * 2 + ((m['syncedLyrics'] as String?)?.isNotEmpty == true ? 0 : 1);
      if (diff <= 20 && score < bestDiff) {
        bestDiff = score;
        best = m;
      }
    }
    if (best != null) return pick(best);
    return null;
  }

  // ---------------------------------------------------------------------------
  // Server-synced lyrics (/lyrics/{video_id}): timing comes from the audio
  // ---------------------------------------------------------------------------
  static String? _videoId(Song song) =>
      Uri.tryParse(song.youtubeUrl)?.queryParameters['v'];

  static const _sep = '\u0001';

  ServerLyrics? _decode(String stored) {
    final i = stored.indexOf(_sep);
    if (i < 0) return null;
    final lyrics = Lyrics.parse(stored.substring(i + 1));
    return lyrics == null ? null : ServerLyrics(lyrics, stored.substring(0, i));
  }

  /// Already-fetched server lyrics (no network).
  Future<ServerLyrics?> cachedServerLyrics(Song song) async {
    final id = _videoId(song);
    if (id == null || id.isEmpty) return null;
    await _load();
    final stored = _cache['srv|$id'];
    return stored == null ? null : _decode(stored);
  }

  /// Asks the server for audio-synced lyrics and waits for the result (the
  /// first request for a song takes a while: the server listens to it).
  /// Returns null if the server cannot provide them; callers keep whatever
  /// lyrics they already have. [cancelled] stops the wait.
  Future<ServerLyrics?> serverLyrics(
    Song song, {
    required String baseUrl,
    Duration? duration,
    bool Function()? cancelled,
  }) async {
    final id = _videoId(song);
    if (id == null || id.isEmpty) return null;
    final cached = await cachedServerLyrics(song);
    if (cached != null) return cached;

    final uri = Uri.parse('$baseUrl/lyrics/$id').replace(queryParameters: {
      'artist': song.artist,
      'title': song.title,
      if (duration != null && duration.inSeconds > 0)
        'duration': '${duration.inSeconds}',
    });

    final deadline = DateTime.now().add(const Duration(minutes: 10));
    var failures = 0;
    while (DateTime.now().isBefore(deadline)) {
      if (cancelled?.call() ?? false) return null;
      try {
        final res = await http.get(uri).timeout(const Duration(seconds: 10));
        if (res.statusCode == 404) return null; // older server: no /lyrics
        if (res.statusCode != 200) throw HttpException('lyrics ${res.statusCode}');
        failures = 0;
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        switch (j['state']) {
          case 'ready':
            final source = j['source'] as String? ?? 'transcribed';
            final lrc = j['lrc'] as String? ?? '';
            if (Lyrics.parse(lrc) == null) return null;
            _cache['srv|$id'] = '$source$_sep$lrc';
            unawaited(_save());
            return _decode(_cache['srv|$id']!);
          case 'error':
            debugPrint('[Lyrics] server could not sync: ${j['message']}');
            return null;
        }
      } on SocketException {
        if (++failures >= 5) return null;
      } on TimeoutException {
        if (++failures >= 5) return null;
      } on HttpException {
        if (++failures >= 5) return null;
      } on http.ClientException {
        if (++failures >= 5) return null;
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    return null;
  }

  /// Starts the server's work right after a download, while its MP3 is still
  /// cached, so the lyrics are usually ready by the time they are opened.
  Future<void> warmUp(Song song, {required String baseUrl}) async {
    final id = _videoId(song);
    final path = song.localPath;
    if (id == null || id.isEmpty || path == null) return;
    try {
      if (await cachedServerLyrics(song) != null) return;
      double? seconds;
      try {
        seconds = readMetadata(File(path), getImage: false).duration?.inSeconds.toDouble();
      } catch (_) {}
      final uri = Uri.parse('$baseUrl/lyrics/$id').replace(queryParameters: {
        'artist': song.artist,
        'title': song.title,
        if (seconds != null && seconds > 0) 'duration': '${seconds.round()}',
      });
      await http.get(uri).timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('[Lyrics] warm-up skipped: $e');
    }
  }
}
