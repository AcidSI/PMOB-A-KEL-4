import 'dart:typed_data';

import 'package:find_it/core/models/item.dart';

/// Isian form laporan yang belum terkirim (NFR-06: isian tidak hilang saat
/// koneksi putus atau pengguna keluar dari form).
///
/// Disimpan di memori selama aplikasi berjalan. Untuk bertahan setelah
/// aplikasi ditutup, ganti isi [ReportDraftStore] dengan penyimpanan lokal
/// (mis. `shared_preferences`/sqflite) tanpa mengubah form.
class ReportDraft {
  final bool isFound;
  final String name;
  final String description;
  final String location;
  final String? category;
  final String? category2;
  final String color;
  final String brand;
  final String secretDetail;
  final String keepingNote;

  /// Penemu memilih "Tidak ada ciri yang bisa dirahasiakan".
  final bool noSecretDetail;
  final ItemKeeping? keeping;
  final double? latitude;
  final double? longitude;
  final bool isLocationApproximate;
  final DateTime eventStart;
  final DateTime? eventEnd;

  /// Hanya foto galeri yang ikut disimpan. Foto kamera Found tidak disimpan
  /// karena harus segar (FR-R11: ≤ 30 menit).
  final List<Uint8List> galleryPhotos;
  final DateTime savedAt;

  const ReportDraft({
    required this.isFound,
    required this.name,
    required this.description,
    required this.location,
    required this.category,
    required this.category2,
    required this.color,
    required this.brand,
    required this.secretDetail,
    required this.keepingNote,
    this.noSecretDetail = false,
    required this.keeping,
    required this.latitude,
    required this.longitude,
    required this.isLocationApproximate,
    required this.eventStart,
    required this.eventEnd,
    required this.galleryPhotos,
    required this.savedAt,
  });

  bool get isMeaningful =>
      name.trim().isNotEmpty ||
      description.trim().isNotEmpty ||
      location.trim().isNotEmpty ||
      galleryPhotos.isNotEmpty;
}

class ReportDraftStore {
  ReportDraftStore({
    this.onSave,
    this.onClear,
  });

  final void Function(ReportDraft draft)? onSave;
  final void Function(bool isFound)? onClear;
  final Map<bool, ReportDraft> _drafts = {};

  void hydrate(Map<bool, ReportDraft> loaded) {
    _drafts
      ..clear()
      ..addAll(loaded);
  }

  ReportDraft? read({required bool isFound}) => _drafts[isFound];

  void save(ReportDraft draft) {
    if (!draft.isMeaningful) return;
    _drafts[draft.isFound] = draft;
    onSave?.call(draft);
  }

  void clear({required bool isFound}) {
    _drafts.remove(isFound);
    onClear?.call(isFound);
  }
}
