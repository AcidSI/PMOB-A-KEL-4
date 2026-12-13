import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:find_it/modules/reporting/domain/photo_exif.dart';
import 'package:find_it/modules/location_discovery/services/location_service.dart';
import 'package:find_it/modules/reporting/services/image_processor.dart';

class CapturedPhoto {
  final Uint8List bytes;
  final DateTime takenAt;
  final double? latitude;
  final double? longitude;

  final bool isVerified;

  const CapturedPhoto({
    required this.bytes,
    required this.takenAt,
    this.latitude,
    this.longitude,
    this.isVerified = true,
  });
}

class PhotoAccessException implements Exception {
  final String message;

  final bool cameraUnavailable;

  const PhotoAccessException(this.message, {this.cameraUnavailable = false});

  @override
  String toString() => message;
}

class DeviceImagePicker {
  const DeviceImagePicker({this.locationService = const LocationService()});

  final LocationService locationService;

  Future<Uint8List?> pickImage() => pickFromGallery();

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

  static const Duration _clockTolerance = Duration(minutes: 5);

  Future<CapturedPhoto?> captureWithCamera() async {
    try {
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
