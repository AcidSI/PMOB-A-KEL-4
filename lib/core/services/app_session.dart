import 'dart:async';
import 'dart:typed_data';

import 'package:find_it/core/services/secure_session_storage.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';

/// Sesi pengguna yang sedang masuk (disimpan di memori).
///
/// Semua data profil dibaca dari [account]; modul lain cukup memakai
/// getter di bawah (userId, email, emailVerified, displayName)
/// seperti sebelumnya.
class AppSession {
  AppSession._();

  static UserAccount? _account;
  static String? _accessToken;
  static String? _refreshToken;

  static UserAccount? get account => _account;
  static String? get accessToken => _accessToken;
  static String? get refreshToken => _refreshToken;
  static bool get isSignedIn => _account != null;

  static String? get userId => _account?.id;
  static String? get email => _account?.email;
  static bool get emailVerified => _account?.emailVerified ?? false;

  /// NIM / NIP pengguna.
  static String? get campusId => _account?.campusId;
  static AccountRole? get role => _account?.role;

  /// Foto profil; null = tampilkan inisial.
  static Uint8List? get avatar => _account?.avatar;

  /// Preferensi notifikasi kecocokan barang (Modul 3).
  static bool get matchAlertsEnabled => _account?.matchAlertsEnabled ?? true;

  /// Mulai sesi setelah berhasil masuk dan simpan ke `flutter_secure_storage`.
  static void start(
    UserAccount account, {
    String? accessToken,
    String? refreshToken,
    bool persist = true,
  }) {
    _account = account;
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    if (persist) {
      unawaited(
        SecureSessionStorage.instance.saveSession(
          email: account.email,
          accessToken: accessToken,
          refreshToken: refreshToken,
        ),
      );
    }
  }

  /// Ganti data akun di sesi (setelah profil diperbarui).
  static void update(UserAccount account) {
    if (_account?.id == account.id) _account = account;
  }

  static void signOut() {
    _account = null;
    _accessToken = null;
    _refreshToken = null;
    unawaited(SecureSessionStorage.instance.clearSession());
  }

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
