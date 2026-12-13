import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureSessionStorage {
  SecureSessionStorage._();

  static final SecureSessionStorage instance = SecureSessionStorage._();

  static const _sessionEmailKey = 'findit.session.email';
  static const _sessionUserIdKey = 'findit.session.user_id';
  static const _sessionIdKey = 'findit.session.session_id';
  static const _accessTokenKey = 'findit.session.access_token';
  static const _refreshTokenKey = 'findit.session.refresh_token';
  static const _serverUrlKey = 'findit.server.base_url';
  static const _onboardingKey = 'findit.onboarding.completed';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> saveSession({
    required String email,
    String? serverUserId,
    String? sessionId,
    String? accessToken,
    String? refreshToken,
  }) async {
    try {
      await _storage.write(key: _sessionEmailKey, value: email);
      if (serverUserId != null) {
        await _storage.write(key: _sessionUserIdKey, value: serverUserId);
      }
      if (sessionId != null) {
        await _storage.write(key: _sessionIdKey, value: sessionId);
      }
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

  Future<String?> readServerUserId() async {
    try {
      return await _storage.read(key: _sessionUserIdKey);
    } catch (e) {
      return null;
    }
  }

  Future<String?> readSessionId() async {
    try {
      return await _storage.read(key: _sessionIdKey);
    } catch (e) {
      return null;
    }
  }

  Future<String?> readServerUrl() async {
    try {
      return await _storage.read(key: _serverUrlKey);
    } catch (e) {
      return null;
    }
  }

  Future<void> saveServerUrl(String url) async {
    try {
      final cleaned = url.trim();
      if (cleaned.isEmpty) {
        await _storage.delete(key: _serverUrlKey);
      } else {
        await _storage.write(key: _serverUrlKey, value: cleaned);
      }
    } catch (e) {
      debugPrint('SecureSessionStorage.saveServerUrl skipped: $e');
    }
  }

  Future<void> clearSession() async {
    try {
      await _storage.delete(key: _sessionEmailKey);
      await _storage.delete(key: _sessionUserIdKey);
      await _storage.delete(key: _sessionIdKey);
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
