import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';

typedef GeoPoint = ({double latitude, double longitude});

enum LocationAccessStatus {
  ready,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  error,
}

class UserLocationResult {
  final LatLng? position;
  final LocationAccessStatus status;
  final String message;

  const UserLocationResult({
    required this.position,
    required this.status,
    required this.message,
  });

  bool get isSuccess => status == LocationAccessStatus.ready && position != null;
}

class LocationService {
  const LocationService();

  Future<GeoPoint?> currentPosition() async {
    final result = await determinePosition();
    final position = result.position;
    if (position == null) return null;
    return (latitude: position.latitude, longitude: position.longitude);
  }

  Future<UserLocationResult> determinePosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const UserLocationResult(
          position: null,
          status: LocationAccessStatus.serviceDisabled,
          message:
              'Layanan GPS perangkat belum aktif. Silakan aktifkan GPS untuk mendeteksi posisi Anda di kampus.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const UserLocationResult(
            position: null,
            status: LocationAccessStatus.permissionDenied,
            message:
                'Izin akses lokasi ditolak. Anda tetap dapat menjelajahi peta kampus Unand secara manual.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const UserLocationResult(
          position: null,
          status: LocationAccessStatus.permissionDeniedForever,
          message:
              'Izin lokasi ditolak secara permanen di pengaturan perangkat. Buka pengaturan aplikasi untuk mengizinkan.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      return UserLocationResult(
        position: LatLng(position.latitude, position.longitude),
        status: LocationAccessStatus.ready,
        message: 'Lokasi GPS berhasil ditemukan.',
      );
    } catch (e) {
      debugPrint('Error getting location: $e');
      return UserLocationResult(
        position: null,
        status: LocationAccessStatus.error,
        message: 'Gagal memperoleh koordinat GPS: $e',
      );
    }
  }

  double distanceBetween(LatLng start, LatLng end) {
    return Geolocator.distanceBetween(
      start.latitude,
      start.longitude,
      end.latitude,
      end.longitude,
    );
  }

  String formatDistance(double meters) {
    if (meters < 10) return '< 10 m';
    if (meters < 1000) return '${meters.round()} m';
    final km = meters / 1000.0;
    return '${km.toStringAsFixed(1)} km';
  }

  List<Item> getItemsInRadius({
    required LatLng userPosition,
    required List<Item> items,
    double radiusMeters = 500.0,
  }) {
    return items.where((item) {
      final itemPos = LatLng(
        item.latitude ?? CampusLocations.getCoordinates(item.location, fallbackSeed: item.id).latitude,
        item.longitude ?? CampusLocations.getCoordinates(item.location, fallbackSeed: item.id).longitude,
      );
      final dist = distanceBetween(userPosition, itemPos);
      return dist <= radiusMeters;
    }).toList();
  }
}
