import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:find_it/modules/reporting/domain/photo_exif.dart';
import 'package:find_it/modules/location_discovery/services/location_service.dart';
import 'package:find_it/modules/reporting/services/image_processor.dart';

/// Foto hasil kamera beserta metadata untuk validasi FR-R11.
class CapturedPhoto {
  final Uint8List bytes;
  final DateTime takenAt;
  final double? latitude;
  final double? longitude;

  /// False bila waktu pengambilan tidak dapat dipastikan, yaitu foto dari
  /// browser tanpa metadata waktu. Di browser laptop, pilihan "kamera"
  /// membuka pemilih file, sehingga foto lama bisa ikut terpilih.
  final bool isVerified;

  const CapturedPhoto({
    required this.bytes,
    required this.takenAt,
    this.latitude,
    this.longitude,
    this.isVerified = true,
  });
}

/// Kesalahan akses kamera/galeri dengan pesan yang ramah pengguna (NFR-03).
class PhotoAccessException implements Exception {
  final String message;

  /// True bila kamera memang tidak dapat dipakai (izin ditolak / tidak ada
  /// kamera), sehingga form boleh menawarkan galeri sebagai cadangan.
  final bool cameraUnavailable;

  const PhotoAccessException(this.message, {this.cameraUnavailable = false});

  @override
  String toString() => message;
}

class DeviceImagePicker {
  const DeviceImagePicker({this.locationService = const LocationService()});

  final LocationService locationService;

  /// Kompatibilitas dengan kode lama.
  Future<Uint8List?> pickImage() => pickFromGallery();

  /// Galeri: laporan Lost, atau cadangan laporan Found bila kamera tidak
  /// dapat dipakai. Foto selalu di-encode ulang sehingga metadata EXIF
  /// (termasuk lokasi GPS tempat foto diambil) terhapus, lalu dikompres
  /// ≤ 2 MB (NFR-05).
  Future<Uint8List?> pickFromGallery() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: kIsWeb ? null : 1600,
        maxHeight: kIsWeb ? null : 1600,
        imageQuality: kIsWeb ? null : 85,
      );
      if (image == null) return null;
      return await ImageProcessor.compressToLimit(
        await image.readAsBytes(),
        force: true,
      );
    } on PlatformException catch (error) {
      throw _mapError(error);
    }
  }

  /// Selisih jam yang masih diterima bila jam kamera sedikit lebih cepat.
  static const Duration _clockTolerance = Duration(minutes: 5);

  /// Kamera: wajib untuk laporan Found (FR-R02). Waktu dan posisi dicatat
  /// segera setelah foto diambil agar server dapat memvalidasinya (FR-R11).
  ///
  /// Di browser, waktu diambil dari metadata EXIF foto (dibaca sebelum
  /// metadata dihapus), karena pilihan kamera di laptop membuka pemilih
  /// file. Foto browser tanpa waktu EXIF tetap diterima, tetapi ditandai
  /// belum terverifikasi ([CapturedPhoto.isVerified] = false).
  Future<CapturedPhoto?> captureWithCamera() async {
    try {
      // Di web, gambar asli diminta tanpa diperkecil agar EXIF tidak hilang
      // sebelum sempat dibaca; pengecilan dilakukan oleh ImageProcessor.
      final image = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: kIsWeb ? null : 1600,
        maxHeight: kIsWeb ? null : 1600,
        imageQuality: kIsWeb ? null : 85,
      );
      if (image == null) return null;
      final now = DateTime.now();
      final original = await image.readAsBytes();

      var takenAt = now;
      var isVerified = true;
      if (kIsWeb) {
        final exifTime = PhotoExif.takenAt(original);
        if (exifTime == null || exifTime.isAfter(now.add(_clockTolerance))) {
          isVerified = false;
        } else {
          takenAt = exifTime;
        }
      }

      final position = await locationService.currentPosition();
      final bytes = await ImageProcessor.compressToLimit(original, force: true);
      return CapturedPhoto(
        bytes: bytes,
        takenAt: takenAt,
        latitude: position?.latitude,
        longitude: position?.longitude,
        isVerified: isVerified,
      );
    } on PlatformException catch (error) {
      throw _mapError(error);
    }
  }

  static PhotoAccessException _mapError(PlatformException error) {
    switch (error.code) {
      case 'camera_access_denied':
      case 'camera_access_restricted':
        return const PhotoAccessException(
          'Izin kamera ditolak. Aktifkan izin kamera di Pengaturan, atau '
          'gunakan foto dari galeri.',
          cameraUnavailable: true,
        );
      case 'no_available_camera':
        return const PhotoAccessException(
          'Kamera tidak tersedia di perangkat ini. Gunakan foto dari galeri.',
          cameraUnavailable: true,
        );
      case 'photo_access_denied':
      case 'photo_access_restricted':
        return const PhotoAccessException(
          'Izin galeri ditolak. Aktifkan izin foto di Pengaturan.',
        );
      default:
        return PhotoAccessException(
          'Gagal mengambil foto: ${error.message ?? error.code}',
        );
    }
  }
}
