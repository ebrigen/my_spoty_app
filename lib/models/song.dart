class Song {
  final String id;
  final String title;
  final String artist;
  final String youtubeUrl;
  String? localPath;
  bool isDownloading;
  double downloadProgress;
  // live download details (not persisted)
  // stage: queued | preparing | downloading | converting | transferring
  String downloadStage = 'preparing';
  int? downloadEtaSeconds;
  bool isFavorite;
  DateTime? lastPlayedAt;
  String? thumbnailUrl;
  int lyricsOffsetMs = 0; // + = show lyrics later

  Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.youtubeUrl,
    this.localPath,
    this.isDownloading = false,
    this.downloadProgress = 0.0,
    this.isFavorite = false,
    this.lastPlayedAt,
    this.thumbnailUrl,
    this.lyricsOffsetMs = 0,
  });

  /// True while there is no real percentage to show (waiting, preparing or
  /// converting on the server).
  bool get progressIsIndeterminate =>
      downloadStage == 'queued' ||
      downloadStage == 'preparing' ||
      downloadStage == 'converting' ||
      downloadProgress <= 0;
}
