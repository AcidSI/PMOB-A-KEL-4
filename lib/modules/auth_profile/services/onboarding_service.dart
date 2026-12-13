import 'package:find_it/core/services/secure_session_storage.dart';

/// Menyimpan apakah pengguna sudah melihat onboarding.
///
/// Disimpan di memori sekaligus di `flutter_secure_storage` agar tidak
/// muncul ulang setiap kali aplikasi ditutup dan dibuka kembali.
class OnboardingService {
  OnboardingService._();

  static bool _done = false;

  static Future<bool> isCompleted() async {
    if (_done) return true;
    final stored = await SecureSessionStorage.instance.isOnboardingCompleted();
    if (stored) _done = true;
    return _done;
  }

  static Future<void> markCompleted() async {
    _done = true;
    await SecureSessionStorage.instance.markOnboardingCompleted();
  }
}
