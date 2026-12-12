class Playlist {
  final String id;
  String name;
  final List<String> songIds;
  String icon;
  int colorValue;

  Playlist({
    required this.id,
    required this.name,
    required this.songIds,
    this.icon = '🎵',
    this.colorValue = 0xFF1DB954,
  });
}
