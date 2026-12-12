import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/artist_image_service.dart';
import '../services/cover_service.dart';
import '../models/song.dart';
import 'cover_art.dart';

/// Small round artist picture; shows an initials badge until (or unless) a
/// picture is found.
class ArtistAvatar extends StatefulWidget {
  final String artist;
  final double size;
  const ArtistAvatar({super.key, required this.artist, this.size = 20});

  @override
  State<ArtistAvatar> createState() => _ArtistAvatarState();
}

class _ArtistAvatarState extends State<ArtistAvatar> {
  String? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ArtistAvatar old) {
    super.didUpdateWidget(old);
    if (old.artist != widget.artist) {
      _url = null;
      _load();
    }
  }

  Future<void> _load() async {
    final artist = widget.artist;
    final url = await ArtistImageService.instance.imageFor(artist);
    if (mounted && artist == widget.artist && url != null) {
      setState(() => _url = url);
    }
  }

  String get _initials {
    final words = ArtistImageService.clean(widget.artist)
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    final letters = words.length == 1
        ? words.first.substring(0, 1)
        : words.first.substring(0, 1) + words[1].substring(0, 1);
    return letters.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final colors = coverColors(widget.artist);
    final badge = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors),
      ),
      child: Text(
        _initials,
        style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w700,
            color: Colors.white),
      ),
    );
    if (_url == null) return badge;
    final image = CachedNetworkImage(
        imageUrl: _url!,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => badge,
        errorWidget: (_, __, ___) => badge,
        fadeInDuration: const Duration(milliseconds: 150),
    );
    return ClipOval(child: image);
  }
}

/// Avatar + artist name on one line.
class ArtistLabel extends StatelessWidget {
  final String artist;
  final double avatarSize;
  final TextStyle? style;
  const ArtistLabel({
    super.key,
    required this.artist,
    this.avatarSize = 18,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ArtistAvatar(artist: artist, size: avatarSize),
        const SizedBox(width: 6),
        Flexible(
          child: Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
        ),
      ],
    );
  }
}

/// The picture representing a song: its album cover (looked up once and
/// cached), falling back to the YouTube thumbnail, then a gradient.
class SongArtwork extends StatefulWidget {
  final Song song;
  final double size;
  final double radius;
  final bool shadow;
  const SongArtwork({
    super.key,
    required this.song,
    this.size = 52,
    this.radius = 8,
    this.shadow = false,
  });

  @override
  State<SongArtwork> createState() => _SongArtworkState();
}

class _SongArtworkState extends State<SongArtwork> {
  String? _coverUrl;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SongArtwork old) {
    super.didUpdateWidget(old);
    if (old.song.id != widget.song.id) {
      _coverUrl = null;
      _load();
    }
  }

  Future<void> _load() async {
    final song = widget.song;
    final url = await CoverService.instance.coverFor(song.artist, song.title);
    if (mounted && song.id == widget.song.id && url != null) {
      setState(() => _coverUrl = url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CoverArt(
      seed: widget.song.id,
      url: _coverUrl ?? widget.song.thumbnailUrl,
      size: widget.size,
      radius: widget.radius,
      shadow: widget.shadow,
    );
  }
}
