import 'package:flutter/material.dart';
import '../models/song.dart';
import '../services/music_service.dart';
import '../models/youtube_search_result.dart';
import '../widgets/cover_art.dart';
import '../widgets/download_progress.dart';

class YoutubeSearchPage extends StatefulWidget {
  const YoutubeSearchPage({super.key});

  @override
  State<YoutubeSearchPage> createState() => _YoutubeSearchPageState();
}

class _YoutubeSearchPageState extends State<YoutubeSearchPage> {
  final TextEditingController _controller = TextEditingController();
  final MusicService _musicService = MusicService();

  bool _isSearching = false;
  List<YoutubeSearchResult> _results = [];
  String? _error;
  final Set<String> _downloading = {};
  // videoId -> song being downloaded (carries the live progress)
  final Map<String, Song> _activeSongs = {};
  final Set<String> _downloaded = {};

  @override
  void initState() {
    super.initState();
    _musicService.addListener(_onServiceChange);
  }

  @override
  void dispose() {
    _musicService.removeListener(_onServiceChange);
    _controller.dispose();
    super.dispose();
  }

  void _onServiceChange() {
    if (mounted && _downloading.isNotEmpty) setState(() {});
  }

  Future<void> _doSearch() async {
    final query = _controller.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _error = null;
      _results = [];
    });

    try {
      final res = await _musicService.searchOnYoutube(query);
      setState(() {
        _results = res;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _isSearching = false;
      });
    }
  }

  Future<void> _downloadResult(YoutubeSearchResult r) async {
    // evita download multipli dello stesso video
    if (_downloading.contains(r.videoId) || _downloaded.contains(r.videoId)) {
      return;
    }
    setState(() => _downloading.add(r.videoId));

    // crea un Song “dinamico” usando il videoId
    final song = Song(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: r.title,
      artist: r.channel ?? 'Unknown',
      youtubeUrl: 'https://www.youtube.com/watch?v=${r.videoId}',
      thumbnailUrl: r.thumbnail,
    );

    _activeSongs[r.videoId] = song;

    // opzionale: aggiungi alla lista canzoni/queue
    _musicService.allSongs.add(song);
    _musicService.addToQueue(song);

    var ok = false;
    try {
      ok = await _musicService.downloadSong(song);
      if (ok) _downloaded.add(r.videoId);
    } finally {
      _downloading.remove(r.videoId);
      _activeSongs.remove(r.videoId);
      if (mounted) setState(() {});
    }

    // failures are reported by the global error popup
    if (!ok || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Download completato: ${song.title}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cerca su YouTube'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      labelText: 'Titolo canzone / artista',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _doSearch(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: _isSearching ? null : _doSearch,
                ),
              ],
            ),
          ),
          if (_isSearching) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          Expanded(
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (context, index) {
                final r = _results[index];
                final duration = r.durationSeconds != null
                    ? Duration(seconds: r.durationSeconds!)
                    : null;
                final durationText = duration != null
                    ? '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}'
                    : '';

                final isDownloading = _downloading.contains(r.videoId);
                final isDownloaded = _downloaded.contains(r.videoId);
                final locked = isDownloading || isDownloaded;

                return ListTile(
                  leading: CoverArt(seed: r.videoId, url: r.thumbnail),
                  title: Text(r.title),
                  subtitle: isDownloading
                      ? (_activeSongs[r.videoId] != null
                          ? DownloadStatus(song: _activeSongs[r.videoId]!)
                          : const Text('Preparing on server…'))
                      : Text(
                          [
                            if (r.channel != null) r.channel,
                            if (durationText.isNotEmpty) durationText,
                          ].whereType<String>().join(' • '),
                        ),
                  trailing: isDownloading
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DownloadProgress(
                                progress: _activeSongs[r.videoId]
                                            ?.progressIsIndeterminate ??
                                        true
                                    ? 0.0
                                    : _activeSongs[r.videoId]!
                                        .downloadProgress),
                            if (_activeSongs[r.videoId] != null)
                              IconButton(
                                icon: const Icon(Icons.close),
                                tooltip: 'Cancel download',
                                onPressed: () => _musicService
                                    .cancelDownload(_activeSongs[r.videoId]!),
                              ),
                          ],
                        )
                      : IconButton(
                          icon: Icon(isDownloaded
                              ? Icons.check_circle
                              : Icons.download),
                          onPressed: locked ? null : () => _downloadResult(r),
                        ),
                  onTap:
                      locked ? null : () => _downloadResult(r), // tap = scarica
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
