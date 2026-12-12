import 'package:flutter/material.dart';
import '../models/song.dart';
import '../services/music_service.dart';
import '../widgets/artist_avatar.dart';
import '../widgets/song_tile.dart';
import 'activity_history_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final music = MusicService();
  String query = '';
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    music.addListener(_onChange);
  }

  @override
  void dispose() {
    music.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() => setState(() {});

  Future<bool> _confirmDelete(Song song) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete song?'),
        content: Text(
            '"${song.title}" will be removed from your library, queue and playlists.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  bool _matchesFilter(Song s) => switch (_filter) {
        _Filter.all => true,
        _Filter.downloaded => s.localPath != null,
        _Filter.favorites => s.isFavorite,
        _Filter.notDownloaded => s.localPath == null,
      };

  Future<void> _playSong(Song s) async {
    if (s.localPath == null) return;
    music.addToQueue(s);
    await music.playSong(s);
  }

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase();
    final filtered = music.allSongs.where((s) {
      return _matchesFilter(s) &&
          (s.title.toLowerCase().contains(q) ||
              s.artist.toLowerCase().contains(q));
    }).toList();

    final recent = music.allSongs.where((s) => s.lastPlayedAt != null).toList()
      ..sort((a, b) => b.lastPlayedAt!.compareTo(a.lastPlayedAt!));
    final showExtras = query.isEmpty;
    final continueSong = recent.isNotEmpty ? recent.first : null;
    final recentRow = recent.skip(1).take(10).toList();
    final downloaded =
        music.allSongs.where((s) => s.localPath != null).toList();
    final favorites = music.allSongs
        .where((s) => s.isFavorite && s.localPath != null)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_greeting()),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Activity history',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ActivityHistoryScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Search songs or artists',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
          ),
          if (showExtras) ...[
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.shuffle, size: 18),
                      label: const Text('Shuffle all'),
                      onPressed: downloaded.isEmpty
                          ? null
                          : () => music.playList(downloaded, shuffle: true),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.favorite, size: 18),
                      label: const Text('Play favorites'),
                      onPressed: favorites.isEmpty
                          ? null
                          : () => music.playList(favorites),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.download_done, size: 18),
                      label: const Text('Play downloaded'),
                      onPressed: downloaded.isEmpty
                          ? null
                          : () => music.playList(downloaded),
                    ),
                  ],
                ),
              ),
            ),
            if (continueSong != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Card(
                    child: ListTile(
                      leading: SongArtwork(song: continueSong),
                      title: Text(continueSong.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          'Continue listening • ${continueSong.artist}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.play_circle_fill, size: 36),
                      onTap: () => _playSong(continueSong),
                    ),
                  ),
                ),
              ),
            if (recentRow.isNotEmpty) ...[
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Recently played',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 140,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: recentRow.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final s = recentRow[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _playSong(s),
                        child: SizedBox(
                          width: 110,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SongArtwork(song: s, size: 110, radius: 12),
                              const SizedBox(height: 6),
                              Text(s.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                children: [
                  for (final f in _Filter.values) ...[
                    ChoiceChip(
                      label: Text(f.label),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          if (filtered.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No songs')),
              ),
            ),
          SliverList.builder(
            itemCount: filtered.length,
            itemBuilder: (_, i) {
              final song = filtered[i];
              return Dismissible(
                key: ValueKey(song.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: Colors.red,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                confirmDismiss: (_) => _confirmDelete(song),
                onDismissed: (_) => music.deleteSong(song),
                child: SongTile(song: song),
              );
            },
          ),
          // room for the now-playing bar
          const SliverToBoxAdapter(child: SizedBox(height: 90)),
        ],
      ),
    );
  }
}

enum _Filter {
  all('All'),
  downloaded('Downloaded'),
  favorites('Favorites'),
  notDownloaded('Not downloaded');

  final String label;
  const _Filter(this.label);
}
