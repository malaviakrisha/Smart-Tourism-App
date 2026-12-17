import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models/shop_model.dart';

/// Produces a small thumbnail for the listing document, with no upload service.
Future<Uint8List> makeShopThumbnail(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
    throw const FormatException('Choose an image smaller than 8 MB.');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final ui.ImageDescriptor descriptor;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
  } catch (_) {
    buffer.dispose();
    throw const FormatException('Choose a readable image.');
  }
  try {
    for (final limit in [360, 240, 160]) {
      final longest = descriptor.width > descriptor.height
          ? descriptor.width
          : descriptor.height;
      final scale = longest > limit ? limit / longest : 1.0;
      final codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * scale).round().clamp(1, limit),
        targetHeight: (descriptor.height * scale).round().clamp(1, limit),
      );
      try {
        final image = (await codec.getNextFrame()).image;
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          if (png != null && png.lengthInBytes <= maxShopPhotoBytes) {
            return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
          }
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    }
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
  throw const FormatException(
    'Could not shrink this photo. Try a smaller one.',
  );
}
