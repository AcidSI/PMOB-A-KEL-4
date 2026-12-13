import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/home_discovery/utils/report_search.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';

/// Aturan daftar "Laporan terbaru" di Beranda, sebagai fungsi murni (tanpa
/// Flutter) agar mudah diuji.

/// Filter jenis laporan (saklar Semua / Hilang / Ditemukan).
enum ReportTypeFilter {
  all('Semua'),
  lost('Hilang'),
  found('Ditemukan');

  const ReportTypeFilter(this.label);
  final String label;

  bool matches(Item item) => switch (this) {
    ReportTypeFilter.all => true,
    ReportTypeFilter.lost => !item.isFound,
    ReportTypeFilter.found => item.isFound,
  };
}

/// Filter dari panel filter (ikon di kotak pencarian): lokasi kampus,
/// waktu kejadian, dan apakah laporan yang sudah selesai ikut tampil.
class HomeFilters {
  /// Nama landmark dari [CampusLocations.landmarks]. Null = semua lokasi.
  final String? landmark;

  /// Laporan dengan waktu kejadian dalam N hari terakhir. Null = kapan saja.
  final int? withinDays;

  /// True = laporan berstatus selesai (barang sudah kembali) ikut tampil.
  final bool showResolved;

  const HomeFilters({
    this.landmark,
    this.withinDays,
    this.showResolved = false,
  });

  /// Radius di sekitar landmark yang masih dianggap "di lokasi itu".
  static const double landmarkRadiusMeters = 300;

  static const Map<int, String> dayOptions = {
    1: '24 jam terakhir',
    7: '7 hari terakhir',
    30: '30 hari terakhir',
  };

  int get activeCount =>
      (landmark != null ? 1 : 0) +
      (withinDays != null ? 1 : 0) +
      (showResolved ? 1 : 0);

  String? get dayLabel => withinDays == null ? null : dayOptions[withinDays];

  /// Cocok lokasi & waktu (status diatur oleh [HomeFeed]).
  bool matches(Item item, DateTime now) {
    final place = landmark;
    if (place != null && !_isNear(item, place)) return false;
    final days = withinDays;
    if (days != null) {
      final time = item.eventDate ?? item.createdAt;
      if (time == null || now.difference(time) > Duration(days: days)) {
        return false;
      }
    }
    return true;
  }

  /// Dekat landmark berdasarkan titik peta, atau namanya disebut di lokasi.
  static bool _isNear(Item item, String place) {
    if (item.location.toLowerCase().contains(place.toLowerCase())) return true;
    final point = CampusLocations.landmarks[place];
    final lat = item.latitude;
    final lng = item.longitude;
    if (point == null || lat == null || lng == null) return false;
    return ReportRules.haversineMeters(
          lat,
          lng,
          point.latitude,
          point.longitude,
        ) <=
        landmarkRadiusMeters;
  }

  HomeFilters copyWith({
    String? landmark,
    bool clearLandmark = false,
    int? withinDays,
    bool clearDays = false,
    bool? showResolved,
  }) => HomeFilters(
    landmark: clearLandmark ? null : (landmark ?? this.landmark),
    withinDays: clearDays ? null : (withinDays ?? this.withinDays),
    showResolved: showResolved ?? this.showResolved,
  );

  HomeFilters withoutLandmark() => copyWith(clearLandmark: true);
  HomeFilters withoutDays() => copyWith(clearDays: true);
  HomeFilters withoutResolved() => copyWith(showResolved: false);
}

/// Semua kriteria daftar Beranda dalam satu objek.
class HomeFeedQuery {
  const HomeFeedQuery({
    this.text = '',
    this.type = ReportTypeFilter.all,
    this.category,
    this.filters = const HomeFilters(),
  });

  final String text;
  final ReportTypeFilter type;

  /// Nama kategori; null = semua.
  final String? category;
  final HomeFilters filters;

  List<String> get words => ReportSearch.words(text);

  bool get hasKeywords => words.isNotEmpty;

  /// Ada kriteria apa pun selain bawaan.
  bool get isActive =>
      hasKeywords ||
      type != ReportTypeFilter.all ||
      category != null ||
      filters.activeCount > 0;
}

class HomeFeed {
  HomeFeed._();

  /// Laporan yang layak tampil di daftar publik Beranda.
  ///
  /// - Dihapus: tidak pernah tampil (sudah disaring repository).
  /// - Kedaluwarsa: tidak tampil di daftar; pemiliknya melihatnya di kartu
  ///   "Laporan saya" untuk diperpanjang.
  /// - Selesai: disembunyikan kecuali [HomeFilters.showResolved].
  /// - Aktif & dalam verifikasi: tampil.
  static bool isListed(Item item, HomeFilters filters) => switch (item.status) {
    ReportStatus.active || ReportStatus.inVerification => true,
    ReportStatus.resolved => filters.showResolved,
    ReportStatus.expired || ReportStatus.removed => false,
  };

  /// Waktu untuk urutan "terbaru": waktu dilaporkan, lalu waktu kejadian.
  static DateTime sortTime(Item item) =>
      item.createdAt ?? item.eventDate ?? DateTime(2000);

  /// Daftar akhir: disaring lalu diurutkan.
  ///
  /// Tanpa kata kunci: terbaru dulu. Dengan kata kunci: paling cocok dulu,
  /// bila skor sama tetap terbaru dulu.
  static List<Item> build(
    Iterable<Item> items,
    HomeFeedQuery query,
    DateTime now,
  ) {
    final words = query.words;
    final results = <(Item, double)>[];
    for (final item in items) {
      if (!isListed(item, query.filters) ||
          !query.type.matches(item) ||
          !_matchesCategory(item, query.category) ||
          !query.filters.matches(item, now)) {
        continue;
      }
      final score = ReportSearch.score(item, words);
      if (score != null) results.add((item, score));
    }
    results.sort((a, b) {
      if (words.isNotEmpty) {
        final byScore = b.$2.compareTo(a.$2);
        if (byScore != 0) return byScore;
      }
      return sortTime(b.$1).compareTo(sortTime(a.$1));
    });
    return [for (final result in results) result.$1];
  }

  static bool _matchesCategory(Item item, String? category) =>
      category == null ||
      item.category == category ||
      item.category2 == category;

  /// Laporan milik pengguna untuk kartu "Laporan saya", yang perlu
  /// perhatian lebih dulu: kedaluwarsa → segera berakhir → diverifikasi →
  /// aktif. Laporan selesai/dihapus tidak ikut.
  static List<Item> myHighlights(Iterable<Item> owned, DateTime now) {
    int priority(Item item) {
      if (item.status == ReportStatus.expired) return 0;
      if (ReportRules.needsExpiryReminder(item, now)) return 1;
      if (item.status == ReportStatus.inVerification) return 2;
      return 3;
    }

    final mine = owned
        .where(
          (item) =>
              item.status == ReportStatus.active ||
              item.status == ReportStatus.inVerification ||
              item.status == ReportStatus.expired,
        )
        .toList();
    mine.sort((a, b) {
      final byPriority = priority(a).compareTo(priority(b));
      return byPriority != 0
          ? byPriority
          : sortTime(b).compareTo(sortTime(a));
    });
    return mine;
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  /// "Baru saja", "5 menit lalu", "3 jam lalu", "Kemarin", "4 hari lalu",
  /// lalu tanggal ("12 Des", atau "12 Des 2025" bila beda tahun).
  static String relativeTime(DateTime? time, DateTime now) {
    if (time == null) return '';
    final diff = now.difference(time);
    if (diff.isNegative || diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(time.year, time.month, time.day);
    final days = today.difference(day).inDays;
    if (days == 1) return 'Kemarin';
    if (days < 7) return '$days hari lalu';
    final label = '${time.day} ${_months[time.month - 1]}';
    return time.year == now.year ? label : '$label ${time.year}';
  }

  /// Sapaan menurut jam (WIB setempat).
  static String greeting(DateTime now) {
    final hour = now.hour;
    if (hour < 4) return 'Selamat malam,';
    if (hour < 11) return 'Selamat pagi,';
    if (hour < 15) return 'Selamat siang,';
    if (hour < 18) return 'Selamat sore,';
    return 'Selamat malam,';
  }
}
