import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/modules/reporting/models/report_photo_entry.dart';

/// Ringkasan validasi foto kamera laporan Ditemukan (FR-R11) untuk
/// ditampilkan di bawah foto: umur foto, sisa waktu sampai harus diambil
/// ulang, dan jarak ke titik laporan.
///
/// Fungsi murni (tanpa Flutter) agar mudah diuji.
class CameraPhotoStatus {
  final String text;

  /// True bila ada foto yang hampir atau sudah melewati batas waktu.
  final bool warning;

  const CameraPhotoStatus(this.text, {required this.warning});

  /// Sisa menit saat status berubah menjadi peringatan.
  static const int warningMinutes = 5;

  /// Null bila belum ada foto kamera baru (foto lama dari laporan yang
  /// diedit dan foto galeri tidak dihitung).
  static CameraPhotoStatus? describe(
    List<ReportPhotoEntry> photos, {
    required DateTime now,
    double? reportLat,
    double? reportLng,
  }) {
    final camera = [
      for (final photo in photos)
        if (!photo.isExisting && photo.isFromCamera) photo,
    ];
    if (camera.isEmpty) return null;

    // Foto tertua menentukan kapan laporan paling lambat harus dikirim.
    var oldest = camera.first;
    var latest = camera.first;
    for (final photo in camera) {
      if (photo.takenAt!.isBefore(oldest.takenAt!)) oldest = photo;
      if (photo.takenAt!.isAfter(latest.takenAt!)) latest = photo;
    }
    final maxMinutes = ReportRules.foundPhotoMaxAge.inMinutes;
    final ageMinutes = now.difference(oldest.takenAt!).inMinutes;
    final remaining = maxMinutes - ageMinutes;

    final String timing;
    if (remaining <= 0) {
      timing =
          'Foto sudah lebih dari $maxMinutes menit. Hapus lalu ambil ulang '
          'sebelum mengirim.';
    } else if (remaining <= warningMinutes) {
      timing = 'Kirim dalam $remaining menit, atau foto harus diambil ulang.';
    } else {
      timing = ageMinutes < 1
          ? 'Baru saja diambil · sisa $remaining menit'
          : 'Diambil $ageMinutes menit lalu · sisa $remaining menit';
    }

    final photoLat = latest.latitude;
    final photoLng = latest.longitude;
    final String place;
    if (photoLat == null || photoLng == null) {
      place = 'lokasi foto tidak terdeteksi';
    } else if (reportLat == null || reportLng == null) {
      place = 'lokasi foto tercatat';
    } else {
      final distance = ReportRules.haversineMeters(
        photoLat,
        photoLng,
        reportLat,
        reportLng,
      );
      place = '${distance.round()} m dari titik laporan';
    }
    return CameraPhotoStatus(
      '$timing · $place',
      warning: remaining <= warningMinutes,
    );
  }
}
