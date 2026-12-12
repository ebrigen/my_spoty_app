class LyricLine {
  final Duration? time; // null for unsynced lyrics
  final String text;
  const LyricLine(this.time, this.text);
}

class Lyrics {
  final List<LyricLine> lines;
  final bool synced;
  const Lyrics(this.lines, {required this.synced});

  /// Index of the line being sung at [position] (synced lyrics only).
  int currentIndex(Duration position) {
    if (!synced) return -1;
    var idx = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time! <= position) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  /// Parses LRC text ("[01:23.45] line") or plain text.
  static Lyrics? parse(String raw) {
    final text = raw.replaceAll('\r', '').trim();
    if (text.isEmpty) return null;

    final stamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    final synced = <LyricLine>[];
    for (final line in text.split('\n')) {
      final matches = stamp.allMatches(line).toList();
      if (matches.isEmpty) continue; // also skips [ar:..] / [ti:..] tags
      final lyric = line.substring(matches.last.end).trim();
      for (final m in matches) {
        final frac = m.group(3);
        final ms = frac == null
            ? 0
            : int.parse(frac.padRight(3, '0').substring(0, 3));
        synced.add(LyricLine(
          Duration(
            minutes: int.parse(m.group(1)!),
            seconds: int.parse(m.group(2)!),
            milliseconds: ms,
          ),
          lyric,
        ));
      }
    }
    if (synced.isNotEmpty) {
      synced.sort((a, b) => a.time!.compareTo(b.time!));
      return Lyrics(synced, synced: true);
    }
    final plain = text
        .split('\n')
        .where((l) => !RegExp(r'^\[[a-z]+:.*\]$', caseSensitive: false)
            .hasMatch(l.trim()))
        .map((l) => LyricLine(null, l.trim()))
        .toList();
    return Lyrics(plain, synced: false);
  }
}
