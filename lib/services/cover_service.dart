import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Finds the album cover of a song: Deezer first, then iTunes. Both public
/// APIs need no key. Results (including "not found") are cached on disk.
class CoverService {
  CoverService._();
  static final CoverService instance = CoverService._();

  final Map<String, String> _cache = {}; // key -> url, '' = nothing found
  final Map<String, Future<String?>> _inFlight = {};
  Future<void>? _loading;

  static final _noise = RegExp(
    r'official\s*(music\s*)?(video|audio|lyric\s*video)|lyrics?|\bhd\b|\b4k\b|'
    r'music\s*video|audio|visuali[sz]er|remaster(ed)?(\s*\d{4})?',
    caseSensitive: false,
  );

  /// Splits a YouTube title into (artist, track). "Artist - Song (Official
  /// Video)" gives both; otherwise the channel is used as the artist.
  static (String artist, String track) parse(String channel, String title) {
    var t = title
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ')
        .replaceAll(_noise, ' ')
        .replaceAll(RegExp(r'\s+(ft\.?|feat\.?|featuring)\s.*$',
            caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    var artist = channel
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .replaceAll(RegExp(r'VEVO$', caseSensitive: false), '')
        .trim();
    final dash = t.indexOf(' - ');
    if (dash > 0) {
      artist = t.substring(0, dash).trim();
      t = t.substring(dash + 3).trim();
    }
    if (artist.toLowerCase() == 'unknown') artist = '';
    return (artist, t);
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static bool _close(String a, String b) {
    final x = _norm(a), y = _norm(b);
    return x.isNotEmpty && y.isNotEmpty && (x.contains(y) || y.contains(x));
  }

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/cover_cache.json');
  }

  Future<void> _load() => _loading ??= () async {
        try {
          final f = await _file();
          if (f.existsSync()) {
            final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
            _cache.addAll(m.map((k, v) => MapEntry(k, v as String)));
          }
        } catch (e) {
          debugPrint('[Covers] load failed: $e');
        }
      }();

  Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_cache), flush: true);
    } catch (e) {
      debugPrint('[Covers] save failed: $e');
    }
  }

  /// Cover URL for a song, or null when none was found.
  Future<String?> coverFor(String channel, String title) async {
    final (artist, track) = parse(channel, title);
    if (track.isEmpty) return null;
    final key = '${_norm(artist)}|${_norm(track)}';

    await _load();
    final cached = _cache[key];
    if (cached != null) return cached.isEmpty ? null : cached;

    return _inFlight[key] ??= _lookup(artist, track, key).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<String?> _lookup(String artist, String track, String key) async {
    try {
      final url =
          await _deezer(artist, track) ?? await _itunes(artist, track);
      _cache[key] = url ?? '';
      unawaited(_save());
      return url;
    } catch (e) {
      debugPrint('[Covers] lookup failed for "$artist - $track": $e');
      return null; // network problem: not cached, retried next time
    }
  }

  Future<String?> _deezer(String artist, String track) async {
    Future<List> search(String q) async {
      final uri = Uri.https('api.deezer.com', '/search', {'q': q, 'limit': '5'});
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) throw HttpException('deezer ${res.statusCode}');
      return (jsonDecode(res.body)['data'] as List?) ?? const [];
    }

    var data = artist.isEmpty
        ? const []
        : await search('artist:"$artist" track:"$track"');
    if (data.isEmpty) data = await search('$artist $track'.trim());

    for (final e in data) {
      final m = e as Map<String, dynamic>;
      final okTrack = _close(m['title'] as String? ?? '', track);
      final okArtist = artist.isEmpty ||
          _close((m['artist'] as Map?)?['name'] as String? ?? '', artist);
      if (okTrack && okArtist) {
        final album = m['album'] as Map?;
        final url = (album?['cover_big'] ?? album?['cover_medium']) as String?;
        if (url != null) return url;
      }
    }
    return null;
  }

  Future<String?> _itunes(String artist, String track) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': '$artist $track'.trim(),
      'entity': 'song',
      'limit': '5',
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) throw HttpException('itunes ${res.statusCode}');
    final results = (jsonDecode(res.body)['results'] as List?) ?? const [];
    for (final e in results) {
      final m = e as Map<String, dynamic>;
      final okTrack = _close(m['trackName'] as String? ?? '', track);
      final okArtist =
          artist.isEmpty || _close(m['artistName'] as String? ?? '', artist);
      final art = m['artworkUrl100'] as String?;
      if (okTrack && okArtist && art != null) {
        return art.replaceFirst('100x100bb', '600x600bb');
      }
    }
    return null;
  }
}
