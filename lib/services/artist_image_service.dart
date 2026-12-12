import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Looks up artist pictures on Deezer's public search API (no key needed)
/// and caches the result on disk, including "not found", so each artist is
/// only ever requested once.
class ArtistImageService {
  ArtistImageService._();
  static final ArtistImageService instance = ArtistImageService._();

  // artist (cleaned, lowercase) -> picture url, '' = looked up, nothing found
  final Map<String, String> _cache = {};
  final Map<String, Future<String?>> _inFlight = {};
  Future<void>? _loading;

  /// YouTube channel names look like "Adele - Topic" or "ArtistVEVO".
  static String clean(String artist) {
    var s = artist
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .replaceAll(RegExp(r'VEVO$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\(.*?\)'), '')
        .replaceAll(RegExp(r'\bofficial\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.toLowerCase() == 'unknown') s = '';
    return s;
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/artist_images.json');
  }

  Future<void> _load() => _loading ??= () async {
        try {
          final f = await _file();
          if (f.existsSync()) {
            final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
            _cache.addAll(m.map((k, v) => MapEntry(k, v as String)));
          }
        } catch (e) {
          debugPrint('[ArtistImages] load failed: $e');
        }
      }();

  Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_cache), flush: true);
    } catch (e) {
      debugPrint('[ArtistImages] save failed: $e');
    }
  }

  /// Picture URL for [artist], or null if there is none.
  Future<String?> imageFor(String artist) async {
    final name = clean(artist);
    if (name.isEmpty) return null;
    final key = name.toLowerCase();

    await _load();
    final cached = _cache[key];
    if (cached != null) return cached.isEmpty ? null : cached;

    return _inFlight[key] ??= _fetch(name, key).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<String?> _fetch(String name, String key) async {
    try {
      final uri = Uri.https(
          'api.deezer.com', '/search/artist', {'q': name, 'limit': '1'});
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null; // transient: try again later

      final data = (jsonDecode(res.body)['data'] as List?) ?? const [];
      String? url;
      if (data.isNotEmpty) {
        final a = data.first as Map<String, dynamic>;
        final found = _norm(a['name'] as String? ?? '');
        final wanted = _norm(name);
        // avoid wrong faces: accept only a close name match
        if (found.isNotEmpty &&
            (found == wanted ||
                found.contains(wanted) ||
                wanted.contains(found))) {
          url = (a['picture_big'] ?? a['picture_medium']) as String?;
        }
      }
      _cache[key] = url ?? '';
      unawaited(_save());
      return url;
    } catch (e) {
      debugPrint('[ArtistImages] lookup failed for "$name": $e');
      return null; // network problem: don't cache, retry next time
    }
  }
}
