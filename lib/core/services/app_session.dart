/// Sesi pengguna yang sedang masuk (disimpan di memori).
class AppSession {
  AppSession._();

  static String? userId;
  static String? email;
  static bool emailVerified = false;

  // ------------------------------------------------- Data profil (Akun)

  /// Nama tampilan yang diisi pengguna di halaman Profil.
  /// Null = diturunkan dari email kampus (lihat [displayName]).
  static String? customDisplayName;

  /// Nomor WhatsApp opsional; hanya dibagikan setelah klaim disetujui.
  static String? whatsapp;

  /// Preferensi notifikasi kecocokan barang (Modul 3).
  static bool matchAlertsEnabled = true;

  static void signIn(String identity) {
    final normalized = identity.trim().toLowerCase();
    email = normalized.contains('@') ? normalized : null;
    userId = 'user:$normalized';
    emailVerified = normalized.endsWith('@student.unand.ac.id');
  }

  static void signOut() {
    userId = null;
    email = null;
    emailVerified = false;
    customDisplayName = null;
    whatsapp = null;
    matchAlertsEnabled = true;
  }

  /// Nama tampilan: nama yang diisi pengguna, atau bagian depan email
  /// kampus (mis. `budi.santoso@...` → "Budi Santoso").
  static String get displayName {
    final custom = customDisplayName?.trim();
    if (custom != null && custom.isNotEmpty) return custom;

    final mail = email;
    if (mail == null || !mail.contains('@')) return 'Sivitas Unand';
    final local = mail.split('@').first.replaceAll(RegExp(r'[._-]+'), ' ');
    final words = local.split(' ').where((word) => word.isNotEmpty);
    if (words.isEmpty) return 'Sivitas Unand';
    return words.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
  }

  /// Dua huruf awal nama tampilan untuk avatar.
  static String get initials {
    final words = displayName.split(' ').where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w[0]).join().toUpperCase();
  }
}
