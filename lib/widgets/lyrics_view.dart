import 'package:flutter/material.dart';
import '../models/lyrics.dart';
import '../models/song.dart';
import '../services/lyrics_service.dart';

/// Scrolling lyrics. Synced lyrics highlight the current line and follow the
/// playback [position]; plain lyrics are just scrollable text.
class LyricsView extends StatefulWidget {
  final Song song;
  final Duration position;
  final Duration duration;
  final void Function(Duration) onSeek;
  const LyricsView({
    super.key,
    required this.song,
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  static const double _lineHeight = 52;
  final ScrollController _scroll = ScrollController();
  Lyrics? _lyrics;
  bool _loading = true;
  int _lastIndex = -1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) {
      _lyrics = null;
      _loading = true;
      _lastIndex = -1;
      _load();
    } else {
      _followPlayback();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final song = widget.song;
    final l = await LyricsService.instance
        .lyricsFor(song, duration: widget.duration);
    if (!mounted || song.id != widget.song.id) return;
    setState(() {
      _lyrics = l;
      _loading = false;
    });
  }

  void _followPlayback() {
    final l = _lyrics;
    if (l == null || !l.synced || !_scroll.hasClients) return;
    final idx = l.currentIndex(widget.position);
    if (idx == _lastIndex || idx < 0) return;
    _lastIndex = idx;
    final target = (idx * _lineHeight - _scroll.position.viewportDimension / 2 +
            _lineHeight / 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final l = _lyrics;
    if (l == null || l.lines.isEmpty) {
      return const Center(
        child: Text('No lyrics found',
            style: TextStyle(color: Colors.white70, fontSize: 16)),
      );
    }

    final current = l.currentIndex(widget.position);
    return ListView.builder(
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
  }
}
