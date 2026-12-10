import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'package:find_it/modules/reporting/domain/report_rules.dart';

/// Kompresi foto di perangkat agar ≤ 2 MB per foto (NFR-05).
///
/// Foto di-decode oleh mesin Flutter (dart:ui) menjadi piksel mentah, lalu
/// di-encode ulang sebagai JPEG dengan package `image`. Karena dibangun dari
/// piksel mentah, metadata EXIF (termasuk lokasi GPS) selalu terhapus.
/// JPEG berukuran ±200–500 KB untuk foto 1280 px, jauh lebih kecil daripada
/// PNG, sehingga resolusi tidak perlu diturunkan dan unggahan ke server
/// nanti lebih ringan.
class ImageProcessor {
  const ImageProcessor._();

  /// Ukuran sisi terpanjang dan kualitas JPEG yang dicoba berurutan sampai
  /// hasilnya ≤ [maxBytes].
  static const List<(int, int)> _attempts = [
    (1280, 82),
    (1280, 70),
    (1024, 70),
    (800, 65),
    (640, 60),
  ];

  /// [force] = true memaksa decode dan encode ulang meski ukuran sudah kecil
  /// (dipakai untuk menghapus EXIF).
  static Future<Uint8List> compressToLimit(
    Uint8List bytes, {
    int maxBytes = ReportRules.maxPhotoBytes,
    bool force = false,
  }) async {
    if (!force && bytes.lengthInBytes <= maxBytes) return bytes;

    final (originalWidth, originalHeight) = await _size(bytes);
    final longestSide =
        originalWidth > originalHeight ? originalWidth : originalHeight;

    int? lastMaxSide;
    img.Image? pixels;
    for (final (maxSide, quality) in _attempts) {
      if (maxSide != lastMaxSide) {
        final scale = (maxSide / longestSide).clamp(0.0, 1.0);
        pixels = await _decodeRgba(
          bytes,
          width: (originalWidth * scale).round().clamp(1, originalWidth),
          height: (originalHeight * scale).round().clamp(1, originalHeight),
        );
        lastMaxSide = maxSide;
      }
      final jpeg = img.encodeJpg(pixels!, quality: quality);
      if (jpeg.lengthInBytes <= maxBytes) return jpeg;
    }
    throw StateError('Ukuran foto masih lebih dari 2 MB. Pilih foto lain.');
  }

  static Future<(int, int)> _size(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final size = (frame.image.width, frame.image.height);
      frame.image.dispose();
      return size;
    } finally {
      codec.dispose();
    }
  }

  /// Piksel RGBA mentah dalam ukuran [width] × [height], tanpa metadata.
  static Future<img.Image> _decodeRgba(
    Uint8List bytes, {
    required int width,
    required int height,
  }) async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: width,
      targetHeight: height,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (data == null) throw StateError('Foto tidak dapat dibaca.');
        return img.Image.fromBytes(
          width: frame.image.width,
          height: frame.image.height,
          bytes: data.buffer,
          bytesOffset: data.offsetInBytes,
          numChannels: 4,
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
