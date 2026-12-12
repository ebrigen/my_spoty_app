import 'package:flutter/material.dart';
import '../models/song.dart';
import '../services/music_service.dart';
import 'artist_avatar.dart';
import 'download_progress.dart';

class SongTile extends StatefulWidget {
  final Song song;
  const SongTile({super.key, required this.song});

  @override
  State<SongTile> createState() => _SongTileState();
}

class _SongTileState extends State<SongTile> {
  final music = MusicService();

  void _playOrDownload() async {
    if (widget.song.isDownloading) return;
    if (widget.song.localPath == null) {
      // tapping again while downloading is ignored (guard above)
      final ok = await music.downloadSong(widget.song);
      if (ok && widget.song.localPath != null) {
        music.addToQueue(widget.song);
        await music.playSong(widget.song);
      }
    } else {
      music.addToQueue(widget.song);
      await music.playSong(widget.song);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.song;
    return ListTile(
      leading: SongArtwork(song: s),
      title: Text(s.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: s.isDownloading
          ? DownloadStatus(song: s)
          : ArtistLabel(artist: s.artist),
      onTap: _playOrDownload,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(s.isFavorite ? Icons.favorite : Icons.favorite_border),
            onPressed: () {
              music.toggleFavorite(s);
              setState(() {});
            },
          ),
          if (s.isDownloading) ...[
            DownloadProgress(
                progress: s.progressIsIndeterminate ? 0.0 : s.downloadProgress),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Cancel download',
              onPressed: () => music.cancelDownload(s),
            ),
          ]
          else
            IconButton(
              icon:
                  Icon(s.localPath == null ? Icons.download : Icons.play_arrow),
              onPressed: _playOrDownload,
            ),
        ],
      ),
    );
  }
}
