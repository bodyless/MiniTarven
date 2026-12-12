import 'package:flutter/material.dart';

import '../models/avatar_crop.dart';

/// Paints one square of a character picture. The chat avatar clips this to a circle.
class AvatarRegionImage extends StatelessWidget {
  const AvatarRegionImage({
    super.key,
    required this.image,
    required this.imageWidth,
    required this.imageHeight,
    required this.crop,
    required this.size,
  });

  final ImageProvider image;
  final double imageWidth;
  final double imageHeight;
  final AvatarCrop crop;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fitted = crop.clampTo(imageWidth, imageHeight);
    final cropSize = fitted.s * imageWidth;
    final left = fitted.x * imageWidth;
    final top = fitted.y * imageHeight;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: FittedBox(
          fit: BoxFit.fill,
          child: ClipRect(
            child: SizedBox(
              width: cropSize,
              height: cropSize,
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: imageWidth,
                maxWidth: imageWidth,
                minHeight: imageHeight,
                maxHeight: imageHeight,
                child: Transform.translate(
                  offset: Offset(-left, -top),
                  child: Image(
                    image: image,
                    width: imageWidth,
                    height: imageHeight,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
