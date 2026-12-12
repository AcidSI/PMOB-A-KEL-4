import 'dart:typed_data';

import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';

/// Sesi pengguna yang sedang masuk (disimpan di memori).
///
/// Semua data profil dibaca dari [account]; modul lain cukup memakai
/// getter di bawah (userId, email, emailVerified, whatsapp, displayName)
/// seperti sebelumnya.
class AppSession {
  AppSession._();

  static UserAccount? _account;

  static UserAccount? get account => _account;
  static bool get isSignedIn => _account != null;

  static String? get userId => _account?.id;
  static String? get email => _account?.email;
  static bool get emailVerified => _account?.emailVerified ?? false;

  /// NIM / NIP pengguna.
  static String? get campusId => _account?.campusId;
  static AccountRole? get role => _account?.role;

  /// Nomor WhatsApp opsional (`08xxxxxxxxxx`); hanya dibagikan setelah
  /// klaim disetujui.
  static String? get whatsapp => _account?.whatsapp;

  /// Foto profil; null = tampilkan inisial.
  static Uint8List? get avatar => _account?.avatar;

  /// Preferensi notifikasi kecocokan barang (Modul 3).
  static bool get matchAlertsEnabled => _account?.matchAlertsEnabled ?? true;

  /// Mulai sesi setelah berhasil masuk.
  static void start(UserAccount account) => _account = account;

  /// Ganti data akun di sesi (setelah profil diperbarui).
  static void update(UserAccount account) {
    if (_account?.id == account.id) _account = account;
  }

  static void signOut() => _account = null;

  /// Kompatibilitas lama (mis. di widget test): masuk tanpa kata sandi.
  @Deprecated('Gunakan AuthRepository.signIn lalu AppSession.start')
  static void signIn(String identity) {
    final email = AuthRules.normalizeEmail(identity);
    final role = AuthRules.roleOfEmail(email) ?? AccountRole.student;
    _account = UserAccount(
      email: email,
      role: role,
      fullName: '',
      emailVerified: email.endsWith('@${AuthRules.studentDomain}'),
      createdAt: DateTime.now(),
    );
  }

  /// Nama lengkap (Profil). Bila kosong, nama depan dari email.
  static String get displayName {
    final name = _account?.fullName.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = email;
    if (mail == null) return 'Sivitas Unand';
    return AuthRules.firstNameOf(email: mail);
  }

  /// Nama depan untuk sapaan di Beranda.
  /// Mahasiswa: dari email `NIM_namadepan@student.unand.ac.id` → "Namadepan".
  /// Dosen/tendik: kata pertama nama lengkap tanpa gelar.
  static String get firstName {
    final account = _account;
    if (account == null) return 'Sivitas';
    return AuthRules.firstNameOf(
      email: account.email,
      fullName: account.fullName,
    );
  }

  /// Dua huruf awal nama tampilan untuk avatar (abaikan gelar & tanda baca).
  static String get initials {
    final words = displayName
        .split(RegExp(r'[\s,]+'))
        .map((w) => w.replaceAll(RegExp(r'[^A-Za-zÀ-ÖØ-öø-ÿ0-9]'), ''))
        .where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w[0]).join().toUpperCase();
  }
}
