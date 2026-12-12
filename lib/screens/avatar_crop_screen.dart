import 'package:flutter/material.dart';

import '../models/avatar_crop.dart';
import '../widgets/avatar_region.dart';

/// The user dragged a square on this character's picture.
class AvatarCropChoice {
  const AvatarCropChoice.custom(this.crop) : automatic = false;
  const AvatarCropChoice.automatic()
      : automatic = true,
        crop = null;

  final bool automatic;
  final AvatarCrop? crop;
}

class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({super.key, required this.image, this.initial});

  final ImageProvider image;
  final AvatarCrop? initial;

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;
  AvatarCrop? _crop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listen();
  }

  void _listen() {
    _stop();
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    _stream = stream;
    _listener = ImageStreamListener((info, _) {
      if (!mounted) {
        info.dispose();
        return;
      }
      setState(() {
        _info?.dispose();
        _info = info;
        _crop ??= (widget.initial ?? AvatarCrop.automatic(info.image.width.toDouble(), info.image.height.toDouble()))
            .clampTo(info.image.width.toDouble(), info.image.height.toDouble());
      });
    });
    stream.addListener(_listener!);
  }

  void _stop() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _listener = null;
    _stream = null;
  }

  @override
  void dispose() {
    _stop();
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final crop = _crop;
    return Scaffold(
      appBar: AppBar(
        title: const Text('选择头像'),
        actions: [
          TextButton(
            onPressed: info == null ? null : () => Navigator.pop(context, const AvatarCropChoice.automatic()),
            child: const Text('自动'),
          ),
          TextButton(
            onPressed: crop == null ? null : () => Navigator.pop(context, AvatarCropChoice.custom(crop)),
            child: const Text('保存'),
          ),
        ],
      ),
      body: info == null || crop == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return _CropStage(
                          image: widget.image,
                          imageWidth: info.image.width.toDouble(),
                          imageHeight: info.image.height.toDouble(),
                          crop: crop,
                          maxWidth: constraints.maxWidth,
                          maxHeight: constraints.maxHeight,
                          onCrop: (next) => setState(() => _crop = next),
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Row(
                    children: [
                      AvatarRegionImage(
                        image: widget.image,
                        imageWidth: info.image.width.toDouble(),
                        imageHeight: info.image.height.toDouble(),
                        crop: crop,
                        size: 56,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('拖动方框移动，双指缩放大小。圆圈是聊天气泡上会显示的头像。')),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _CropStage extends StatefulWidget {
  const _CropStage({
    required this.image,
    required this.imageWidth,
    required this.imageHeight,
    required this.crop,
    required this.maxWidth,
    required this.maxHeight,
    required this.onCrop,
  });

  final ImageProvider image;
  final double imageWidth;
  final double imageHeight;
  final AvatarCrop crop;
  final double maxWidth;
  final double maxHeight;
  final ValueChanged<AvatarCrop> onCrop;

  @override
  State<_CropStage> createState() => _CropStageState();
}

class _CropStageState extends State<_CropStage> {
  AvatarCrop? _origin;
  var _pan = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final scale = mathMin(widget.maxWidth / widget.imageWidth, widget.maxHeight / widget.imageHeight);
    final displayWidth = widget.imageWidth * scale;
    final displayHeight = widget.imageHeight * scale;
    final left = (widget.maxWidth - displayWidth) / 2;
    final top = (widget.maxHeight - displayHeight) / 2;
    final imageRect = Rect.fromLTWH(left, top, displayWidth, displayHeight);
    final crop = widget.crop;
    final hole = Rect.fromLTWH(
      imageRect.left + crop.x * imageRect.width,
      imageRect.top + crop.y * imageRect.height,
      crop.s * imageRect.width,
      crop.s * imageRect.width,
    );
    return GestureDetector(
      onScaleStart: (_) {
        _origin = widget.crop;
        _pan = Offset.zero;
      },
      onScaleUpdate: (details) {
        final origin = _origin;
        if (origin == null || imageRect.width == 0 || imageRect.height == 0) return;
        _pan += details.focalPointDelta;
        final next = AvatarCrop(
          x: origin.x + _pan.dx / imageRect.width,
          y: origin.y + _pan.dy / imageRect.height,
          s: origin.s * details.scale,
        );
        widget.onCrop(next.clampTo(widget.imageWidth, widget.imageHeight));
      },
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: imageRect,
            child: Image(image: widget.image, fit: BoxFit.fill),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _HolePainter(hole)),
            ),
          ),
        ],
      ),
    );
  }
}

double mathMin(double a, double b) => a < b ? a : b;

class _HolePainter extends CustomPainter {
  const _HolePainter(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x99000000));
    canvas.drawRect(hole, Paint()..blendMode = BlendMode.clear);
    canvas.restore();
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    canvas.drawRect(hole, border);
    canvas.drawCircle(hole.center, hole.shortestSide / 2, border..color = const Color(0xCCFFFFFF));
  }

  @override
  bool shouldRepaint(covariant _HolePainter oldDelegate) => oldDelegate.hole != hole;
}
