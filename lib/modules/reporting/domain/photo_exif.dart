import 'dart:typed_data';

class PhotoExif {
  const PhotoExif._();

  static const int _tagExifIfdPointer = 0x8769;
  static const int _tagDateTime = 0x0132;
  static const int _tagDateTimeOriginal = 0x9003;

  static DateTime? takenAt(Uint8List bytes) {
    try {
      final tiffStart = _findTiffStart(bytes);
      if (tiffStart == null) return null;
      final view = ByteData.sublistView(bytes);
      final Endian endian;
      if (bytes[tiffStart] == 0x49 && bytes[tiffStart + 1] == 0x49) {
        endian = Endian.little;
      } else if (bytes[tiffStart] == 0x4D && bytes[tiffStart + 1] == 0x4D) {
        endian = Endian.big;
      } else {
        return null;
      }
      if (view.getUint16(tiffStart + 2, endian) != 0x002A) return null;
      final ifd0 = tiffStart + view.getUint32(tiffStart + 4, endian);

      final exifPointer = _findEntry(view, ifd0, _tagExifIfdPointer, endian);
      if (exifPointer != null) {
        final exifIfd = tiffStart + view.getUint32(exifPointer + 8, endian);
        final original = _readDate(
          bytes,
          view,
          tiffStart,
          _findEntry(view, exifIfd, _tagDateTimeOriginal, endian),
          endian,
        );
        if (original != null) return original;
      }
      return _readDate(
        bytes,
        view,
        tiffStart,
        _findEntry(view, ifd0, _tagDateTime, endian),
        endian,
      );
    } on RangeError {
      return null;
    }
  }

  static int? _findTiffStart(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
    var offset = 2;
    while (offset + 4 <= bytes.length) {
      if (bytes[offset] != 0xFF) return null;
      final marker = bytes[offset + 1];
      if (marker == 0xDA || marker == 0xD9) return null;
      final length = (bytes[offset + 2] << 8) | bytes[offset + 3];
      if (length < 2) return null;
      if (marker == 0xE1 &&
          offset + 10 <= bytes.length &&
          bytes[offset + 4] == 0x45 &&
          bytes[offset + 5] == 0x78 &&
          bytes[offset + 6] == 0x69 &&
          bytes[offset + 7] == 0x66 &&
          bytes[offset + 8] == 0x00 &&
          bytes[offset + 9] == 0x00) {
        return offset + 10;
      }
      offset += 2 + length;
    }
    return null;
  }

  static int? _findEntry(ByteData view, int ifd, int tag, Endian endian) {
    final count = view.getUint16(ifd, endian);
    for (var i = 0; i < count; i++) {
      final entry = ifd + 2 + i * 12;
      if (view.getUint16(entry, endian) == tag) return entry;
    }
    return null;
  }

  static DateTime? _readDate(
    Uint8List bytes,
    ByteData view,
    int tiffStart,
    int? entry,
    Endian endian,
  ) {
    if (entry == null) return null;
    const asciiType = 2;
    if (view.getUint16(entry + 2, endian) != asciiType) return null;
    final count = view.getUint32(entry + 4, endian);
    if (count < 19) return null;
    final start = tiffStart + view.getUint32(entry + 8, endian);
    final text = String.fromCharCodes(bytes.sublist(start, start + 19));
    return parse(text);
  }

  static DateTime? parse(String text) {
    final match = RegExp(
      r'^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2}):(\d{2})',
    ).firstMatch(text);
    if (match == null) return null;
    final parts = [for (var i = 1; i <= 6; i++) int.parse(match.group(i)!)];
    if (parts[0] < 1990 || parts[1] < 1 || parts[1] > 12 || parts[2] < 1) {
      return null;
    }
    return DateTime(parts[0], parts[1], parts[2], parts[3], parts[4], parts[5]);
  }
}
