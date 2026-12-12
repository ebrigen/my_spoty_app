import 'package:flutter/material.dart';
import '../services/music_service.dart';
import '../widgets/artist_avatar.dart';
import '../widgets/cover_art.dart';
import '../widgets/lyrics_view.dart';
import 'queue_screen.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  final music = MusicService();
  late bool _lyricsOn;

  @override
  void initState() {
    super.initState();
    _lyricsOn = music.showLyrics;
    music.addListener(_onChange);
  }

  @override
  void dispose() {
    music.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() => setState(() {});

  void _showSleepTimerSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              leading: Icon(Icons.bedtime),
              title: Text('Sleep timer'),
              subtitle: Text('Pause playback automatically'),
            ),
            if (music.sleepTimerEndsAt != null)
              ListTile(
                leading: const Icon(Icons.timer_off),
                title: Text(
                  'Cancel timer (${_fmt(music.sleepTimerRemaining ?? Duration.zero)} left)',
                ),
                onTap: () {
                  music.cancelSleepTimer();
                  Navigator.pop(ctx);
                },
              ),
            for (final minutes in const [15, 30, 45, 60])
              ListTile(
                leading: const Icon(Icons.bedtime_outlined),
                title: Text('$minutes minutes'),
                onTap: () {
                  music.setSleepTimer(Duration(minutes: minutes));
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('Sleep timer set: $minutes minutes')),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final song = music.currentSong;
    final pos = music.position;
    final dur = music.duration;
    final colors = coverColors(song?.id ?? 'none');
    final accent = Theme.of(context).colorScheme.primary;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors[0], colors[1], const Color(0xFF0B0B0B)],
          stops: const [0.0, 0.45, 0.9],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Now Playing', style: TextStyle(fontSize: 16)),
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
            onPressed: () => Navigator.maybePop(context),
          ),
          actions: [
            IconButton(
              icon: Icon(_lyricsOn ? Icons.lyrics : Icons.lyrics_outlined),
              tooltip: _lyricsOn ? 'Show cover' : 'Show lyrics',
              onPressed: () => setState(() => _lyricsOn = !_lyricsOn),
            ),
            IconButton(
              icon: const Icon(Icons.queue_music),
              tooltip: 'Queue',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const QueueScreen()),
              ),
            ),
            IconButton(
              icon: Icon(
                music.sleepTimerEndsAt != null
                    ? Icons.bedtime
                    : Icons.bedtime_outlined,
              ),
              tooltip: 'Sleep timer',
              onPressed: _showSleepTimerSheet,
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                const SizedBox(height: 8),
                Expanded(
                  child: _lyricsOn && song != null
                      ? LyricsView(
                          song: song,
                          position: pos,
                          duration: dur,
                          onSeek: music.seek,
                          onOffsetChanged: (ms) =>
                              music.setLyricsOffset(song, ms),
                        )
                      : Center(
                          child: LayoutBuilder(
                            builder: (_, c) {
                              final size = [c.maxWidth, c.maxHeight, 320.0]
                                  .reduce((a, b) => a < b ? a : b);
                              return song == null
                                  ? CoverArt(
                                      seed: 'none',
                                      size: size,
                                      radius: 16,
                                      shadow: true)
                                  : SongArtwork(
                                      song: song,
                                      size: size,
                                      radius: 16,
                                      shadow: true);
                            },
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song?.title ?? 'No song playing',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      if (song != null) ...[
                        const SizedBox(height: 4),
                        ArtistLabel(
                            artist: song.artist,
                            avatarSize: 26,
                            style: const TextStyle(
                                fontSize: 16, color: Colors.white70)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Slider(
                  value: dur.inMilliseconds == 0
                      ? 0
                      : pos.inMilliseconds
                          .clamp(0, dur.inMilliseconds)
                          .toDouble(),
                  max: (dur.inMilliseconds == 0 ? 1 : dur.inMilliseconds)
                      .toDouble(),
                  activeColor: Colors.white,
                  inactiveColor: Colors.white24,
                  onChanged: (v) =>
                      music.seek(Duration(milliseconds: v.toInt())),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(pos),
                          style: const TextStyle(color: Colors.white70)),
                      Text(_fmt(dur),
                          style: const TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Icon(Icons.shuffle,
                          color: music.isShuffle ? accent : Colors.white70),
                      onPressed: music.toggleShuffle,
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_previous_rounded, size: 40),
                      onPressed: music.previous,
                    ),
                    IconButton.filled(
                      iconSize: 44,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.all(14),
                      ),
                      icon: Icon(music.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                      onPressed: () => music.pauseResume(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_next_rounded, size: 40),
                      onPressed: music.next,
                    ),
                    IconButton(
                      icon: Icon(Icons.repeat,
                          color: music.isRepeat ? accent : Colors.white70),
                      onPressed: music.toggleRepeat,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      music.volume == 0
                          ? Icons.volume_off
                          : music.volume < 0.5
                              ? Icons.volume_down
                              : Icons.volume_up,
                      color: Colors.white70,
                    ),
                    Expanded(
                      child: Slider(
                        value: music.volume,
                        activeColor: Colors.white,
                        inactiveColor: Colors.white24,
                        onChanged: music.setVolume,
                        onChangeEnd: (_) => music.saveState(),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${(music.volume * 100).round()}%',
                        textAlign: TextAlign.end,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                ),
                if (music.sleepTimerEndsAt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '😴 Sleep timer: ${_fmt(music.sleepTimerRemaining ?? Duration.zero)} remaining',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
