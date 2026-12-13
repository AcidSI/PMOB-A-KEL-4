import 'package:latlong2/latlong.dart';

/// Utilitas koordinat area kampus Universitas Andalas (Limau Manis, Padang).
/// Digunakan untuk Modul 2: Location & Discovery (FR-L01, FR-L02, FR-L05).
class CampusLocations {
  CampusLocations._();

  /// Titik tengah kampus Universitas Andalas (sekitar Gedung Rektorat & Perpustakaan)
  static const LatLng unandCenter = LatLng(-0.91482, 100.46038);

  /// Radius perkiraan kampus Unand (meter)
  static const double unandCampusRadiusMeters = 2500.0;

  /// Daftar titik referensi gedung dan fasilitas utama di Universitas Andalas
  /// (diselaraskan dengan koordinat asli OpenStreetMap Kampus Unand Limau Manis)
  static const Map<String, LatLng> landmarks = {
    'Perpustakaan Pusat': LatLng(-0.91333, 100.46040),
    'Gedung Rektorat': LatLng(-0.91524, 100.45795),
    'Parkiran Rektorat': LatLng(-0.91507, 100.45754),
    'Aula Rektorat': LatLng(-0.91524, 100.45795),
    'Convention Hall': LatLng(-0.91685, 100.45821),
    'Kantin Fakultas Teknik': LatLng(-0.91334, 100.46440),
    'Ruang Kelas GKB 1': LatLng(-0.91376, 100.45958),
    'Ruang Diskusi GKB 2': LatLng(-0.91284, 100.46098),
    'Toilet GKB 3': LatLng(-0.91274, 100.46193),
    'GKB (Gedung Kuliah Bersama)': LatLng(-0.91354, 100.46144),
    'Lapangan Olahraga': LatLng(-0.91619, 100.45901),
    'Masjid Kampus': LatLng(-0.91748, 100.45739),
    'Student Center': LatLng(-0.91704, 100.45502),
    'Ruang Kelas FMIPA': LatLng(-0.91076, 100.46129),
    'Lab Komputer Fasilkom': LatLng(-0.91531, 100.46100),
    'Fakultas Teknologi Informasi': LatLng(-0.91531, 100.46100),
    'Kantin Pusat': LatLng(-0.91423, 100.45977),
    'Parkiran Fakultas Ekonomi': LatLng(-0.91396, 100.45787),
    'Gedung PKM': LatLng(-0.91704, 100.45502),
    'Fakultas Hukum': LatLng(-0.91734, 100.45912),
    'Fakultas Kedokteran': LatLng(-0.91600, 100.46300),
    'Fakultas Pertanian': LatLng(-0.91144, 100.46017),
    'Fakultas Peternakan': LatLng(-0.91230, 100.45915),
    'Fakultas Farmasi': LatLng(-0.91480, 100.46190),
    'Fakultas Ilmu Budaya': LatLng(-0.91655, 100.46095),
    'Fakultas Keperawatan': LatLng(-0.91580, 100.46400),
    'Auditorium Unand': LatLng(-0.91478, 100.45876),
    'Danau Unand': LatLng(-0.91300, 100.45950),
    'Poliklinik Unand': LatLng(-0.91981, 100.45535),
    'Gerbang Utama Unand': LatLng(-0.92300, 100.44800),
  };

  /// Mendapatkan koordinat dari nama lokasi teks.
  /// Melakukan pencocokan kata kunci toleran terhadap variasi penulisan.
  static LatLng getCoordinates(String? locationName, {String fallbackSeed = ''}) {
    if (locationName == null || locationName.trim().isEmpty) {
      return _generateJitteredCenter(fallbackSeed);
    }

    final query = locationName.toLowerCase().trim();

    // 1. Cek kecocokan langsung pada dictionary
    for (final entry in landmarks.entries) {
      if (entry.key.toLowerCase() == query) {
        return entry.value;
      }
    }

    // 2. Cek kecocokan parsial berdasarkan kata kunci utama di kampus Unand
    if (query.contains('perpustakaan')) {
      return landmarks['Perpustakaan Pusat']!;
    }
    if (query.contains('teknik')) {
      return landmarks['Kantin Fakultas Teknik']!;
    }
    if (query.contains('gkb 1') || query.contains('gkb1')) {
      return landmarks['Ruang Kelas GKB 1']!;
    }
    if (query.contains('gkb 2') || query.contains('gkb2')) {
      return landmarks['Ruang Diskusi GKB 2']!;
    }
    if (query.contains('gkb 3') || query.contains('gkb3')) {
      return landmarks['Toilet GKB 3']!;
    }
    if (query.contains('gkb') || query.contains('kuliah bersama')) {
      return landmarks['GKB (Gedung Kuliah Bersama)']!;
    }
    if (query.contains('lapangan') || query.contains('olahraga')) {
      return landmarks['Lapangan Olahraga']!;
    }
    if (query.contains('masjid') || query.contains('mushalla') || query.contains('nurul ilmi')) {
      return landmarks['Masjid Kampus']!;
    }
    if (query.contains('student center') || query.contains('pkm')) {
      return landmarks['Student Center']!;
    }
    if (query.contains('mipa') || query.contains('fmipa')) {
      return landmarks['Ruang Kelas FMIPA']!;
    }
    if (query.contains('fasilkom') || query.contains('fti') || query.contains('informatika')) {
      return landmarks['Lab Komputer Fasilkom']!;
    }
    if (query.contains('kantin pusat')) {
      return landmarks['Kantin Pusat']!;
    }
    if (query.contains('ekonomi') || query.contains('feb')) {
      return landmarks['Parkiran Fakultas Ekonomi']!;
    }
    if (query.contains('parkiran rektorat') || query.contains('rektorat')) {
      return landmarks['Parkiran Rektorat']!;
    }

    // Fallback dengan jitter kecil agar marker tidak menumpuk di 1 pixel yang sama persis
    return _generateJitteredCenter(locationName + fallbackSeed);
  }

  /// Daftar nama gedung/area kampus resmi terstandarisasi di Universitas Andalas
  static List<String> get landmarkNames => landmarks.keys.toList();

  /// Mencari nama gedung terdekat dari koordinat posisi yang diberikan
  static String getNearestLandmark(LatLng position) {
    const distanceCalc = Distance();
    String closestName = 'Kawasan Kampus Unand';
    double minDistance = double.infinity;

    for (final entry in landmarks.entries) {
      final d = distanceCalc.as(LengthUnit.Meter, position, entry.value);
      if (d < minDistance) {
        minDistance = d;
        closestName = entry.key;
      }
    }

    if (minDistance <= 250) {
      return closestName;
    }
    return '$closestName (sekitar ${minDistance.round()}m)';
  }

  /// Detail lengkap gedung/area terdekat (nama, jarak dalam meter, dan koordinat acuan gedung)
  static ({String name, double distanceMeters, LatLng coordinates}) getNearestLandmarkDetails(
    LatLng position,
  ) {
    const distanceCalc = Distance();
    String closestName = 'Kawasan Kampus Unand';
    LatLng closestCoords = unandCenter;
    double minDistance = double.infinity;

    for (final entry in landmarks.entries) {
      final d = distanceCalc.as(LengthUnit.Meter, position, entry.value);
      if (d < minDistance) {
        minDistance = d;
        closestName = entry.key;
        closestCoords = entry.value;
      }
    }

    return (
      name: closestName,
      distanceMeters: minDistance,
      coordinates: closestCoords,
    );
  }

  /// Menghasilkan koordinat Unand center dengan pergeseran deterministik kecil
  static LatLng _generateJitteredCenter(String seed) {
    if (seed.isEmpty) return unandCenter;
    final hash = seed.hashCode;
    final latOffset = ((hash % 100) - 50) * 0.00004;
    final lngOffset = (((hash ~/ 100) % 100) - 50) * 0.00004;
    return LatLng(
      unandCenter.latitude + latOffset,
      unandCenter.longitude + lngOffset,
    );
  }
}
