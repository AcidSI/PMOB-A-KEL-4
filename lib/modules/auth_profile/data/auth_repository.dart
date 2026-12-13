import 'dart:typed_data';

import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';

/// Kode kesalahan autentikasi, agar layar bisa menaruh pesan di field
/// yang tepat.
enum AuthErrorCode {
  invalidInput,
  emailTaken,
  campusIdTaken,
  invalidCredentials,
  locked,
  wrongPassword,
  cooldown,
  notFound,
}

class AuthException implements Exception {
  const AuthException(this.code, this.message, {this.field, this.retryAfter});

  final AuthErrorCode code;
  final String message;

  /// Nama field yang bermasalah: `email`, `campusId`, `password`,
  /// `currentPassword`, `name`. Null = pesan umum.
  final String? field;

  /// Untuk [AuthErrorCode.locked] dan [AuthErrorCode.cooldown].
  final Duration? retryAfter;

  @override
  String toString() => 'AuthException($code): $message';
}

/// Penyimpanan akun & proses autentikasi.
///
/// SAAT INI TIRUAN DI MEMORI (hilang saat aplikasi ditutup) untuk
/// prototipe. Saat backend (mis. Firebase Auth / REST) siap, buat kelas
/// lain dengan method yang sama; layar tidak perlu diubah.
/// Catatan keamanan: kata sandi di sini disimpan apa adanya HANYA karena
/// tiruan. Di server wajib di-hash (bcrypt/argon2) dan semua aturan di
/// [AuthRules] dijalankan ulang.
class AuthRepository {
  AuthRepository({this.latency = const Duration(milliseconds: 700)});

  /// Repositori berisi akun contoh yang cocok dengan data laporan contoh.
  factory AuthRepository.seeded({
    Duration latency = const Duration(milliseconds: 700),
  }) {
    final repo = AuthRepository(latency: latency);
    final created = DateTime(2026, 8, 1);
    void seed(UserAccount account, String password) {
      repo._accounts[account.email] = account;
      repo._passwords[account.email] = password;
    }

    seed(
      UserAccount(
        email: demoEmail,
        campusId: demoCampusId,
        role: AccountRole.student,
        fullName: 'Budi Santoso',
        emailVerified: true,
        createdAt: created,
      ),
      demoPassword,
    );
    seed(
      UserAccount(
        email: founderEmail,
        campusId: '2311512001',
        role: AccountRole.student,
        fullName: 'Rani Putri',
        emailVerified: true,
        createdAt: created,
      ),
      demoPassword,
    );
    seed(
      UserAccount(
        email: 'petugas@fti.unand.ac.id',
        campusId: '198703152015041002',
        role: AccountRole.staff,
        fullName: 'Petugas Find!t',
        emailVerified: true,
        createdAt: created,
      ),
      demoPassword,
    );
    return repo;
  }

  /// Akun demo untuk pengujian manual (hanya ditawarkan di mode debug).
  static const demoEmail = '2411522019_budi@student.unand.ac.id';

  /// Pemilik laporan contoh di `ItemRepository`.
  static const founderEmail = '2311512001_rani@student.unand.ac.id';
  static const demoCampusId = '2411522019';
  static const demoPassword = 'Findit2026';

  final Duration latency;
  void Function(UserAccount account, String password)? onAccountPersisted;

  final Map<String, UserAccount> _accounts = {}; // kunci: email
  final Map<String, String> _passwords = {}; // kunci: email
  final Map<String, int> _failedAttempts = {};
  final Map<String, DateTime> _lockedUntil = {};
  final Map<String, DateTime> _lastEmailSent = {};

  /// Memuat akun yang tersimpan di SQLite lokal ke dalam repositori.
  void hydrateAccounts(
    Iterable<({UserAccount account, String password})> records,
  ) {
    for (final record in records) {
      _accounts[record.account.email] = record.account;
      _passwords[record.account.email] = record.password;
    }
  }

  UserAccount? accountByEmail(String email) =>
      _accounts[AuthRules.normalizeEmail(email)];

  void _persistAccount(UserAccount account) {
    final password = _passwords[account.email];
    if (password != null) {
      onAccountPersisted?.call(account, password);
    }
  }

  Future<void> _delay() =>
      latency == Duration.zero ? Future.value() : Future.delayed(latency);

  UserAccount? _findByIdentity(String identity) {
    final key = AuthRules.normalizeIdentity(identity);
    if (key.contains('@')) return _accounts[key];
    for (final account in _accounts.values) {
      if (account.campusId == key) return account;
    }
    return null;
  }

  UserAccount _requireById(String userId) {
    for (final account in _accounts.values) {
      if (account.id == userId) return account;
    }
    throw const AuthException(AuthErrorCode.notFound, 'Akun tidak ditemukan.');
  }

  UserAccount? accountById(String userId) {
    for (final account in _accounts.values) {
      if (account.id == userId) return account;
    }
    return null;
  }

  // ------------------------------------------------------------ Daftar

  Future<UserAccount> register(RegistrationData data, {DateTime? now}) async {
    await _delay();
    final email = AuthRules.normalizeEmail(data.email);
    final name = AuthRules.normalizeName(data.fullName);
    final campusIdInput = data.campusId.trim();
    final role = AuthRules.roleOfEmail(email);

    // Validasi ulang di "server".
    final error =
        AuthRules.validateCampusEmail(email) ??
        AuthRules.validateFullName(name) ??
        AuthRules.validateCampusId(campusIdInput, role: role, email: email) ??
        AuthRules.validateNewPassword(
          data.password,
          email: email,
          campusId: campusIdInput,
        );
    if (error != null || role == null) {
      throw AuthException(
        AuthErrorCode.invalidInput,
        error ?? 'Data pendaftaran tidak valid.',
      );
    }
    if (_accounts.containsKey(email)) {
      throw const AuthException(
        AuthErrorCode.emailTaken,
        'Email ini sudah terdaftar. Silakan masuk atau atur ulang kata sandi.',
        field: 'email',
      );
    }
    final campusId = campusIdInput.isEmpty ? null : campusIdInput;
    if (campusId != null &&
        _accounts.values.any((a) => a.campusId == campusId)) {
      throw AuthException(
        AuthErrorCode.campusIdTaken,
        '${role.idLabel} ini sudah dipakai akun lain.',
        field: 'campusId',
      );
    }

    final account = UserAccount(
      email: email,
      campusId: campusId,
      role: role,
      fullName: name,
      createdAt: now ?? DateTime.now(),
    );
    _accounts[email] = account;
    _passwords[email] = data.password;
    _lastEmailSent['verify:$email'] = now ?? DateTime.now();
    _persistAccount(account);
    return account;
  }

  // ------------------------------------------------------------- Masuk

  Future<UserAccount> signIn({
    required String identity,
    required String password,
    DateTime? now,
  }) async {
    await _delay();
    final current = now ?? DateTime.now();
    final account = _findByIdentity(identity);
    // Kunci per akun bila ada (agar tidak bisa diakali dengan berganti
    // email ↔ NIM), atau per identitas yang diketik bila tidak ada.
    final lockKey = account?.email ?? AuthRules.normalizeIdentity(identity);

    final remaining = AuthRules.lockRemaining(_lockedUntil[lockKey], current);
    if (remaining != null) {
      throw AuthException(
        AuthErrorCode.locked,
        'Terlalu banyak percobaan. Coba lagi dalam '
        '${AuthRules.durationLabel(remaining)}.',
        retryAfter: remaining,
      );
    }

    if (account == null || _passwords[account.email] != password) {
      final attempts = (_failedAttempts[lockKey] ?? 0) + 1;
      if (attempts >= AuthRules.maxFailedAttempts) {
        _failedAttempts.remove(lockKey);
        _lockedUntil[lockKey] = current.add(AuthRules.lockoutDuration);
        throw AuthException(
          AuthErrorCode.locked,
          'Terlalu banyak percobaan. Coba lagi dalam '
          '${AuthRules.durationLabel(AuthRules.lockoutDuration)}.',
          retryAfter: AuthRules.lockoutDuration,
        );
      }
      _failedAttempts[lockKey] = attempts;
      final left = AuthRules.maxFailedAttempts - attempts;
      // Pesan sama untuk akun tak dikenal & sandi salah (tidak membocorkan
      // apakah identitas terdaftar).
      throw AuthException(
        AuthErrorCode.invalidCredentials,
        left <= 2
            ? 'Identitas atau kata sandi salah. Sisa $left percobaan.'
            : 'Identitas atau kata sandi salah.',
      );
    }

    _failedAttempts.remove(lockKey);
    _lockedUntil.remove(lockKey);
    return account;
  }

  // ------------------------------------------------- Email verifikasi

  void _checkCooldown(String key, DateTime now) {
    final last = _lastEmailSent[key];
    if (last == null) return;
    final next = last.add(AuthRules.emailResendCooldown);
    if (now.isBefore(next)) {
      final wait = next.difference(now);
      throw AuthException(
        AuthErrorCode.cooldown,
        'Tunggu ${AuthRules.durationLabel(wait)} sebelum mengirim ulang.',
        retryAfter: wait,
      );
    }
  }

  /// Sisa jeda kirim ulang verifikasi (Duration.zero = boleh kirim).
  Duration verificationCooldown(String userId, {DateTime? now}) {
    final account = accountById(userId);
    final last = account == null
        ? null
        : _lastEmailSent['verify:${account.email}'];
    if (last == null) return Duration.zero;
    final next = last.add(AuthRules.emailResendCooldown);
    final current = now ?? DateTime.now();
    return current.isBefore(next) ? next.difference(current) : Duration.zero;
  }

  Future<void> sendVerificationEmail(String userId, {DateTime? now}) async {
    final account = _requireById(userId);
    final current = now ?? DateTime.now();
    if (account.emailVerified) return;
    _checkCooldown('verify:${account.email}', current);
    await _delay();
    _lastEmailSent['verify:${account.email}'] = current;
  }

  /// Tiruan "tautan di email diklik". Di backend nyata, status ini
  /// berubah dari server lalu dibaca ulang oleh aplikasi.
  Future<UserAccount> confirmEmailVerification(String userId) async {
    await _delay();
    final account = _requireById(userId).copyWith(emailVerified: true);
    _accounts[account.email] = account;
    _persistAccount(account);
    return account;
  }

  // ------------------------------------------------- Lupa kata sandi

  /// Selalu "berhasil" bila format benar, agar tidak membocorkan email
  /// mana yang terdaftar. Tautan hanya benar-benar dikirim bila terdaftar.
  Future<void> requestPasswordReset(String email, {DateTime? now}) async {
    final normalized = AuthRules.normalizeEmail(email);
    final error = AuthRules.validateCampusEmail(normalized);
    if (error != null) {
      throw AuthException(AuthErrorCode.invalidInput, error, field: 'email');
    }
    _checkCooldown('reset:$normalized', now ?? DateTime.now());
    await _delay();
    _lastEmailSent['reset:$normalized'] = now ?? DateTime.now();
  }

  // ------------------------------------------------------------ Profil

  Future<UserAccount> updateProfile(
    String userId, {
    String? fullName,
    bool? matchAlertsEnabled,
    bool instant = false,
  }) async {
    if (!instant) await _delay();
    final name = fullName == null ? null : AuthRules.normalizeName(fullName);
    final nameError = name == null ? null : AuthRules.validateFullName(name);
    if (nameError != null) {
      throw AuthException(
        AuthErrorCode.invalidInput,
        nameError,
        field: 'name',
      );
    }
    final updated = _requireById(userId).copyWith(
      fullName: name,
      matchAlertsEnabled: matchAlertsEnabled,
    );
    _accounts[updated.email] = updated;
    _persistAccount(updated);
    return updated;
  }

  /// Simpan foto profil yang sudah diolah [AvatarService]; null = hapus.
  /// Di backend nyata: unggah ke storage, simpan URL di `users.avatar_url`.
  Future<UserAccount> updateAvatar(String userId, Uint8List? photo) async {
    await _delay();
    if (photo != null && photo.lengthInBytes > maxAvatarBytes) {
      throw const AuthException(
        AuthErrorCode.invalidInput,
        'Ukuran foto profil terlalu besar.',
      );
    }
    final updated = _requireById(userId).copyWith(
      avatar: photo,
      clearAvatar: photo == null,
    );
    _accounts[updated.email] = updated;
    _persistAccount(updated);
    return updated;
  }

  /// Sama dengan AvatarService.maxAvatarBytes (validasi ulang di "server").
  static const int maxAvatarBytes = 300 * 1024;

  Future<void> changePassword(
    String userId, {
    required String currentPassword,
    required String newPassword,
  }) async {
    await _delay();
    final account = _requireById(userId);
    if (_passwords[account.email] != currentPassword) {
      throw const AuthException(
        AuthErrorCode.wrongPassword,
        'Kata sandi saat ini salah.',
        field: 'currentPassword',
      );
    }
    if (newPassword == currentPassword) {
      throw const AuthException(
        AuthErrorCode.invalidInput,
        'Kata sandi baru harus berbeda dari yang lama.',
        field: 'password',
      );
    }
    final error = AuthRules.validateNewPassword(
      newPassword,
      email: account.email,
      campusId: account.campusId,
    );
    if (error != null) {
      throw AuthException(AuthErrorCode.invalidInput, error, field: 'password');
    }
    _passwords[account.email] = newPassword;
    _persistAccount(account);
  }
}
