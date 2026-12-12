import 'package:flutter/material.dart';

import 'package:find_it/modules/home_discovery/domain/home_feed.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

// HomeFilters kini ada di domain/home_feed.dart; diekspor ulang agar impor
// lama tetap berfungsi.
export 'package:find_it/modules/home_discovery/domain/home_feed.dart'
    show HomeFilters;

/// Panel bawah untuk mengatur [HomeFilters]. Mengembalikan filter baru, atau
/// null bila ditutup tanpa menerapkan.
Future<HomeFilters?> showHomeFilterSheet(
  BuildContext context,
  HomeFilters current,
) {
  // Salinan, agar daftar landmark asli tidak ikut terurut/berubah.
  final landmarks = [...CampusLocations.landmarkNames]..sort();
  var landmark = current.landmark;
  var withinDays = current.withinDays;
  var showResolved = current.showResolved;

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
          child: SingleChildScrollView(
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
              const SizedBox(height: 12),
              SwitchListTile(
                key: const Key('home-filter-resolved'),
                contentPadding: EdgeInsets.zero,
                value: showResolved,
                onChanged: (value) =>
                    setSheetState(() => showResolved = value),
                title: const Text(
                  'Tampilkan laporan yang sudah selesai',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Barang yang sudah kembali ke pemiliknya.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(height: 16),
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
                        HomeFilters(
                          landmark: landmark,
                          withinDays: withinDays,
                          showResolved: showResolved,
                        ),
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
    ),
  );
}
