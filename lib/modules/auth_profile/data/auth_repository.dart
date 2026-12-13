import 'dart:math';
import 'dart:typed_data';

import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';

enum AuthErrorCode {
  invalidInput,
  emailTaken,
  campusIdTaken,
  invalidCredentials,
  emailNotVerified,
  locked,
  wrongPassword,
  cooldown,
  notFound,
}

class AuthException implements Exception {
  const AuthException(this.code, this.message, {this.field, this.retryAfter});

  final AuthErrorCode code;
  final String message;

  final String? field;

  final Duration? retryAfter;

  @override
  String toString() => 'AuthException($code): $message';
}

class AuthRepository {
  AuthRepository({this.latency = const Duration(milliseconds: 700)});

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

  static const demoEmail = '2411522019_budi@student.unand.ac.id';

  static const founderEmail = '2311512001_rani@student.unand.ac.id';
  static const demoCampusId = '2411522019';
  static const demoPassword = 'Findit2026';

  final Duration latency;
  void Function(UserAccount account, String password)? onAccountPersisted;

  String? lastAccessToken;
  String? lastRefreshToken;
  String? lastSessionId;
  String? lastUnverifiedEmail;

  final Map<String, String> _localOtpCodes = {};
  final Map<String, DateTime> _localOtpExpiry = {};

  final Map<String, UserAccount> _accounts = {};
  final Map<String, String> _passwords = {};
  final Map<String, int> _failedAttempts = {};
  final Map<String, DateTime> _lockedUntil = {};
  final Map<String, DateTime> _lastEmailSent = {};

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

  Future<void> requestRegistrationOtp(String email, {DateTime? now}) async {
    final normalized = AuthRules.normalizeEmail(email);
    final emailErr = AuthRules.validateCampusEmail(normalized);
    if (emailErr != null) {
      throw AuthException(AuthErrorCode.invalidInput, emailErr, field: 'email');
    }

    if (ApiClient.instance.isConfigured) {
      try {
        await ApiClient.instance.requestRegistrationOtp(normalized);
        _lastEmailSent['verify:$normalized'] = now ?? DateTime.now();
        return;
      } on ApiException catch (e) {
        final code = switch (e.statusCode) {
          409 => AuthErrorCode.emailTaken,
          429 => AuthErrorCode.cooldown,
          _ => AuthErrorCode.invalidInput,
        };
        throw AuthException(
          code,
          e.message,
          field: e.statusCode == 409 ? 'email' : null,
        );
      } catch (_) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Tidak dapat menghubungi server backend. Periksa alamat server & internet.',
        );
      }
    }

    if (_accounts.containsKey(normalized)) {
      throw const AuthException(
        AuthErrorCode.emailTaken,
        'Email ini sudah terdaftar. Silakan langsung masuk.',
        field: 'email',
      );
    }
    final current = now ?? DateTime.now();
    _checkCooldown('verify:$normalized', current);
    await _delay();
    _localOtpCodes[normalized] = (100000 + Random().nextInt(900000)).toString();
    _localOtpExpiry[normalized] = current.add(const Duration(minutes: 10));
    _lastEmailSent['verify:$normalized'] = current;
  }

  Future<String> verifyRegistrationOtp({
    required String email,
    required String otp,
    DateTime? now,
  }) async {
    final normalized = AuthRules.normalizeEmail(email);
    final cleanOtp = otp.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleanOtp)) {
      throw const AuthException(
        AuthErrorCode.invalidInput,
        'Masukkan kode OTP 6 digit angka.',
      );
    }

    if (ApiClient.instance.isConfigured) {
      try {
        return await ApiClient.instance.verifyRegistrationOtp(
          email: normalized,
          otp: cleanOtp,
        );
      } on ApiException catch (e) {
        throw AuthException(AuthErrorCode.invalidInput, e.message);
      } catch (_) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Gagal menghubungi server untuk verifikasi OTP.',
        );
      }
    }

    await _delay();
    final currentTime = now ?? DateTime.now();
    final expected = _localOtpCodes[normalized];
    final expiry = _localOtpExpiry[normalized];
    if (expected == null ||
        expected != cleanOtp ||
        (expiry != null && currentTime.isAfter(expiry))) {
      throw const AuthException(
        AuthErrorCode.invalidInput,
        'Kode OTP salah atau sudah kedaluwarsa.',
      );
    }
    _localOtpCodes.remove(normalized);
    _localOtpExpiry.remove(normalized);
    return 'local-verified';
  }

  Future<UserAccount> register(
    RegistrationData data, {
    String? registrationToken,
    DateTime? now,
  }) async {
    await _delay();
    final email = AuthRules.normalizeEmail(data.email);
    final name = AuthRules.normalizeName(data.fullName);
    final campusIdInput = data.campusId.trim();
    final role = AuthRules.roleOfEmail(email);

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

    if (ApiClient.instance.isConfigured) {
      if (registrationToken == null || registrationToken.isEmpty) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Verifikasi OTP email kampus harus diselesaikan terlebih dahulu.',
        );
      }
      try {
        final created = await ApiClient.instance.register(
          RegistrationData(
            fullName: name,
            campusId: campusIdInput,
            email: email,
            password: data.password,
          ),
          registrationToken: registrationToken,
        );
        _accounts[created.email] = created;
        _passwords[created.email] = data.password;
        _persistAccount(created);
        return created;
      } on ApiException catch (e) {
        final code = e.statusCode == 409
            ? AuthErrorCode.emailTaken
            : AuthErrorCode.invalidInput;
        throw AuthException(code, e.message);
      } catch (_) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Tidak dapat menghubungi server backend. Periksa alamat server & internet.',
        );
      }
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
      emailVerified: true,
      createdAt: now ?? DateTime.now(),
    );
    _accounts[email] = account;
    _passwords[email] = data.password;
    _persistAccount(account);
    return account;
  }

  Future<UserAccount> signIn({
    required String identity,
    required String password,
    String? fcmInstallationId,
    DateTime? now,
  }) async {
    lastAccessToken = null;
    lastRefreshToken = null;
    lastSessionId = null;

    if (ApiClient.instance.isConfigured) {
      try {
        final result = await ApiClient.instance.login(
          identity: AuthRules.normalizeIdentity(identity),
          password: password,
          fcmInstallationId: fcmInstallationId,
        );
        lastAccessToken = result.accessToken;
        lastRefreshToken = result.refreshToken;
        lastSessionId = result.sessionId;
        _accounts[result.user.email] = result.user;
        _passwords[result.user.email] = password;
        _persistAccount(result.user);
        return result.user;
      } on ApiException catch (e) {
        if (e.code == 'EMAIL_NOT_VERIFIED') {
          lastUnverifiedEmail = e.email ?? AuthRules.normalizeIdentity(identity);
          throw AuthException(AuthErrorCode.emailNotVerified, e.message);
        }
        final code = switch (e.statusCode) {
          429 => AuthErrorCode.locked,
          401 => AuthErrorCode.invalidCredentials,
          _ => AuthErrorCode.invalidInput,
        };
        throw AuthException(code, e.message);
      } catch (_) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Gagal terhubung ke server backend. Pastikan laptop server & Cloudflare Tunnel aktif.',
        );
      }
    }

    await _delay();
    final current = now ?? DateTime.now();
    final account = _findByIdentity(identity);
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

  Future<UserAccount> confirmEmailVerification(String userId) async {
    await _delay();
    final account = _requireById(userId).copyWith(emailVerified: true);
    _accounts[account.email] = account;
    _persistAccount(account);
    return account;
  }

  Future<void> requestPasswordReset(String email, {DateTime? now}) async {
    final normalized = AuthRules.normalizeEmail(email);
    final error = AuthRules.validateCampusEmail(normalized);
    if (error != null) {
      throw AuthException(AuthErrorCode.invalidInput, error, field: 'email');
    }
    if (ApiClient.instance.isConfigured) {
      try {
        await ApiClient.instance.requestPasswordReset(normalized);
        _lastEmailSent['reset:$normalized'] = now ?? DateTime.now();
        return;
      } on ApiException catch (e) {
        throw AuthException(AuthErrorCode.invalidInput, e.message);
      } catch (_) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Gagal mengirim OTP reset kata sandi. Periksa koneksi internet.',
        );
      }
    }
    _checkCooldown('reset:$normalized', now ?? DateTime.now());
    await _delay();
    _lastEmailSent['reset:$normalized'] = now ?? DateTime.now();
  }

  Future<void> confirmPasswordReset({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final normalized = AuthRules.normalizeEmail(email);
    final pwErr = AuthRules.validateNewPassword(newPassword, email: normalized);
    if (pwErr != null) {
      throw AuthException(AuthErrorCode.invalidInput, pwErr, field: 'password');
    }
    if (ApiClient.instance.isConfigured) {
      try {
        await ApiClient.instance.resetPassword(
          email: normalized,
          otp: otp.trim(),
          newPassword: newPassword,
        );
        if (_accounts.containsKey(normalized)) {
          _passwords[normalized] = newPassword;
          _persistAccount(_accounts[normalized]!);
        }
        return;
      } on ApiException catch (e) {
        throw AuthException(AuthErrorCode.invalidInput, e.message);
      } catch (_) {
        throw const AuthException(
          AuthErrorCode.invalidInput,
          'Gagal mengatur ulang kata sandi. Periksa koneksi internet.',
        );
      }
    }
    await _delay();
    if (_accounts.containsKey(normalized)) {
      _passwords[normalized] = newPassword;
      _persistAccount(_accounts[normalized]!);
    }
  }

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
    if (ApiClient.instance.isConfigured) {
      try {
        final remote = await ApiClient.instance.updateProfile(
          fullName: name,
          matchAlertsEnabled: matchAlertsEnabled,
        );
        final merged = updated.copyWith(
          serverId: remote.serverId,
          fullName: remote.fullName,
          matchAlertsEnabled: remote.matchAlertsEnabled,
        );
        _accounts[merged.email] = merged;
        _persistAccount(merged);
        return merged;
      } catch (_) {
      }
    }
    _accounts[updated.email] = updated;
    _persistAccount(updated);
    return updated;
  }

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
