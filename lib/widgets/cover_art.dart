import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Two colors derived from [seed], so every song/playlist gets its own
/// stable gradient.
List<Color> coverColors(String seed) {
  final hue = (seed.hashCode.abs() % 360).toDouble();
  return [
    HSLColor.fromAHSL(1, hue, 0.55, 0.42).toColor(),
    HSLColor.fromAHSL(1, (hue + 40) % 360, 0.60, 0.22).toColor(),
  ];
}

/// Rounded square cover: the thumbnail when we have one, otherwise a
/// gradient with a music note (also used if the image can't be loaded).
class CoverArt extends StatelessWidget {
  final String seed;
  final String? url;
  final double size;
  final double radius;
  final bool shadow;

  const CoverArt({
    super.key,
    required this.seed,
    this.url,
    this.size = 52,
    this.radius = 8,
    this.shadow = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = coverColors(seed);
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Center(
        child: Icon(Icons.music_note_rounded,
            size: size * 0.5, color: Colors.white.withValues(alpha: 0.85)),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: url == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                // cached on disk, so it also works offline after first view
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
                fadeInDuration: const Duration(milliseconds: 150),
              ),
      ),
    );
  }
}
