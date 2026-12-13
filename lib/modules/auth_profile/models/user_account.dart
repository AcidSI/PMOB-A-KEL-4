import 'dart:typed_data';

import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';

/// Data akun pengguna Find!t (tanpa kata sandi).
///
/// Profil (nama, WhatsApp, preferensi) disimpan di akun, bukan di sesi,
/// sehingga tidak hilang saat pengguna keluar lalu masuk lagi.
class UserAccount {
  const UserAccount({
    required this.email,
    required this.role,
    required this.fullName,
    required this.createdAt,
    this.campusId,
    this.whatsapp,
    this.emailVerified = false,
    this.matchAlertsEnabled = true,
    this.avatar,
  });

  /// Email kampus (huruf kecil). Tidak dapat diubah.
  final String email;

  /// NIM (mahasiswa, wajib) atau NIP (dosen/tendik, opsional → null).
  /// Tidak dapat diubah setelah mendaftar.
  final String? campusId;
  final AccountRole role;
  final String fullName;

  /// Bentuk baku `08xxxxxxxxxx`; null = tidak diisi.
  final String? whatsapp;
  final bool emailVerified;
  final bool matchAlertsEnabled;
  final DateTime createdAt;

  /// Foto profil (JPEG persegi 512 px). Null = pakai inisial.
  /// Di backend nyata ini menjadi URL (`users.avatar_url`).
  final Uint8List? avatar;

  /// ID pengguna di seluruh aplikasi. Formatnya dipertahankan
  /// (`user:<email>`) agar cocok dengan `ownerId` laporan yang sudah ada,
  /// apa pun identitas yang dipakai saat masuk (email, NIM, atau NIP).
  String get id => 'user:$email';

  UserAccount copyWith({
    String? fullName,
    String? whatsapp,
    bool clearWhatsapp = false,
    bool? emailVerified,
    bool? matchAlertsEnabled,
    Uint8List? avatar,
    bool clearAvatar = false,
  }) {
    return UserAccount(
      email: email,
      campusId: campusId,
      role: role,
      fullName: fullName ?? this.fullName,
      createdAt: createdAt,
      whatsapp: clearWhatsapp ? null : (whatsapp ?? this.whatsapp),
      emailVerified: emailVerified ?? this.emailVerified,
      matchAlertsEnabled: matchAlertsEnabled ?? this.matchAlertsEnabled,
      avatar: clearAvatar ? null : (avatar ?? this.avatar),
    );
  }
}

/// Isian form pendaftaran (sudah dinormalisasi oleh layar Daftar).
class RegistrationData {
  const RegistrationData({
    required this.fullName,
    required this.campusId,
    required this.email,
    required this.password,
    this.whatsapp,
  });

  final String fullName;

  /// Kosong = tidak diisi (hanya boleh untuk dosen/tendik).
  final String campusId;
  final String email;
  final String password;
  final String? whatsapp;
}
