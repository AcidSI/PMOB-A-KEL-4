import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Representasi gedung atau fasilitas dari OpenStreetMap Overpass API.
class OverpassBuilding {
  final String name;
  final LatLng center;
  final double? minLat;
  final double? maxLat;
  final double? minLon;
  final double? maxLon;
  final bool isBuilding;

  const OverpassBuilding({
    required this.name,
    required this.center,
    this.minLat,
    this.maxLat,
    this.minLon,
    this.maxLon,
    this.isBuilding = true,
  });

  bool containsPoint(LatLng point) {
    if (minLat == null ||
        maxLat == null ||
        minLon == null ||
        maxLon == null) {
      return false;
    }
    // Toleransi kecil (~5 meter) di tepi poligon bangunan
    const pad = 0.000045;
    return point.latitude >= (minLat! - pad) &&
        point.latitude <= (maxLat! + pad) &&
        point.longitude >= (minLon! - pad) &&
        point.longitude <= (maxLon! + pad);
  }

  static OverpassBuilding? fromOverpassElement(Map<String, dynamic> element) {
    final tags = element['tags'];
    if (tags is! Map<String, dynamic>) return null;

    final name = (tags['name']?.toString() ?? '').trim();
    if (name.isEmpty) return null;

    double? lat;
    double? lon;
    if (element['center'] is Map<String, dynamic>) {
      final c = element['center'] as Map<String, dynamic>;
      lat = double.tryParse(c['lat']?.toString() ?? '');
      lon = double.tryParse(c['lon']?.toString() ?? '');
    } else {
      lat = double.tryParse(element['lat']?.toString() ?? '');
      lon = double.tryParse(element['lon']?.toString() ?? '');
    }

    if (lat == null || lon == null) return null;

    double? minLat;
    double? maxLat;
    double? minLon;
    double? maxLon;
    if (element['bounds'] is Map<String, dynamic>) {
      final b = element['bounds'] as Map<String, dynamic>;
      minLat = double.tryParse(b['minlat']?.toString() ?? '');
      maxLat = double.tryParse(b['maxlat']?.toString() ?? '');
      minLon = double.tryParse(b['minlon']?.toString() ?? '');
      maxLon = double.tryParse(b['maxlon']?.toString() ?? '');
    }

    final isBuilding = tags.containsKey('building') ||
        (tags['amenity']?.toString() == 'library') ||
        (tags['amenity']?.toString() == 'university');

    return OverpassBuilding(
      name: name,
      center: LatLng(lat, lon),
      minLat: minLat,
      maxLat: maxLat,
      minLon: minLon,
      maxLon: maxLon,
      isBuilding: isBuilding,
    );
  }
}

/// Service Overpass API (ekosistem OpenStreetMap) khusus wilayah Universitas Andalas.
/// Mengambil dan men-cache seluruh gedung/fasilitas bernama di kawasan Unand
/// agar deteksi saat pin digeser berjalan instan dan akurat (Gedung D, H, dll.).
class OverpassService {
  const OverpassService();

  static const List<String> _endpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  static const String _userAgent = 'FindItUnandApp/1.0 (id.ac.unand.find_it)';

  /// Kotak batas wilayah Kampus Universitas Andalas (south,west,north,east)
  static const String _unandBbox = '-0.9320,100.4400,-0.8980,100.4780';

  static List<OverpassBuilding>? _cachedBuildings;
  static Future<List<OverpassBuilding>>? _inFlightLoad;

  /// Mengambil daftar gedung & fasilitas bernama di kawasan Unand (di-cache di memori).
  Future<List<OverpassBuilding>> getUnandBuildings() {
    if (_cachedBuildings != null) {
      return Future.value(_cachedBuildings!);
    }
    _inFlightLoad ??= _fetchUnandBuildings().whenComplete(() {
      _inFlightLoad = null;
    });
    return _inFlightLoad!;
  }

  /// Mencari gedung/fasilitas tepat di bawah atau dekat koordinat [point].
  Future<OverpassBuilding?> findBuildingAt(
    LatLng point, {
    double maxDistanceMeters = 45.0,
  }) async {
    final buildings = await getUnandBuildings();
    return matchBuildingAt(
      point,
      buildings,
      maxDistanceMeters: maxDistanceMeters,
    );
  }

  /// Pencocokan murni koordinat terhadap daftar gedung Overpass.
  static OverpassBuilding? matchBuildingAt(
    LatLng point,
    List<OverpassBuilding> buildings, {
    double maxDistanceMeters = 45.0,
  }) {
    if (buildings.isEmpty) return null;

    const distance = Distance();
    OverpassBuilding? bestMatch;
    double bestScore = double.infinity;

    for (final b in buildings) {
      final inside = b.containsPoint(point);
      final meters = distance.as(LengthUnit.Meter, point, b.center);
      if (!inside && meters > maxDistanceMeters) continue;

      // Prioritaskan objek yang benar-benar membungkus pin & bertipe gedung
      double score = meters;
      if (inside) score -= 1000.0;
      if (b.isBuilding) score -= 200.0;

      if (score < bestScore) {
        bestScore = score;
        bestMatch = b;
      }
    }
    return bestMatch;
  }

  Future<List<OverpassBuilding>> _fetchUnandBuildings() async {
    const query =
        '[out:json][timeout:10];('
        'way["building"]["name"]($_unandBbox);'
        'way["amenity"]["name"]($_unandBbox);'
        'node["amenity"]["name"]($_unandBbox);'
        ');out bb center tags;';

    for (final endpoint in _endpoints) {
      try {
        final headers = <String, String>{
          'Accept': 'application/json',
          'Content-Type': 'application/x-www-form-urlencoded',
          if (!kIsWeb) 'User-Agent': _userAgent,
        };

        final response = await http
            .post(
              Uri.parse(endpoint),
              headers: headers,
              body: {'data': query},
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode != 200) continue;

        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is! Map<String, dynamic>) continue;
        final elements = decoded['elements'];
        if (elements is! List) continue;

        final parsed = elements
            .whereType<Map<String, dynamic>>()
            .map(OverpassBuilding.fromOverpassElement)
            .whereType<OverpassBuilding>()
            .toList();

        if (parsed.isNotEmpty) {
          _cachedBuildings = parsed;
          return parsed;
        }
      } catch (e) {
        debugPrint('Overpass fetch error ($endpoint): $e');
      }
    }

    return const [];
  }
}
