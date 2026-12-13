import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';
import 'package:find_it/core/data/lost_item_database.dart';
import 'package:find_it/core/models/item.dart';

class ReportSubmitException implements Exception {
  final String message;
  const ReportSubmitException(this.message);
  @override
  String toString() => message;
}

enum ReportLifecycleAction { created, updated, deleted, closed, extended, restored }

class ItemRepository {
  ItemRepository({
    List<Item>? items,
    this.fetchDelay = const Duration(seconds: 2),
    this.submitDelay = const Duration(milliseconds: 650),
    DateTime Function()? clock,
    this.onItemPersisted,
    this.onReportLifecycle,
  }) : items = items ?? [..._defaultItems],
       _clock = clock ?? DateTime.now;

  static final List<Item> _defaultItems = [
    for (final lostItem in LostItemDatabase.items)
      Item(
        id: lostItem.id,
        nameItem: lostItem.namaBarang,
        subtitle: 'Hilang di ${lostItem.lokasi}',
        description: lostItem.deskripsi,
        location: lostItem.lokasi,
        isFound: false,
        category: _categoryFor(lostItem.iconCategory),
        ownerId: 'reporter:${lostItem.id}',
        eventDate: _dateFor(lostItem.tanggalHilang),
        color: lostItem.warna,
        brand: lostItem.merek,
        reporter: lostItem.pelapor,
        iconCategory: lostItem.iconCategory,
        assetPath: lostItem.iconCategory == 'wallet'
            ? 'assets/images/dompet.jpg'
            : null,
        latitude: CampusLocations.getCoordinates(
          lostItem.lokasi,
          fallbackSeed: lostItem.id,
        ).latitude,
        longitude: CampusLocations.getCoordinates(
          lostItem.lokasi,
          fallbackSeed: lostItem.id,
        ).longitude,
      ),
    Item(
      id: 'found-earphone-demo',
      nameItem: 'Earphone Bluetooth',
      subtitle: 'Ditemukan di dekat Masjid Unand',
      description:
          'Earphone Bluetooth dalam casing biru muda ditemukan di area '
          'Masjid Ilmi Universitas Andalas.',
      location: 'Masjid Ilmi Unand',
      isFound: true,
      category: 'Elektronik',
      eventDate: DateTime(2026, 10, 9, 10),
      reporter: 'Pemilik laporan',
      ownerId: 'user:2311512001_rani@student.unand.ac.id',
      latitude: -0.91748,
      longitude: 100.45739,
    ),
    Item(
      id: 'sample-tumbler',
      nameItem: 'Tumbler Hijau',
      subtitle: 'Hilang di sekitar perpustakaan',
      description:
          'Tumbler berwarna hijau tertinggal di sekitar Perpustakaan '
          'Universitas Andalas.',
      location: 'Perpustakaan',
      isFound: false,
      category: 'Botol & Perlengkapan Makan',
      color: 'Hijau',
      brand: 'smätt',
      reporter: 'Pelapor',
      ownerId: 'reporter:sample-tumbler',
      assetPath: 'assets/images/tumbler.jpg',
      latitude: -0.91335,
      longitude: 100.46042,
    ),
    Item(
      id: 'found-laptop-demo',
      nameItem: 'Laptop ASUS',
      subtitle: 'Ditemukan di Perpustakaan Pusat',
      description: 'Laptop warna silver ditemukan di area baca perpustakaan.',
      location: 'Perpustakaan Pusat',
      isFound: true,
      category: 'Elektronik',
      eventDate: DateTime(2026, 10, 10, 14),
      color: 'Silver',
      brand: 'ASUS',
      reporter: 'Pemilik laporan',
      ownerId: 'user:2311512001_rani@student.unand.ac.id',
      verificationDetails: const ['Ada stiker kecil di dekat engsel kiri.'],
      latitude: -0.91331,
      longitude: 100.46038,
    ),
    Item(
      id: 'found-wallet-demo',
      nameItem: 'Dompet kulit',
      subtitle: 'Ditemukan di Kantin Fakultas Teknik',
      description: 'Dompet kulit coklat ditemukan di meja kantin.',
      location: 'Kantin Fakultas Teknik',
      isFound: true,
      category: 'Dompet & Kartu',
      eventDate: DateTime(2026, 10, 11, 12),
      color: 'Coklat',
      brand: 'Fossil',
      reporter: 'Pemilik laporan',
      ownerId: 'user:2311512001_rani@student.unand.ac.id',
      verificationDetails: const [
        'Di dalamnya ada gantungan kunci berbentuk daun.',
      ],
      assetPath: 'assets/images/dompet.jpg',
      latitude: -0.91334,
      longitude: 100.46440,
    ),
    Item(
      id: 'found-001',
      nameItem: 'KTM Mahasiswa Unand',
      subtitle: 'Ditemukan di Perpustakaan Pusat',
      description:
          'Ditemukan Kartu Tanda Mahasiswa atas nama Rian Pratama jurusan Sistem Informasi di meja baca lantai 2.',
      location: 'Perpustakaan Pusat',
      isFound: true,
      category: 'Dompet & Kartu',
      eventDate: DateTime(2026, 10, 14, 11, 30),
      reporter: 'Petugas Perpus',
      ownerId: 'user:petugas@fti.unand.ac.id',
      iconCategory: 'book',
      latitude: -0.91333,
      longitude: 100.46040,
    ),
    Item(
      id: 'found-002',
      nameItem: 'Kunci Motor Honda',
      subtitle: 'Ditemukan di Parkiran Fakultas Ekonomi',
      description:
          'Kunci motor Honda dengan gantungan tali hitam ditemukan di dekat pos satpam parkiran FE.',
      location: 'Parkiran Fakultas Ekonomi',
      isFound: true,
      category: 'Kunci & Kendaraan',
      eventDate: DateTime(2026, 10, 15, 14, 15),
      reporter: 'Satpam FE',
      ownerId: 'user:satpam@fti.unand.ac.id',
      iconCategory: 'key',
      latitude: -0.91396,
      longitude: 100.45787,
    ),
    Item(
      id: 'found-003',
      nameItem: 'Botol Minum Tupperware',
      subtitle: 'Ditemukan di Ruang Kelas GKB 1',
      description:
          'Botol minum Tupperware warna biru toska tertinggal di bawah kursi baris depan.',
      location: 'Ruang Kelas GKB 1',
      isFound: true,
      category: 'Botol & Perlengkapan Makan',
      eventDate: DateTime(2026, 10, 16, 10, 00),
      reporter: 'Cleaning Service',
      ownerId: 'user:cleaning@fti.unand.ac.id',
      iconCategory: 'tumbler',
      latitude: -0.91376,
      longitude: 100.45958,
    ),
  ];

  final List<Item> items;
  final Duration fetchDelay;
  final Duration submitDelay;
  final DateTime Function() _clock;
  void Function(Item item)? onItemPersisted;
  void Function(Item item, ReportLifecycleAction action)? onReportLifecycle;

  void hydrateItems(Iterable<Item> persisted) {
    for (final saved in persisted) {
      final index = items.indexWhere((existing) => existing.id == saved.id);
      if (index != -1) {
        items[index] = saved;
      } else {
        items.insert(0, saved);
      }
    }
  }

  bool simulateSubmitFailure = false;

  static String _categoryFor(String iconCategory) {
    return switch (iconCategory) {
      'laptop' ||
      'phone' ||
      'battery' ||
      'earphone' ||
      'storage' ||
      'charger' ||
      'tablet' =>
        'Elektronik',
      'wallet' => 'Dompet & Kartu',
      'bag' => 'Tas & Ransel',
      'key' || 'bicycle' => 'Kunci & Kendaraan',
      'book' => 'Dokumen & Perlengkapan Kuliah',
      'jacket' || 'glasses' || 'watch' => 'Pakaian & Aksesori',
      'bottle' || 'tumbler' => 'Botol & Perlengkapan Makan',
      _ => 'Lainnya',
    };
  }

  static DateTime? _dateFor(String label) {
    final parts = label.split(' ');
    if (parts.length != 3) return null;
    const months = {
      'Januari': 1,
      'Februari': 2,
      'Maret': 3,
      'April': 4,
      'Mei': 5,
      'Juni': 6,
      'Juli': 7,
      'Agustus': 8,
      'September': 9,
      'Oktober': 10,
      'November': 11,
      'Desember': 12,
    };
    final day = int.tryParse(parts[0]);
    final month = months[parts[1]];
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null) return null;
    return DateTime(year, month, day);
  }

  Future<List<Item>> fetchItems({
    bool simulateError = false,
    String? viewerId,
  }) async {
    if (simulateError) {
      await Future.delayed(fetchDelay);
      throw Exception('Gagal memuat data. Periksa koneksi internet.');
    }
    if (ApiClient.instance.isConfigured) {
      try {
        final remote = await ApiClient.instance.fetchReports();
        hydrateItems(remote);
        for (final item in remote) {
          onItemPersisted?.call(item);
        }
        return visibleItemsFor(viewerId);
      } catch (e) {
        debugPrint('ItemRepository.fetchItems remote fallback: $e');
      }
    }
    await Future.delayed(fetchDelay);
    return visibleItemsFor(viewerId);
  }

  List<Item> visibleItemsFor(String? viewerId) {
    refreshExpiry();
    return items
        .where(
          (item) =>
              item.status != ReportStatus.removed &&
              (item.status != ReportStatus.expired ||
                  item.isOwnedBy(viewerId)),
        )
        .toList();
  }

  List<Item> ownedBy(String? userId) {
    refreshExpiry();
    final owned = items
        .where(
          (item) =>
              item.isOwnedBy(userId) && item.status != ReportStatus.removed,
        )
        .toList();
    owned.sort((a, b) {
      final ta = a.createdAt ?? a.eventDate ?? DateTime(2000);
      final tb = b.createdAt ?? b.eventDate ?? DateTime(2000);
      return tb.compareTo(ta);
    });
    return owned;
  }

  Item? findById(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  int _indexOf(String id) {
    final index = items.indexWhere((entry) => entry.id == id);
    if (index == -1) throw StateError('Laporan tidak ditemukan.');
    return index;
  }

  Future<Item> submit(Item item) async {
    if (simulateSubmitFailure) {
      await Future<void>.delayed(submitDelay);
      simulateSubmitFailure = false;
      throw const ReportSubmitException(
        'Koneksi terputus saat mengirim laporan. Periksa internet lalu coba '
        'lagi. Isian Anda sudah disimpan sebagai draf.',
      );
    }
    if (ApiClient.instance.isConfigured) {
      try {
        final created = await ApiClient.instance.createReport(item);
        items.removeWhere((existing) => existing.id == created.id);
        items.insert(0, created);
        changes.value++;
        onItemPersisted?.call(created);
        onReportLifecycle?.call(created, ReportLifecycleAction.created);
        return created;
      } on ApiException catch (e) {
        throw ReportSubmitException(e.message);
      } catch (_) {
        throw const ReportSubmitException(
          'Gagal mengirim laporan ke server backend. Pastikan Cloudflare '
          'Tunnel aktif lalu coba lagi.',
        );
      }
    }
    await Future<void>.delayed(submitDelay);
    return add(item);
  }

  Item add(Item item) {
    final now = _clock();
    final limit = ReportRules.checkRateLimit(items, item.ownerId, now);
    if (limit != null) throw StateError(limit);
    if (items.any((existing) => existing.id == item.id)) {
      throw StateError('Laporan dengan ID yang sama sudah tersedia.');
    }
    final stored = item.copyWith(
      status: ReportStatus.active,
      createdAt: now,
      updatedAt: now,
      expiresAt: ReportRules.expiryFrom(now, isFound: item.isFound),
    );
    items.insert(0, stored);
    onItemPersisted?.call(stored);
    onReportLifecycle?.call(stored, ReportLifecycleAction.created);
    return stored;
  }

  Future<Item> saveEdit(Item edited) async {
    if (simulateSubmitFailure) {
      await Future<void>.delayed(submitDelay);
      simulateSubmitFailure = false;
      throw const ReportSubmitException(
        'Koneksi terputus saat menyimpan perubahan. Coba lagi.',
      );
    }
    if (ApiClient.instance.isConfigured) {
      try {
        final remote = await ApiClient.instance.updateReport(edited);
        final index = items.indexWhere((entry) => entry.id == remote.id);
        if (index != -1) {
          items[index] = remote;
        } else {
          items.insert(0, remote);
        }
        changes.value++;
        onItemPersisted?.call(remote);
        onReportLifecycle?.call(remote, ReportLifecycleAction.updated);
        return remote;
      } on ApiException catch (e) {
        throw ReportSubmitException(e.message);
      } catch (_) {
        throw const ReportSubmitException(
          'Gagal memperbarui laporan di server backend. Coba lagi.',
        );
      }
    }
    await Future<void>.delayed(submitDelay);
    return update(edited);
  }

  Item update(Item edited) {
    final index = _indexOf(edited.id);
    final current = items[index];
    if (current.status != ReportStatus.active &&
        current.status != ReportStatus.inVerification) {
      throw StateError('Laporan dengan status ini tidak dapat diubah.');
    }
    if (!ReportRules.canEditCoreFields(current) &&
        (current.category != edited.category ||
            current.location != edited.location ||
            current.latitude != edited.latitude ||
            current.verificationDetails.join() !=
                edited.verificationDetails.join())) {
      throw StateError(
        'Kategori, lokasi, dan detail pembeda dikunci selama verifikasi klaim.',
      );
    }
    final now = _clock();
    final changed = ReportRules.changedFields(current, edited);
    final stored = edited.copyWith(
      status: current.status,
      updatedAt: now,
      editHistory: changed.isEmpty
          ? current.editHistory
          : [...current.editHistory, ReportEdit(at: now, fields: changed)],
    );
    items[index] = stored;
    onItemPersisted?.call(stored);
    onReportLifecycle?.call(stored, ReportLifecycleAction.updated);
    return stored;
  }

  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  Item restore(
    String id, {
    required String? userId,
    required ReportStatus previousStatus,
  }) {
    final index = _indexOf(id);
    final current = items[index];
    if (!current.isOwnedBy(userId)) {
      throw StateError('Hanya pemilik laporan yang dapat memulihkan.');
    }
    if (current.status != ReportStatus.removed) return current;
    final restored = current.copyWith(
      status: previousStatus,
      updatedAt: _clock(),
    );
    items[index] = restored;
    changes.value++;
    onItemPersisted?.call(restored);
    onReportLifecycle?.call(restored, ReportLifecycleAction.restored);
    return restored;
  }

  void softDelete(String id, {required String? userId}) {
    final index = _indexOf(id);
    final current = items[index];
    if (!current.isOwnedBy(userId)) {
      throw StateError('Hanya pemilik laporan yang dapat menghapus.');
    }
    if (!ReportRules.canDelete(current, userId)) {
      throw StateError(
        'Laporan tidak dapat dihapus karena sedang dalam verifikasi klaim.',
      );
    }
    final deleted = current.copyWith(
      status: ReportStatus.removed,
      updatedAt: _clock(),
    );
    items[index] = deleted;
    onItemPersisted?.call(deleted);
    onReportLifecycle?.call(deleted, ReportLifecycleAction.deleted);
    if (ApiClient.instance.isConfigured) {
      unawaited(
        ApiClient.instance.deleteReport(id).catchError((Object e) {
          debugPrint('ItemRepository.softDelete remote failed: $e');
        }),
      );
    }
  }

  Item close(String id, {required String? userId, required String reason}) {
    final index = _indexOf(id);
    final current = items[index];
    if (!ReportRules.canClose(current, userId)) {
      throw StateError('Laporan ini tidak dapat ditutup saat ini.');
    }
    final closed = current.copyWith(
      status: ReportStatus.resolved,
      closedReason: reason,
      updatedAt: _clock(),
    );
    items[index] = closed;
    onItemPersisted?.call(closed);
    onReportLifecycle?.call(closed, ReportLifecycleAction.closed);
    return closed;
  }

  Item extend(String id, {required String? userId}) {
    final index = _indexOf(id);
    final current = items[index];
    if (!ReportRules.canExtend(current, userId)) {
      throw StateError('Laporan ini tidak dapat diperpanjang.');
    }
    final now = _clock();
    final extended = current.copyWith(
      status: ReportStatus.active,
      expiresAt: ReportRules.expiryFrom(now, isFound: current.isFound),
      updatedAt: now,
    );
    items[index] = extended;
    onItemPersisted?.call(extended);
    onReportLifecycle?.call(extended, ReportLifecycleAction.extended);
    return extended;
  }

  void refreshExpiry() {
    final now = _clock();
    for (var i = 0; i < items.length; i++) {
      if (ReportRules.isPastExpiry(items[i], now)) {
        items[i] = items[i].copyWith(status: ReportStatus.expired);
      }
    }
  }
}
