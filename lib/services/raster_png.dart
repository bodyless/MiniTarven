import 'dart:typed_data';
import 'dart:ui' as ui;

/// Turns a gallery image into PNG bytes. An existing PNG is kept as-is.
Future<Uint8List> rasterToPng(Uint8List bytes) async {
  if (bytes.length >= 8 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71) {
    return bytes;
  }
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  try {
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('这张图片无法转成 PNG');
    return data.buffer.asUint8List();
  } finally {
    frame.image.dispose();
  }
}
