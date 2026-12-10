import 'dart:typed_data';

/// Foto di dalam form laporan (sebelum dikirim).
class ReportPhotoEntry {
  Uint8List bytes;
  final DateTime? takenAt;
  final double? latitude;
  final double? longitude;
  bool blurred;

  /// Foto lama dari laporan yang sedang diedit (sudah lolos validasi).
  final bool isExisting;

  /// Foto laporan Found yang tidak bisa dipastikan diambil langsung: dipilih
  /// dari galeri karena kamera tidak bisa dipakai, atau foto browser tanpa
  /// waktu EXIF. Laporan akan diberi tanda "foto belum terverifikasi".
  final bool isUnverified;

  ReportPhotoEntry(
    this.bytes, {
    this.takenAt,
    this.latitude,
    this.longitude,
    this.blurred = false,
    this.isExisting = false,
    this.isUnverified = false,
  });

  bool get isFromCamera => takenAt != null;
}
