import 'dart:typed_data';

/// Membaca waktu pengambilan foto dari metadata EXIF sebuah JPEG.
///
/// Dipakai sebelum foto di-encode ulang (yang menghapus EXIF), untuk menguji
/// apakah foto "kamera" memang baru diambil (FR-R11). Di browser laptop,
/// pilihan kamera membuka pemilih file, jadi waktu dari EXIF lebih bisa
/// dipercaya daripada jam saat file dipilih.
///
/// Fungsi murni tanpa package agar mudah diuji. Hanya membaca tag
/// DateTimeOriginal (0x9003) di Exif IFD, lalu DateTime (0x0132) di IFD0
/// sebagai cadangan. Semua kesalahan format menghasilkan null.
class PhotoExif {
  const PhotoExif._();

  static const int _tagExifIfdPointer = 0x8769;
  static const int _tagDateTime = 0x0132;
  static const int _tagDateTimeOriginal = 0x9003;

  /// Waktu pengambilan foto (waktu lokal kamera), atau null bila bukan
  /// JPEG, tidak ada EXIF, atau tag waktunya tidak ada / tidak valid.
  static DateTime? takenAt(Uint8List bytes) {
    try {
      final tiffStart = _findTiffStart(bytes);
      if (tiffStart == null) return null;
      final view = ByteData.sublistView(bytes);
      final Endian endian;
      if (bytes[tiffStart] == 0x49 && bytes[tiffStart + 1] == 0x49) {
        endian = Endian.little; // "II"
      } else if (bytes[tiffStart] == 0x4D && bytes[tiffStart + 1] == 0x4D) {
        endian = Endian.big; // "MM"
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

  /// Posisi awal header TIFF di segmen APP1 "Exif\0\0", atau null.
  static int? _findTiffStart(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
    var offset = 2;
    while (offset + 4 <= bytes.length) {
      if (bytes[offset] != 0xFF) return null;
      final marker = bytes[offset + 1];
      // SOS (awal data gambar) atau EOI: tidak ada EXIF sesudahnya.
      if (marker == 0xDA || marker == 0xD9) return null;
      final length = (bytes[offset + 2] << 8) | bytes[offset + 3];
      if (length < 2) return null;
      if (marker == 0xE1 &&
          offset + 10 <= bytes.length &&
          bytes[offset + 4] == 0x45 && // E
          bytes[offset + 5] == 0x78 && // x
          bytes[offset + 6] == 0x69 && // i
          bytes[offset + 7] == 0x66 && // f
          bytes[offset + 8] == 0x00 &&
          bytes[offset + 9] == 0x00) {
        return offset + 10;
      }
      offset += 2 + length;
    }
    return null;
  }

  /// Posisi entri IFD (12 byte) dengan [tag], atau null.
  static int? _findEntry(ByteData view, int ifd, int tag, Endian endian) {
    final count = view.getUint16(ifd, endian);
    for (var i = 0; i < count; i++) {
      final entry = ifd + 2 + i * 12;
      if (view.getUint16(entry, endian) == tag) return entry;
    }
    return null;
  }

  /// Membaca nilai ASCII "YYYY:MM:DD HH:MM:SS" dari sebuah entri.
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

  /// "2026:12:10 14:05:09" → DateTime lokal. Null bila formatnya salah,
  /// termasuk nilai kosong "0000:00:00 00:00:00".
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
