import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';

/// Model hasil tempat dari OpenStreetMap Nominatim API.
class NominatimPlace {
  final String name;
  final String displayName;
  final LatLng coordinates;

  const NominatimPlace({
    required this.name,
    required this.displayName,
    required this.coordinates,
  });

  factory NominatimPlace.fromJson(Map<String, dynamic> json) {
    final lat = double.tryParse(json['lat']?.toString() ?? '') ?? 0.0;
    final lon = double.tryParse(json['lon']?.toString() ?? '') ?? 0.0;
    final displayName = (json['display_name']?.toString() ?? '').trim();

    final rawName = (json['name']?.toString() ?? '').trim();
    final address = json['address'] is Map<String, dynamic>
        ? json['address'] as Map<String, dynamic>
        : const <String, dynamic>{};

    final fallbackFromAddress = (address['amenity'] ??
            address['building'] ??
            address['university'] ??
            address['faculty'] ??
            address['road'] ??
            address['neighbourhood'] ??
            '')
        .toString()
        .trim();

    final resolvedName = rawName.isNotEmpty
        ? rawName
        : (fallbackFromAddress.isNotEmpty
            ? fallbackFromAddress
            : (displayName.isNotEmpty
                ? displayName.split(',').first.trim()
                : 'Lokasi Kampus Unand'));

    return NominatimPlace(
      name: resolvedName,
      displayName: displayName.isNotEmpty ? displayName : resolvedName,
      coordinates: LatLng(lat, lon),
    );
  }
}

/// Hasil pencarian Nominatim yang dibatasi khusus wilayah Universitas Andalas.
class NominatimSearchResult {
  final List<NominatimPlace> places;
  final bool hasError;
  final String? message;

  const NominatimSearchResult({
    required this.places,
    this.hasError = false,
    this.message,
  });
}

/// Service OpenStreetMap Nominatim API yang dibatasi HANYA untuk wilayah
/// Universitas Andalas (Limau Manis, Padang).
class NominatimService {
  const NominatimService();

  static const String _baseUrl = 'https://nominatim.openstreetmap.org';
  static const String _userAgent = 'FindItUnandApp/1.0 (id.ac.unand.find_it)';

  /// Kotak batas wilayah Kampus Universitas Andalas (minLon, maxLat, maxLon, minLat)
  static const String unandViewbox = '100.4400,-0.8980,100.4780,-0.9320';

  static const double _minLat = -0.9320;
  static const double _maxLat = -0.8980;
  static const double _minLon = 100.4400;
  static const double _maxLon = 100.4780;

  /// Memeriksa apakah suatu titik koordinat berada di dalam kawasan Universitas Andalas.
  static bool isWithinUnandArea(LatLng point) {
    final inBoundingBox = point.latitude >= _minLat &&
        point.latitude <= _maxLat &&
        point.longitude >= _minLon &&
        point.longitude <= _maxLon;
    if (!inBoundingBox) return false;

    const distance = Distance();
    final metersFromCenter = distance.as(
      LengthUnit.Meter,
      CampusLocations.unandCenter,
      point,
    );
    return metersFromCenter <= CampusLocations.unandCampusRadiusMeters;
  }

  /// Mencari tempat/gedung melalui Nominatim API yang dikunci (bounded=1)
  /// hanya untuk wilayah Universitas Andalas.
  Future<NominatimSearchResult> searchInUnand(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const NominatimSearchResult(places: []);
    }

    final uri = Uri.parse('$_baseUrl/search').replace(
      queryParameters: {
        'q': trimmed,
        'format': 'jsonv2',
        'addressdetails': '1',
        'accept-language': 'id',
        'viewbox': unandViewbox,
        'bounded': '1',
        'limit': '8',
      },
    );

    try {
      final body = await _getJson(uri);
      if (body is! List) {
        return const NominatimSearchResult(places: []);
      }

      final places = body
          .whereType<Map<String, dynamic>>()
          .map(NominatimPlace.fromJson)
          .where((place) => isWithinUnandArea(place.coordinates))
          .toList();

      if (places.isEmpty) {
        return const NominatimSearchResult(
          places: [],
          message:
              'Lokasi tidak ditemukan di wilayah Universitas Andalas. Pencarian hanya berlaku untuk area Unand.',
        );
      }

      return NominatimSearchResult(places: places);
    } catch (e) {
      debugPrint('Nominatim search error: $e');
      return const NominatimSearchResult(
        places: [],
        hasError: true,
        message: 'Gagal menghubungi server OpenStreetMap Nominatim.',
      );
    }
  }

  /// Reverse geocoding (koordinat -> nama gedung/area) melalui Nominatim API.
  /// Mengembalikan null jika koordinat berada di luar wilayah Universitas Andalas.
  Future<NominatimPlace?> reverseInUnand(LatLng point) async {
    if (!isWithinUnandArea(point)) {
      return null;
    }

    final uri = Uri.parse('$_baseUrl/reverse').replace(
      queryParameters: {
        'lat': point.latitude.toStringAsFixed(6),
        'lon': point.longitude.toStringAsFixed(6),
        'format': 'jsonv2',
        'addressdetails': '1',
        'accept-language': 'id',
        'zoom': '18',
      },
    );

    try {
      final body = await _getJson(uri);
      if (body is! Map<String, dynamic> || body.containsKey('error')) {
        return null;
      }
      final place = NominatimPlace.fromJson(body);
      if (!isWithinUnandArea(place.coordinates)) {
        return null;
      }
      return place;
    } catch (e) {
      debugPrint('Nominatim reverse error: $e');
      return null;
    }
  }

  Future<dynamic> _getJson(Uri uri) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (!kIsWeb) 'User-Agent': _userAgent,
    };

    final response = await http
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }
}
