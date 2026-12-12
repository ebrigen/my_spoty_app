import 'package:flutter/material.dart';
import '../models/song.dart';

/// Circular download indicator with the percentage in the middle.
/// While [progress] is 0 (the server is still preparing the file) it spins
/// without a value.
class DownloadProgress extends StatelessWidget {
  final double progress;
  const DownloadProgress({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    final determinate = progress > 0;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: determinate ? progress.clamp(0.0, 1.0) : null,
            strokeWidth: 3,
          ),
          if (determinate)
            Text(
              '${(progress * 100).round()}%',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
        ],
      ),
    );
  }
}

/// Subtitle text for a downloading [song], based on what the server reports.
String downloadStatusText(Song song) {
  final pct = '${(song.downloadProgress * 100).round()}%';
  final eta = song.downloadEtaSeconds;
  final left = eta != null && eta > 0 ? ' • ~${_fmtEta(eta)} left' : '';
  switch (song.downloadStage) {
    case 'downloading':
      return 'Server downloading $pct$left';
    case 'converting':
      return 'Server converting to MP3$left';
    case 'transferring':
      return 'Downloading to phone $pct';
    default:
      return 'Preparing on server…';
  }
}

String _fmtEta(int seconds) => seconds >= 60
    ? '${seconds ~/ 60}m ${seconds % 60}s'
    : '${seconds}s';

/// Subtitle for a downloading song: status text plus a linear progress bar.
class DownloadStatus extends StatelessWidget {
  final Song song;
  const DownloadStatus({super.key, required this.song});

  @override
  Widget build(BuildContext context) {
    final indeterminate = song.downloadProgress <= 0 ||
        song.downloadStage == 'converting' ||
        song.downloadStage == 'preparing';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          downloadStatusText(song),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
            value: indeterminate ? null : song.downloadProgress),
      ],
    );
  }
}
