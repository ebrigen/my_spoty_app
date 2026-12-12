import 'package:flutter/material.dart';
import '../services/music_service.dart';

class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  final music = MusicService();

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

  @override
  Widget build(BuildContext context) {
    final queue = music.queue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Queue'),
        actions: [
          if (queue.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_all),
              tooltip: 'Clear queue',
              onPressed: () {
                music.clearQueue();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Queue cleared')),
                );
              },
            ),
        ],
      ),
      body: queue.isEmpty
          ? const Center(
              child: Text(
                'Queue is empty.\nAdd songs from Home or Search.',
                textAlign: TextAlign.center,
              ),
            )
          : ReorderableListView.builder(
              itemCount: queue.length,
              onReorder: (oldIndex, newIndex) {
                // Flutter passes the pre-removal index; adjust after removal.
                if (oldIndex < newIndex) newIndex -= 1;
                music.reorderQueue(oldIndex, newIndex);
              },
              itemBuilder: (context, i) {
                final song = queue[i];
                final isCurrent = music.currentSong == song;
                return ListTile(
                  key: ValueKey('${song.id}_$i'),
                  leading: Icon(
                    isCurrent ? Icons.equalizer : Icons.music_note,
                    color: isCurrent
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                  title: Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight:
                          isCurrent ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      switch (value) {
                        case 'play':
                          music.playSong(song);
                        case 'next':
                          music.playNext(song);
                        case 'remove':
                          music.removeFromQueue(song);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'play', child: Text('Play now')),
                      PopupMenuItem(value: 'next', child: Text('Play next')),
                      PopupMenuItem(value: 'remove', child: Text('Remove')),
                    ],
                  ),
                  onTap: () => music.playSong(song),
                );
              },
            ),
    );
  }
}
