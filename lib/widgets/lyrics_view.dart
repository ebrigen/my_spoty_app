import 'package:flutter/material.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../services/lyrics_service.dart';
import '../services/music_service.dart';

/// Scrolling lyrics. Synced lyrics highlight the current line and follow the
/// playback [position]; plain lyrics are just scrollable text.
class LyricsView extends StatefulWidget {
  final Song song;
  final Duration position;
  final Duration duration;
  final void Function(Duration) onSeek;
  final void Function(int ms) onOffsetChanged;
  const LyricsView({
    super.key,
    required this.song,
    required this.position,
    required this.duration,
    required this.onSeek,
    required this.onOffsetChanged,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  static const double _lineHeight = 52;
  final ScrollController _scroll = ScrollController();
  Lyrics? _lyrics;
  bool _loading = true;
  bool _started = false;
  bool _syncing = false; // waiting for the server's audio-synced version
  String? _source; // 'aligned' | 'transcribed' when from the server
  int _lastIndex = -1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Duration get _effective =>
      widget.position - Duration(milliseconds: widget.song.lyricsOffsetMs);

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) {
      _lyrics = null;
      _loading = true;
      _started = false;
      _syncing = false;
      _source = null;
      _lastIndex = -1;
      _load();
    } else {
      if (!_started) _load(); // the length of the audio just became known
      _followPlayback();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // the version of the lyrics is chosen by the audio length, so wait for it
    if (_started || widget.duration == Duration.zero) return;
    _started = true;
    final song = widget.song;
    bool stale() => !mounted || song.id != widget.song.id;
    final music = MusicService();

    // 1) server lyrics we already have: best, show them right away
    final cachedServer = await LyricsService.instance.cachedServerLyrics(song);
    if (stale()) return;
    if (cachedServer != null) {
      _show(cachedServer.lyrics, source: cachedServer.source);
      return;
    }

    // 2) quick result (file tags / LRCLIB), possibly with imperfect timing
    final quick = await LyricsService.instance
        .lyricsFor(song, duration: widget.duration);
    if (stale()) return;
    _show(quick, syncing: music.syncLyricsFromServer);

    // 3) the server listens to the audio and times every line
    if (!music.syncLyricsFromServer) return;
    final fromServer = await LyricsService.instance.serverLyrics(
      song,
      baseUrl: music.backendBaseUrl,
      duration: widget.duration,
      cancelled: stale,
    );
    if (stale()) return;
    if (fromServer != null) {
      _show(fromServer.lyrics, source: fromServer.source);
    } else {
      setState(() => _syncing = false); // keep what we already show
    }
  }

  void _show(Lyrics? l, {String? source, bool syncing = false}) {
    setState(() {
      _lyrics = l;
      _source = source;
      _syncing = syncing;
      _loading = false;
      _lastIndex = -1;
    });
  }

  void _followPlayback() {
    final l = _lyrics;
    if (l == null || !l.synced || !_scroll.hasClients) return;
    final idx = l.currentIndex(_effective);
    if (idx == _lastIndex || idx < 0) return;
    _lastIndex = idx;
    final target = (idx * _lineHeight - _scroll.position.viewportDimension / 2 +
            _lineHeight / 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  Widget _banner() {
    final String? text;
    if (_syncing) {
      text = 'Syncing with the audio…';
    } else if (_source == 'transcribed') {
      text = 'Auto-generated from the audio, may contain errors';
    } else if (_source == 'aligned') {
      text = 'Synced from the audio';
    } else {
      text = null;
    }
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_syncing)
            const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2)),
          if (_syncing) const SizedBox(width: 6),
          Flexible(
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 11)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final l = _lyrics;
    if (l == null || l.lines.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(_syncing ? 'Listening to the song…' : 'No lyrics found',
              style: const TextStyle(color: Colors.white70, fontSize: 16)),
          _banner(),
        ],
      );
    }

    final current = l.currentIndex(_effective);
    final list = ListView.builder(
      controller: _scroll,
      itemExtent: l.synced ? _lineHeight : null,
      padding: const EdgeInsets.symmetric(vertical: 24),
      itemCount: l.lines.length,
      itemBuilder: (_, i) {
        final line = l.lines[i];
        final active = l.synced && i == current;
        final text = Text(
          line.text.isEmpty ? '♪' : line.text,
          textAlign: TextAlign.center,
          maxLines: l.synced ? 2 : null,
          overflow: l.synced ? TextOverflow.ellipsis : null,
          style: TextStyle(
            fontSize: l.synced ? (active ? 20 : 17) : 17,
            height: 1.25,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: !l.synced || active ? Colors.white : Colors.white38,
          ),
        );
        final padded = Padding(
          padding: EdgeInsets.symmetric(
              horizontal: 8, vertical: l.synced ? 0 : 6),
          child: Center(child: text),
        );
        return l.synced
            ? InkWell(
                onTap: () => widget.onSeek(line.time!),
                child: padded,
              )
            : padded;
      },
    );
    if (!l.synced) {
      return Column(children: [_banner(), Expanded(child: list)]);
    }

    final off = widget.song.lyricsOffsetMs;
    final label = off == 0
        ? 'In sync'
        : '${off > 0 ? '+' : ''}${(off / 1000).toStringAsFixed(1)}s';
    return Column(
      children: [
        _banner(),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Lyrics earlier',
              icon: const Icon(Icons.remove_circle_outline, size: 20),
              onPressed: () => widget.onOffsetChanged(off - 500),
            ),
            GestureDetector(
              onTap: () => widget.onOffsetChanged(0),
              child: Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ),
            IconButton(
              tooltip: 'Lyrics later',
              icon: const Icon(Icons.add_circle_outline, size: 20),
              onPressed: () => widget.onOffsetChanged(off + 500),
            ),
          ],
        ),
        Expanded(child: list),
      ],
    );
  }
}
