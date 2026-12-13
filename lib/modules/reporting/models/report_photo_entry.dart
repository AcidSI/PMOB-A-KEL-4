import 'dart:typed_data';

class ReportPhotoEntry {
  Uint8List bytes;
  final DateTime? takenAt;
  final double? latitude;
  final double? longitude;
  bool blurred;

  final bool isExisting;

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
