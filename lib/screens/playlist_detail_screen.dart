import 'package:flutter/material.dart';
import '../services/music_service.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../widgets/song_tile.dart';

const _coverColors = <int>[
  0xFF1DB954, // green
  0xFF509BF5, // blue
  0xFFE13300, // red-orange
  0xFFAF2896, // magenta
  0xFF7358FF, // purple
  0xFFFF6437, // orange
  0xFF006450, // teal
  0xFFE91429, // red
];

const _coverIcons = <String>[
  '🎵',
  '🎸',
  '🎧',
  '🔥',
  '💜',
  '🌙',
  '⚡',
  '🚗',
  '💪',
  '😌',
];

class PlaylistDetailScreen extends StatefulWidget {
  final String playlistId;
  const PlaylistDetailScreen({super.key, required this.playlistId});

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  final music = MusicService();
  final Set<String> _selected = {};
  bool _selectMode = false;

  Playlist? get playlist =>
      music.playlists.firstWhere((p) => p.id == widget.playlistId,
          orElse: () => Playlist(id: '', name: 'Unknown', songIds: []));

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

  void _toggleSelect(String songId) {
    setState(() {
      if (_selected.contains(songId)) {
        _selected.remove(songId);
      } else {
        _selected.add(songId);
      }
      if (_selected.isEmpty) _selectMode = false;
    });
  }

  void _exitSelectMode() {
    setState(() {
      _selectMode = false;
      _selected.clear();
    });
  }

  Song? _songById(String id) {
    for (final s in music.allSongs) {
      if (s.id == id) return s;
    }
    return null;
  }

  void _bulkAddToQueue() {
    final p = playlist;
    if (p == null) return;
    var added = 0;
    for (final id in _selected) {
      final song = _songById(id);
      if (song != null) {
        music.addToQueue(song);
        added++;
      }
    }
    _exitSelectMode();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added $added songs to queue')),
    );
  }

  void _bulkRemove() {
    final p = playlist;
    if (p == null) return;
    for (final id in _selected.toList()) {
      final song = _songById(id);
      if (song != null) music.removeFromPlaylist(p, song);
    }
    _exitSelectMode();
  }

  void _addSongDialog() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Add song'),
        children: [
          for (final s in music.allSongs)
            SimpleDialogOption(
              child: Text('${s.title} — ${s.artist}'),
              onPressed: () => Navigator.pop(context, s.id),
            ),
        ],
      ),
    );
    if (selected != null && playlist != null) {
      final song = _songById(selected);
      if (song != null) music.addToPlaylist(playlist!.name, song);
      setState(() {});
    }
  }

  void _renameDialog(Playlist p) async {
    final controller = TextEditingController(text: p.name);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rename playlist'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      music.renamePlaylist(p, name);
    }
  }

  void _deletePlaylist(Playlist p) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete "${p.name}"?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      music.deletePlaylist(p);
      Navigator.pop(context);
    }
  }

  void _styleDialog(Playlist p) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Playlist cover'),
        content: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Icon'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final icon in _coverIcons)
                    InkWell(
                      onTap: () {
                        music.setPlaylistStyle(p, icon: icon);
                        Navigator.pop(context);
                      },
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: Color(p.colorValue),
                        child: Text(icon, style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Color'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in _coverColors)
                    InkWell(
                      onTap: () {
                        music.setPlaylistStyle(p, colorValue: color);
                        Navigator.pop(context);
                      },
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: Color(color),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = playlist;
    if (p == null || p.id.isEmpty) {
      return const Scaffold(body: Center(child: Text('Playlist not found')));
    }
    final songs = music.songsInPlaylist(p);

    return Scaffold(
      appBar: AppBar(
        title:
            _selectMode ? Text('${_selected.length} selected') : Text(p.name),
        actions: [
          if (_selectMode) ...[
            IconButton(
              icon: const Icon(Icons.playlist_add),
              tooltip: 'Add to queue',
              onPressed: _selected.isEmpty ? null : _bulkAddToQueue,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Remove from playlist',
              onPressed: _selected.isEmpty ? null : _bulkRemove,
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Exit selection',
              onPressed: _exitSelectMode,
            ),
          ] else ...[
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Add song',
              onPressed: _addSongDialog,
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'select':
                    setState(() => _selectMode = true);
                  case 'rename':
                    _renameDialog(p);
                  case 'style':
                    _styleDialog(p);
                  case 'delete':
                    _deletePlaylist(p);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'select', child: Text('Select songs')),
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'style', child: Text('Edit cover')),
                PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
              ],
            ),
          ],
        ],
      ),
      body: songs.isEmpty
          ? const Center(
              child: Text('This playlist is empty.\nTap + to add songs.'))
          : ReorderableListView.builder(
              itemCount: songs.length,
              onReorder: (oldIndex, newIndex) {
                if (_selectMode) return;
                if (oldIndex < newIndex) newIndex -= 1;
                music.reorderPlaylist(p, oldIndex, newIndex);
              },
              itemBuilder: (context, i) {
                final song = songs[i];
                if (_selectMode) {
                  return ListTile(
                    key: ValueKey(song.id),
                    leading: Checkbox(
                      value: _selected.contains(song.id),
                      onChanged: (_) => _toggleSelect(song.id),
                    ),
                    title: Text(song.title),
                    subtitle: Text(song.artist),
                    onTap: () => _toggleSelect(song.id),
                  );
                }
                return SongTile(key: ValueKey(song.id), song: song);
              },
            ),
    );
  }
}
