import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'package:find_it/modules/reporting/services/device_image_picker.dart'
    show PhotoAccessException;
import 'package:find_it/modules/reporting/services/image_processor.dart';

/// Mengambil dan menyiapkan foto profil.
///
/// Hasil akhir selalu JPEG persegi [outputSize]×[outputSize] px tanpa
/// metadata EXIF (lokasi GPS ikut terhapus), biasanya 30–80 KB.
class AvatarService {
  const AvatarService();

  static const int outputSize = 512;
  static const int jpegQuality = 85;

  /// Batas ukuran hasil olahan (pengaman; normalnya jauh di bawah ini).
  static const int maxAvatarBytes = 300 * 1024;

  /// [fromCamera] = true membuka kamera depan; false membuka galeri.
  /// Mengembalikan null bila pengguna membatalkan.
  Future<Uint8List?> pick({required bool fromCamera}) async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: kIsWeb ? null : 1600,
        maxHeight: kIsWeb ? null : 1600,
        imageQuality: kIsWeb ? null : 90,
      );
    } on PlatformException catch (error) {
      throw _mapError(error, fromCamera: fromCamera);
    }
    if (file == null) return null;
    return prepare(await file.readAsBytes());
  }

  /// Ubah foto apa pun (JPEG/PNG/HEIC dari galeri) menjadi avatar persegi.
  Future<Uint8List> prepare(Uint8List original) async {
    final Uint8List jpeg;
    try {
      // Decode lewat mesin Flutter (mendukung lebih banyak format) dan
      // encode ulang → EXIF hilang, ukuran sudah diperkecil.
      jpeg = await ImageProcessor.compressToLimit(original, force: true);
    } catch (_) {
      throw const PhotoAccessException(
        'Foto tidak dapat dibaca. Pilih foto lain (JPG atau PNG).',
      );
    }
    final decoded = img.decodeJpg(jpeg);
    if (decoded == null) {
      throw const PhotoAccessException('Foto tidak dapat dibaca.');
    }
    // Potong bagian tengah menjadi persegi lalu perkecil.
    final square = img.copyResizeCropSquare(
      decoded,
      size: outputSize,
      interpolation: img.Interpolation.average,
    );
    final result = img.encodeJpg(square, quality: jpegQuality);
    if (result.lengthInBytes > maxAvatarBytes) {
      return img.encodeJpg(square, quality: 70);
    }
    return result;
  }

  static PhotoAccessException _mapError(
    PlatformException error, {
    required bool fromCamera,
  }) {
    switch (error.code) {
      case 'camera_access_denied':
      case 'camera_access_restricted':
        return const PhotoAccessException(
          'Izin kamera ditolak. Aktifkan di Pengaturan atau pilih dari galeri.',
          cameraUnavailable: true,
        );
      case 'no_available_camera':
        return const PhotoAccessException(
          'Kamera tidak tersedia. Pilih foto dari galeri.',
          cameraUnavailable: true,
        );
      case 'photo_access_denied':
      case 'photo_access_restricted':
        return const PhotoAccessException(
          'Izin galeri ditolak. Aktifkan izin foto di Pengaturan.',
        );
      default:
        return PhotoAccessException(
          'Gagal ${fromCamera ? 'membuka kamera' : 'membuka galeri'}: '
          '${error.message ?? error.code}',
        );
    }
  }
}
