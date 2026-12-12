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

  Future<Lyrics?> lyricsFor(Song song, {Duration? duration}) async {
    final (artist, track) = CoverService.parse(song.artist, song.title);
    if (track.isEmpty) return null;
    final key = '${_norm(artist)}|${_norm(track)}';

    await _load();
    final cached = _cache[key];
    if (cached != null) return cached.isEmpty ? null : Lyrics.parse(cached);

    return _inFlight[key] ??=
        _find(song, artist, track, key, duration).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<Lyrics?> _find(Song song, String artist, String track, String key,
      Duration? duration) async {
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
  Future<String?> _lrclib(String artist, String track, Duration? duration) async {
    String? pick(Map<String, dynamic> m) {
      final s = (m['syncedLyrics'] as String?)?.trim();
      if (s != null && s.isNotEmpty) return s;
      final p = (m['plainLyrics'] as String?)?.trim();
      return (p != null && p.isNotEmpty) ? p : null;
    }

    final get = Uri.https('lrclib.net', '/api/get', {
      'artist_name': artist,
      'track_name': track,
      if (duration != null && duration.inSeconds > 0)
        'duration': '${duration.inSeconds}',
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
    for (final e in (jsonDecode(sres.body) as List)) {
      final m = e as Map<String, dynamic>;
      final t = _norm(m['trackName'] as String? ?? '');
      final a = _norm(m['artistName'] as String? ?? '');
      final wantT = _norm(track), wantA = _norm(artist);
      final okT = t.isNotEmpty && (t.contains(wantT) || wantT.contains(t));
      final okA = wantA.isEmpty || a.contains(wantA) || wantA.contains(a);
      if (okT && okA) {
        final found = pick(m);
        if (found != null) return found;
      }
    }
    return null;
  }
}
