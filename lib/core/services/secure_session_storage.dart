import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Penyimpanan sesi terenkripsi menggunakan `flutter_secure_storage`
/// (Android Keystore / EncryptedSharedPreferences).
///
/// Menyimpan email sesi aktif, access/refresh token (siap disambungkan ke
/// REST API `user_sessions`), serta status onboarding agar tidak hilang
/// saat aplikasi ditutup. Pada lingkungan unit/widget test tanpa platform
/// channel, operasi gagal secara aman tanpa melempar exception.
class SecureSessionStorage {
  SecureSessionStorage._();

  static final SecureSessionStorage instance = SecureSessionStorage._();

  static const _sessionEmailKey = 'findit.session.email';
  static const _accessTokenKey = 'findit.session.access_token';
  static const _refreshTokenKey = 'findit.session.refresh_token';
  static const _onboardingKey = 'findit.onboarding.completed';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> saveSession({
    required String email,
    String? accessToken,
    String? refreshToken,
  }) async {
    try {
      await _storage.write(key: _sessionEmailKey, value: email);
      if (accessToken != null) {
        await _storage.write(key: _accessTokenKey, value: accessToken);
      }
      if (refreshToken != null) {
        await _storage.write(key: _refreshTokenKey, value: refreshToken);
      }
    } catch (e) {
      debugPrint('SecureSessionStorage.saveSession skipped: $e');
    }
  }

  Future<String?> readSessionEmail() async {
    try {
      return await _storage.read(key: _sessionEmailKey);
    } catch (e) {
      debugPrint('SecureSessionStorage.readSessionEmail skipped: $e');
      return null;
    }
  }

  Future<String?> readAccessToken() async {
    try {
      return await _storage.read(key: _accessTokenKey);
    } catch (e) {
      return null;
    }
  }

  Future<String?> readRefreshToken() async {
    try {
      return await _storage.read(key: _refreshTokenKey);
    } catch (e) {
      return null;
    }
  }

  Future<void> clearSession() async {
    try {
      await _storage.delete(key: _sessionEmailKey);
      await _storage.delete(key: _accessTokenKey);
      await _storage.delete(key: _refreshTokenKey);
    } catch (e) {
      debugPrint('SecureSessionStorage.clearSession skipped: $e');
    }
  }

  Future<bool> isOnboardingCompleted() async {
    try {
      final value = await _storage.read(key: _onboardingKey);
      return value == 'true';
    } catch (e) {
      return false;
    }
  }

  Future<void> markOnboardingCompleted() async {
    try {
      await _storage.write(key: _onboardingKey, value: 'true');
    } catch (e) {
      debugPrint('SecureSessionStorage.markOnboardingCompleted skipped: $e');
    }
  }
}
