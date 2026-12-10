import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/reporting/domain/camera_photo_status.dart';
import 'package:find_it/modules/reporting/domain/photo_exif.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/modules/reporting/models/report_category.dart';
import 'package:find_it/modules/reporting/models/report_photo_entry.dart';

/// Unit test aturan Modul 1 (Reporting). Semua yang diuji di sini adalah
/// fungsi murni, jadi berjalan tanpa emulator: `flutter test`.
void main() {
  final now = DateTime(2026, 12, 10, 14, 0);
  const owner = 'user:a@student.unand.ac.id';

  Item report({
    String id = 'r1',
    String name = 'Dompet',
    String category = 'Dompet & Kartu',
    bool isFound = false,
    ReportStatus status = ReportStatus.active,
    String? ownerId = owner,
    DateTime? createdAt,
    DateTime? expiresAt,
  }) => Item(
    id: id,
    nameItem: name,
    subtitle: '',
    description: '',
    location: 'Perpustakaan Pusat',
    isFound: isFound,
    category: category,
    ownerId: ownerId,
    status: status,
    createdAt: createdAt,
    expiresAt: expiresAt,
  );

  group('Teks publik (A5)', () {
    test('menolak nomor HP dalam berbagai format', () {
      for (final text in [
        'hubungi 081234567890',
        'WA +62 812-3456-7890',
        'kontak 6281234567890',
        '0812 3456 7890',
      ]) {
        expect(ReportRules.validatePublicText(text), isNotNull, reason: text);
      }
    });

    test('menolak alamat email', () {
      expect(
        ReportRules.validatePublicText('kirim ke sari@student.unand.ac.id'),
        isNotNull,
      );
    });

    test('menerima teks biasa', () {
      for (final text in [
        'Laptop ASUS ROG 2023',
        'Samsung Galaxy A54 casing transparan',
        'harga 0812 rb',
      ]) {
        expect(ReportRules.validatePublicText(text), isNull, reason: text);
      }
    });

    test('mengenali deretan angka panjang', () {
      expect(ReportRules.hasLongNumber('KTM 2011522019'), isTrue);
      expect(ReportRules.hasLongNumber('seri 12-34-56'), isTrue);
      expect(ReportRules.hasLongNumber('Galaxy A54 tahun 2023'), isFalse);
    });
  });

  group('Ciri rahasia (A4)', () {
    test('wajib minimal 5 karakter bila diwajibkan', () {
      expect(ReportRules.validateSecretDetail('', required: true), isNotNull);
      expect(
        ReportRules.validateSecretDetail('abcd', required: true),
        isNotNull,
      );
      expect(
        ReportRules.validateSecretDetail('stiker kucing', required: true),
        isNull,
      );
    });

    test('boleh kosong bila penemu memilih "tidak ada ciri"', () {
      expect(ReportRules.validateSecretDetail('', required: false), isNull);
    });

    test('tetap dibatasi panjang maksimal', () {
      final tooLong = 'a' * (ReportRules.maxSecretDetailLength + 1);
      expect(
        ReportRules.validateSecretDetail(tooLong, required: false),
        isNotNull,
      );
    });
  });

  group('Foto Ditemukan (FR-R11)', () {
    test('menolak foto tanpa waktu kamera', () {
      expect(ReportRules.validateFoundPhoto(takenAt: null, now: now), isNotNull);
    });

    test('menolak foto lebih dari 30 menit', () {
      expect(
        ReportRules.validateFoundPhoto(
          takenAt: now.subtract(const Duration(minutes: 31)),
          now: now,
        ),
        isNotNull,
      );
    });

    test('menolak foto lebih dari 500 m dari titik laporan', () {
      expect(
        ReportRules.validateFoundPhoto(
          takenAt: now.subtract(const Duration(minutes: 5)),
          now: now,
          photoLat: -0.9150,
          photoLng: 100.4600,
          reportLat: -0.9210, // ±670 m ke selatan
          reportLng: 100.4600,
        ),
        isNotNull,
      );
    });

    test('menerima foto baru di dekat titik laporan', () {
      expect(
        ReportRules.validateFoundPhoto(
          takenAt: now.subtract(const Duration(minutes: 5)),
          now: now,
          photoLat: -0.9150,
          photoLng: 100.4600,
          reportLat: -0.9152,
          reportLng: 100.4601,
        ),
        isNull,
      );
    });
  });

  group('Status foto kamera (A6)', () {
    ReportPhotoEntry camera(int minutesAgo) => ReportPhotoEntry(
      Uint8List(0),
      takenAt: now.subtract(Duration(minutes: minutesAgo)),
    );

    test('null bila belum ada foto kamera baru', () {
      expect(CameraPhotoStatus.describe([], now: now), isNull);
      expect(
        CameraPhotoStatus.describe([ReportPhotoEntry(Uint8List(0))], now: now),
        isNull,
      );
    });

    test('menampilkan sisa waktu', () {
      final status = CameraPhotoStatus.describe([camera(2)], now: now)!;
      expect(status.text, contains('sisa 28 menit'));
      expect(status.warning, isFalse);
    });

    test('peringatan saat sisa 5 menit atau kurang', () {
      final status = CameraPhotoStatus.describe([camera(27)], now: now)!;
      expect(status.warning, isTrue);
    });

    test('foto tertua yang menentukan sisa waktu', () {
      final status = CameraPhotoStatus.describe(
        [camera(1), camera(26)],
        now: now,
      )!;
      expect(status.warning, isTrue);
    });
  });

  group('Waktu & judul', () {
    test('waktu kejadian tidak boleh di masa depan', () {
      expect(
        ReportRules.validateEventTime(now.add(const Duration(hours: 1)), now),
        isNotNull,
      );
    });

    test('akhir rentang tidak boleh sebelum awal', () {
      expect(
        ReportRules.validateEventTime(
          now.subtract(const Duration(hours: 1)),
          now,
          end: now.subtract(const Duration(hours: 2)),
        ),
        isNotNull,
      );
    });

    test('judul kategori sensitif tidak boleh memuat nomor kartu', () {
      expect(
        ReportRules.validateSensitiveTitle('Dompet & Kartu', 'KTM 2011522019'),
        isNotNull,
      );
      expect(
        ReportRules.validateSensitiveTitle('Elektronik', 'HP 2011522019'),
        isNull,
      );
    });
  });

  group('Hak akses & kedaluwarsa', () {
    test('hanya pemilik yang dianggap pemilik', () {
      final item = report();
      expect(item.isOwnedBy(owner), isTrue);
      expect(item.isOwnedBy('user:b@student.unand.ac.id'), isFalse);
      expect(item.isOwnedBy(null), isFalse);
    });

    test('laporan dalam verifikasi tidak bisa dihapus atau ditutup', () {
      final item = report(status: ReportStatus.inVerification);
      expect(ReportRules.canDelete(item, owner), isFalse);
      expect(ReportRules.canClose(item, owner), isFalse);
      expect(ReportRules.canEdit(item, owner), isTrue);
    });

    test('pengingat muncul 7 hari sebelum kedaluwarsa', () {
      expect(
        ReportRules.needsExpiryReminder(
          report(expiresAt: now.add(const Duration(days: 5))),
          now,
        ),
        isTrue,
      );
      expect(
        ReportRules.needsExpiryReminder(
          report(expiresAt: now.add(const Duration(days: 10))),
          now,
        ),
        isFalse,
      );
    });

    test('laporan aktif yang lewat masa berlaku dianggap kedaluwarsa', () {
      expect(
        ReportRules.isPastExpiry(
          report(expiresAt: now.subtract(const Duration(minutes: 1))),
          now,
        ),
        isTrue,
      );
    });
  });

  group('Anti-spam & duplikat', () {
    test('batas laporan per 24 jam', () {
      final items = [
        for (var i = 0; i < ReportRules.maxReportsPerDay; i++)
          report(id: 'r$i', createdAt: now.subtract(Duration(hours: i))),
      ];
      expect(ReportRules.checkRateLimit(items, owner, now), isNotNull);
      expect(
        ReportRules.checkRateLimit(items.skip(1), owner, now),
        isNull,
      );
    });

    test('mendeteksi laporan duplikat dengan nama mirip', () {
      final items = [
        report(
          name: 'Dompet kulit coklat',
          createdAt: now.subtract(const Duration(hours: 2)),
        ),
      ];
      final duplicate = ReportRules.findPossibleDuplicate(
        items,
        userId: owner,
        isFound: false,
        category: 'Dompet & Kartu',
        name: 'dompet kulit coklat',
        now: now,
      );
      expect(duplicate, isNotNull);
    });
  });

  group('Saran kategori (B1)', () {
    test('mengenali barang umum', () {
      final cases = {
        'Dompet kulit coklat': 'Dompet & Kartu',
        'Tumbler hijau': 'Botol & Perlengkapan Makan',
        'Kunci motor Honda': 'Kunci & Kendaraan',
        "Al-Qur'an kecil": 'Perlengkapan Ibadah',
        'tas laptop': 'Tas & Ransel',
        'Earphone bluetooth': 'Elektronik',
      };
      cases.forEach((name, category) {
        expect(ReportCategories.suggestFor(name)?.name, category, reason: name);
      });
    });

    test('tidak menebak bila tidak ada kata yang dikenali', () {
      expect(ReportCategories.suggestFor('Payung lipat'), isNull);
    });
  });

  group('Waktu EXIF (C4)', () {
    /// JPEG minimal berisi segmen APP1 EXIF (big-endian) dengan satu tag
    /// DateTimeOriginal di Exif IFD.
    Uint8List jpegWithExif(String dateTime) {
      final tiff = BytesBuilder()
        ..add([0x4D, 0x4D, 0x00, 0x2A, 0, 0, 0, 8]) // "MM", 42, IFD0 @ 8
        // IFD0: 1 entri, ExifIFDPointer (0x8769) LONG → 26
        ..add([0, 1, 0x87, 0x69, 0, 4, 0, 0, 0, 1, 0, 0, 0, 26, 0, 0, 0, 0])
        // Exif IFD: 1 entri, DateTimeOriginal (0x9003) ASCII[20] @ 44
        ..add([0, 1, 0x90, 0x03, 0, 2, 0, 0, 0, 20, 0, 0, 0, 44, 0, 0, 0, 0])
        ..add([...dateTime.codeUnits, 0]);
      final app1 = [...'Exif'.codeUnits, 0, 0, ...tiff.toBytes()];
      final length = app1.length + 2;
      return Uint8List.fromList([
        0xFF, 0xD8, // SOI
        0xFF, 0xE1, length >> 8, length & 0xFF, ...app1,
        0xFF, 0xD9, // EOI
      ]);
    }

    test('membaca DateTimeOriginal', () {
      expect(
        PhotoExif.takenAt(jpegWithExif('2026:12:10 14:05:09')),
        DateTime(2026, 12, 10, 14, 5, 9),
      );
    });

    test('null untuk JPEG tanpa EXIF, bukan JPEG, atau data terpotong', () {
      expect(PhotoExif.takenAt(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9])),
          isNull);
      expect(PhotoExif.takenAt(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])),
          isNull);
      final cut = jpegWithExif('2026:12:10 14:05:09');
      expect(PhotoExif.takenAt(Uint8List.sublistView(cut, 0, 30)), isNull);
    });

    test('null untuk tanggal kosong dari kamera', () {
      expect(PhotoExif.parse('0000:00:00 00:00:00'), isNull);
    });
  });
}
