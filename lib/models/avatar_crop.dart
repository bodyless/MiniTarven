import 'dart:math' as math;

/// A square region of a character picture, stored per character.
///
/// [x] and [y] are the top-left, as fractions of the image width and height.
/// [s] is the side length as a fraction of the image width, so the crop stays
/// square in pixels on any aspect ratio.
class AvatarCrop {
  const AvatarCrop({required this.x, required this.y, required this.s});

  final double x;
  final double y;
  final double s;

  /// Upper-middle square used until the user picks a region.
  factory AvatarCrop.automatic(double imageWidth, double imageHeight) {
    if (imageHeight <= imageWidth * 1.15) {
      final side = math.min(imageWidth, imageHeight);
      return AvatarCrop(
        x: (imageWidth - side) / (2 * imageWidth),
        y: (imageHeight - side) / (2 * imageHeight),
        s: side / imageWidth,
      );
    }
    final fraction = imageHeight > imageWidth * 1.7 ? 0.30 : 0.42;
    final stripHeight = imageHeight * fraction;
    if (stripHeight >= imageWidth) {
      return const AvatarCrop(x: 0, y: 0, s: 1);
    }
    final side = stripHeight;
    return AvatarCrop(
      x: (imageWidth - side) / (2 * imageWidth),
      y: 0,
      s: side / imageWidth,
    );
  }

  AvatarCrop clampTo(double imageWidth, double imageHeight) {
    final maxS = math.min(1.0, imageHeight / imageWidth);
    final minS = math.min(0.12, maxS);
    final side = s.clamp(minS, maxS);
    final heightFraction = side * imageWidth / imageHeight;
    return AvatarCrop(
      x: x.clamp(0.0, math.max(0.0, 1 - side)),
      y: y.clamp(0.0, math.max(0.0, 1 - heightFraction)),
      s: side,
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 's': s};

  static AvatarCrop? parse(Object? raw) {
    if (raw is! Map) return null;
    final x = _num(raw['x']);
    final y = _num(raw['y']);
    final s = _num(raw['s']);
    if (x == null || y == null || s == null || s <= 0) return null;
    return AvatarCrop(x: x, y: y, s: s);
  }
}

double? _num(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}
