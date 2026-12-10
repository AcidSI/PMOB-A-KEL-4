import 'package:flutter/material.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Filter tambahan Beranda (selain jenis dan kategori yang tampil di
/// halaman): lokasi kampus dan waktu kejadian.
class HomeFilters {
  /// Nama landmark dari [CampusLocations.landmarks]. Null = semua lokasi.
  final String? landmark;

  /// Laporan dengan waktu kejadian dalam N hari terakhir. Null = kapan saja.
  final int? withinDays;

  const HomeFilters({this.landmark, this.withinDays});

  /// Radius di sekitar landmark yang masih dianggap "di lokasi itu".
  static const double landmarkRadiusMeters = 300;

  static const Map<int, String> dayOptions = {
    1: '24 jam terakhir',
    7: '7 hari terakhir',
    30: '30 hari terakhir',
  };

  int get activeCount =>
      (landmark != null ? 1 : 0) + (withinDays != null ? 1 : 0);

  String? get dayLabel => withinDays == null ? null : dayOptions[withinDays];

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

  HomeFilters withoutLandmark() => HomeFilters(withinDays: withinDays);

  HomeFilters withoutDays() => HomeFilters(landmark: landmark);
}

/// Panel bawah untuk mengatur [HomeFilters]. Mengembalikan filter baru, atau
/// null bila ditutup tanpa menerapkan.
Future<HomeFilters?> showHomeFilterSheet(
  BuildContext context,
  HomeFilters current,
) {
  final landmarks = CampusLocations.landmarkNames..sort();
  var landmark = current.landmark;
  var withinDays = current.withinDays;

  return showModalBottomSheet<HomeFilters>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ReportColors.surface,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Filter laporan',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ReportColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Jenis dan kategori diatur langsung di daftar laporan.',
                style: TextStyle(fontSize: 12, color: ReportColors.muted),
              ),
              const SizedBox(height: 20),
              const Text(
                'Lokasi di kampus',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                key: const Key('home-filter-landmark'),
                initialValue: landmark,
                isExpanded: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.place_outlined),
                  helperText:
                      'Termasuk laporan dalam radius '
                      '${HomeFilters.landmarkRadiusMeters.round()} m.',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Semua lokasi'),
                  ),
                  for (final name in landmarks)
                    DropdownMenuItem<String?>(
                      value: name,
                      child: Text(name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setSheetState(() => landmark = value),
              ),
              const SizedBox(height: 20),
              const Text(
                'Waktu kejadian',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const Key('home-filter-days-all'),
                    label: const Text('Kapan saja'),
                    selected: withinDays == null,
                    onSelected: (_) => setSheetState(() => withinDays = null),
                  ),
                  for (final entry in HomeFilters.dayOptions.entries)
                    ChoiceChip(
                      key: Key('home-filter-days-${entry.key}'),
                      label: Text(entry.value),
                      selected: withinDays == entry.key,
                      onSelected: (_) =>
                          setSheetState(() => withinDays = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('home-filter-reset'),
                      onPressed: () =>
                          Navigator.pop(sheetContext, const HomeFilters()),
                      child: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('home-filter-apply'),
                      onPressed: () => Navigator.pop(
                        sheetContext,
                        HomeFilters(landmark: landmark, withinDays: withinDays),
                      ),
                      child: const Text('Terapkan'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
