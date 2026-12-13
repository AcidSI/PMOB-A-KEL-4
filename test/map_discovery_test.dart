import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/location_discovery/services/location_service.dart';
import 'package:find_it/modules/location_discovery/services/nominatim_service.dart';
import 'package:find_it/modules/location_discovery/services/overpass_service.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';

void main() {
  group('CampusLocations & Coordinates Tests (Modul 2)', () {
    test('CampusLocations resolves known Unand places accurately', () {
      final perpusCoord = CampusLocations.getCoordinates('Perpustakaan Pusat');
      expect(perpusCoord.latitude, closeTo(-0.91333, 0.001));
      expect(perpusCoord.longitude, closeTo(100.46040, 0.001));

      final teknikCoord = CampusLocations.getCoordinates('Kantin Fakultas Teknik');
      expect(teknikCoord.latitude, closeTo(-0.91334, 0.001));

      final gkbCoord = CampusLocations.getCoordinates('Ruang Kelas GKB 1');
      expect(gkbCoord.latitude, closeTo(-0.91376, 0.001));
    });

    test('CampusLocations fallback produces coordinates near Unand center', () {
      final fallbackCoord = CampusLocations.getCoordinates(
        'Lokasi Antah Berantah',
        fallbackSeed: 'test-seed',
      );
      expect(fallbackCoord.latitude, closeTo(CampusLocations.unandCenter.latitude, 0.01));
      expect(fallbackCoord.longitude, closeTo(CampusLocations.unandCenter.longitude, 0.01));
    });

    test('getNearestLandmark correctly identifies closest Unand building', () {
      final perpusPos = const LatLng(-0.91333, 100.46040);
      final landmark = CampusLocations.getNearestLandmark(perpusPos);
      expect(landmark, 'Perpustakaan Pusat');
    });
  });

  group('LocationService Tests (Modul 2 - FR-L01 & FR-L06)', () {
    const service = LocationService();

    test('formatDistance formats meters and kilometers properly', () {
      expect(service.formatDistance(5), '< 10 m');
      expect(service.formatDistance(150), '150 m');
      expect(service.formatDistance(1250), '1.3 km');
    });

    test('getItemsInRadius filters items correctly within given radius (FR-L06)', () {
      final center = CampusLocations.unandCenter;

      final itemNear = Item(
        id: 'item-near',
        nameItem: 'Buku',
        subtitle: 'Dekat Rektorat',
        description: 'Buku tertinggal',
        location: 'Perpustakaan Pusat',
        isFound: false,
        category: 'Dokumen',
        latitude: center.latitude + 0.0002,
        longitude: center.longitude + 0.0002,
      );

      final itemFar = Item(
        id: 'item-far',
        nameItem: 'Helm',
        subtitle: 'Jauh di Pasar Baru',
        description: 'Helm tertinggal',
        location: 'Pasar Baru',
        isFound: false,
        category: 'Aksesori',
        latitude: -0.92500, // ~1.5 km away
        longitude: 100.43000,
      );

      final filtered = service.getItemsInRadius(
        userPosition: center,
        items: [itemNear, itemFar],
        radiusMeters: 500.0,
      );

      expect(filtered.length, 1);
      expect(filtered.first.id, 'item-near');
    });
  });

  group('Item model coordinates test', () {
    test('Item hasCoordinates reflects latitude and longitude presence', () {
      final itemWithCoords = Item(
        id: '1',
        nameItem: 'Laptop',
        subtitle: 'Hilang',
        description: 'Deskripsi',
        location: 'Perpus',
        isFound: false,
        category: 'Elektronik',
        latitude: -0.9146,
        longitude: 100.4598,
      );
      expect(itemWithCoords.hasCoordinates, isTrue);

      final itemWithoutCoords = Item(
        id: '2',
        nameItem: 'Laptop',
        subtitle: 'Hilang',
        description: 'Deskripsi',
        location: 'Perpus',
        isFound: false,
        category: 'Elektronik',
      );
      expect(itemWithoutCoords.hasCoordinates, isFalse);
    });
  });

  group('Word boundary search accuracy test (Issue #4)', () {
    test('Regex boundary \\btas matches "Tas Ransel" but excludes "Universitas" and "Fakultas"', () {
      final token = 'tas';
      final regex = RegExp(r'\b' + RegExp.escape(token), caseSensitive: false);

      // Should match:
      expect(regex.hasMatch('Tas Ransel'), isTrue);
      expect(regex.hasMatch('tas selempang hitam'), isTrue);
      expect(regex.hasMatch('Tas & Ransel'), isTrue);

      // MUST NOT match words ending with tas or having tas in the middle:
      expect(regex.hasMatch('Universitas Andalas'), isFalse);
      expect(regex.hasMatch('Kantin Fakultas Teknik'), isFalse);
      expect(regex.hasMatch('Tumbler berwarna hijau di Perpustakaan Universitas'), isFalse);
      expect(regex.hasMatch('komunitas mahasiswa'), isFalse);
      expect(regex.hasMatch('kualitas terbaik'), isFalse);
    });
  });

  group('Campus Location Picker Tests (Issue #5 & Google Maps Style Picker)', () {
    test('CampusLocations.getNearestLandmarkDetails returns accurate building and distance', () {
      final perpusPos = const LatLng(-0.91333, 100.46040);
      final details = CampusLocations.getNearestLandmarkDetails(perpusPos);

      expect(details.name, 'Perpustakaan Pusat');
      expect(details.distanceMeters, lessThan(5.0));
      expect(details.coordinates.latitude, closeTo(-0.91333, 0.0001));
    });
  });

  group('NominatimService Unand Boundary Tests', () {
    test('isWithinUnandArea accepts Unand coordinates and rejects outside locations', () {
      expect(NominatimService.isWithinUnandArea(CampusLocations.unandCenter), isTrue);
      expect(NominatimService.isWithinUnandArea(const LatLng(-0.91462, 100.45981)), isTrue);

      // Titik di luar kampus Unand (mis. pusat kota Padang)
      expect(NominatimService.isWithinUnandArea(const LatLng(-0.9471, 100.4172)), isFalse);
      // Titik jauh di luar Padang
      expect(NominatimService.isWithinUnandArea(const LatLng(-6.2088, 106.8456)), isFalse);
    });

    test('NominatimPlace.fromJson parses place name and coordinates properly', () {
      final place = NominatimPlace.fromJson({
        'lat': '-0.91462',
        'lon': '100.45981',
        'name': 'Perpustakaan Universitas Andalas',
        'display_name': 'Perpustakaan Universitas Andalas, Limau Manis, Padang',
      });

      expect(place.name, 'Perpustakaan Universitas Andalas');
      expect(place.coordinates.latitude, closeTo(-0.91462, 0.0001));
      expect(place.coordinates.longitude, closeTo(100.45981, 0.0001));
      expect(NominatimService.isWithinUnandArea(place.coordinates), isTrue);
    });
  });

  group('OverpassService Building Detection Tests', () {
    test('OverpassService matches Gedung D and Gedung H accurately inside their bounds', () {
      final gedungD = OverpassBuilding.fromOverpassElement({
        'type': 'way',
        'id': 323774740,
        'center': {'lat': -0.9135412, 'lon': 100.4614404},
        'bounds': {
          'minlat': -0.9138748,
          'maxlat': -0.9132076,
          'minlon': 100.4611655,
          'maxlon': 100.4617152,
        },
        'tags': {'building': 'yes', 'name': 'Gedung D'},
      })!;

      final gedungH = OverpassBuilding.fromOverpassElement({
        'type': 'way',
        'id': 323774744,
        'center': {'lat': -0.9134439, 'lon': 100.4624785},
        'bounds': {
          'minlat': -0.9136845,
          'maxlat': -0.9132461,
          'minlon': 100.4621587,
          'maxlon': 100.4628306,
        },
        'tags': {'building': 'yes', 'name': 'Gedung H'},
      })!;

      final parkiranG = OverpassBuilding.fromOverpassElement({
        'type': 'node',
        'id': 2088064558,
        'lat': -0.9126670,
        'lon': 100.4627208,
        'tags': {'amenity': 'parking', 'name': 'Parkiran Gedung G'},
      })!;

      final buildings = [gedungD, gedungH, parkiranG];

      final matchD = OverpassService.matchBuildingAt(
        const LatLng(-0.91356, 100.46151),
        buildings,
      );
      expect(matchD?.name, 'Gedung D');

      final matchH = OverpassService.matchBuildingAt(
        const LatLng(-0.91344, 100.46247),
        buildings,
      );
      expect(matchH?.name, 'Gedung H');
    });
  });
}
