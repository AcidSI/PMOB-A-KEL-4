import 'package:find_it/modules/reporting/domain/report_rules.dart';

/// Jenis akun, diturunkan dari domain email kampus.
enum AccountRole {
  /// Email `@student.unand.ac.id`, identitas NIM.
  student,

  /// Email `@fti.unand.ac.id` atau `@it.unand.ac.id` (lihat
  /// [AuthRules.staffDomains]),
  /// identitas NIP.
  staff,
}

extension AccountRoleLabel on AccountRole {
  String get label => switch (this) {
    AccountRole.student => 'Mahasiswa',
    AccountRole.staff => 'Dosen / Tendik',
  };

  /// Nama nomor identitas kampus untuk peran ini.
  String get idLabel => switch (this) {
    AccountRole.student => 'NIM',
    AccountRole.staff => 'NIP',
  };
}

/// Kekuatan kata sandi untuk indikator di form.
enum PasswordStrength { empty, weak, fair, strong }

/// Aturan Modul Auth & Profil sebagai fungsi murni (tanpa Flutter), agar
/// mudah diuji dan padanannya dijalankan juga di server. Validasi di
/// aplikasi hanya untuk kenyamanan pengguna, bukan satu-satunya pengaman.
class AuthRules {
  AuthRules._();

  // ------------------------------------------------------------ Parameter
  static const String studentDomain = 'student.unand.ac.id';
  /// Domain email dosen/tendik yang diterima. Tambahkan di sini bila
  /// fakultas/unit lain ikut memakai Find!t.
  static const Set<String> staffDomains = {'fti.unand.ac.id', 'it.unand.ac.id'};

  /// "@fti.unand.ac.id / @it.unand.ac.id" untuk pesan kesalahan.
  static String get staffDomainsLabel =>
      staffDomains.map((d) => '@$d').join(' / ');

  static const int nimLength = 10;
  static const int nipLength = 18;

  static const int maxEmailLength = 254;
  static const int maxEmailLocalLength = 64;

  static const int minNameLength = 3;
  static const int maxNameLength = 50;

  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 64;

  /// Gagal masuk berturut-turut sebelum identitas dikunci sementara.
  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 5);

  /// Jeda minimum antar-pengiriman ulang email verifikasi / reset.
  static const Duration emailResendCooldown = Duration(seconds: 60);

  /// Panjang maksimal input nomor WhatsApp (termasuk +, spasi, tanda -).
  static const int maxWhatsappInputLength = 18;

  /// Kata sandi yang terlalu umum (dibandingkan tanpa huruf besar/kecil).
  static const Set<String> _commonPasswords = {
    '12345678',
    '123456789',
    '1234567890',
    'password',
    'password1',
    'password123',
    'qwerty123',
    'qwertyuiop',
    'abcd1234',
    'iloveyou1',
    'unand123',
    'unand2024',
    'unand2025',
    'unand2026',
    'andalas123',
    'katasandi1',
    'rahasia123',
  };

  // ---------------------------------------------------------- Normalisasi

  static String normalizeEmail(String value) => value.trim().toLowerCase();

  /// Merapikan spasi: buang di ujung, spasi ganda jadi satu.
  static String normalizeName(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Identitas masuk: email jadi huruf kecil, NIM/NIP tanpa spasi.
  static String normalizeIdentity(String value) {
    final text = value.trim().toLowerCase();
    return text.contains('@') ? text : text.replaceAll(RegExp(r'\s+'), '');
  }

  /// Nomor WhatsApp ke bentuk baku lokal `08xxxxxxxxxx` (hanya angka).
  /// Mengembalikan null bila kosong. Panggil setelah lolos validasi.
  static String? normalizeWhatsapp(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    var digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('62')) digits = '0${digits.substring(2)}';
    return digits;
  }

  /// `08123...` → `628123...` untuk tautan wa.me.
  static String whatsappToInternational(String local) =>
      local.startsWith('0') ? '62${local.substring(1)}' : local;

  /// `081234567890` → `0812-3456-7890` untuk ditampilkan.
  static String formatWhatsapp(String local) {
    if (local.length < 8) return local;
    final head = local.substring(0, 4);
    final rest = local.substring(4);
    final mid = rest.substring(0, rest.length > 4 ? 4 : rest.length);
    final tail = rest.length > 4 ? '-${rest.substring(4)}' : '';
    return '$head-$mid$tail';
  }

  // ------------------------------------------------------------- Email

  static final RegExp _localPart = RegExp(
    r'^[a-z0-9](?:[a-z0-9._+-]*[a-z0-9])?$',
  );

  /// Bagian lokal email mahasiswa: `NIM_namadepan`, mis. `2411522019_budi`.
  static final RegExp _studentLocal = RegExp(
    '^(\\d{$nimLength})_([a-z]+)\$',
  );

  /// Contoh format email mahasiswa untuk pesan & placeholder.
  static const String studentEmailExample = '2411522019_budi@$studentDomain';

  /// Memecah email mahasiswa `NIM_namadepan@student.unand.ac.id`.
  /// Null bila bukan email mahasiswa atau formatnya tidak sesuai.
  static ({String nim, String firstName})? parseStudentEmail(String value) {
    final email = normalizeEmail(value);
    final at = email.indexOf('@');
    if (at <= 0 || email.substring(at + 1) != studentDomain) return null;
    final match = _studentLocal.firstMatch(email.substring(0, at));
    if (match == null) return null;
    return (nim: match.group(1)!, firstName: match.group(2)!);
  }

  /// `budi` → `Budi`.
  static String capitalize(String word) => word.isEmpty
      ? word
      : word[0].toUpperCase() + word.substring(1).toLowerCase();

  static const Set<String> _titles = {
    'dr', 'drs', 'dra', 'prof', 'ir', 'h', 'hj', 'ns', 'apt', 'drg', 'dr(k)',
  };

  /// Nama depan untuk sapaan di Beranda.
  ///
  /// Mahasiswa: diambil dari email (`2411522019_budi@...` → "Budi").
  /// Lainnya: kata pertama nama lengkap, melewati gelar depan
  /// ("Dr. Ir. Siti Aminah, M.T." → "Siti").
  static String firstNameOf({required String email, String fullName = ''}) {
    final student = parseStudentEmail(email);
    if (student != null) return capitalize(student.firstName);
    final words = normalizeName(fullName.split(',').first)
        .split(' ')
        .where((w) => w.isNotEmpty);
    for (final word in words) {
      final bare = word.replaceAll('.', '').toLowerCase();
      if (_titles.contains(bare)) continue;
      final clean = word.replaceAll(RegExp(r"[^A-Za-zÀ-ÖØ-öø-ÿ'’-]"), '');
      if (clean.isEmpty) continue;
      // Pertahankan huruf besar yang diketik pengguna, hanya huruf awal.
      return clean[0].toUpperCase() + clean.substring(1);
    }
    return 'Sivitas';
  }

  /// Peran dari email kampus, atau null bila bukan email kampus yang sah.
  static AccountRole? roleOfEmail(String value) {
    final email = normalizeEmail(value);
    if (email.isEmpty || email.length > maxEmailLength) return null;
    final at = email.indexOf('@');
    if (at <= 0 || at != email.lastIndexOf('@')) return null;
    final local = email.substring(0, at);
    final domain = email.substring(at + 1);
    if (local.length > maxEmailLocalLength ||
        local.contains('..') ||
        !_localPart.hasMatch(local)) {
      return null;
    }
    if (domain == studentDomain) return AccountRole.student;
    if (staffDomains.contains(domain)) {
      return AccountRole.staff;
    }
    return null;
  }

  static String? validateCampusEmail(String? value) {
    final email = normalizeEmail(value ?? '');
    if (email.isEmpty) return 'Email kampus wajib diisi';
    if (email.length > maxEmailLength) return 'Email terlalu panjang';
    final at = email.indexOf('@');
    if (at <= 0 || at != email.lastIndexOf('@') || at == email.length - 1) {
      return 'Format email tidak valid';
    }
    final local = email.substring(0, at);
    if (local.length > maxEmailLocalLength ||
        local.contains('..') ||
        !_localPart.hasMatch(local)) {
      return 'Bagian sebelum @ hanya boleh huruf, angka, titik, _, +, atau -';
    }
    final role = roleOfEmail(email);
    if (role == null) {
      return 'Gunakan email @$studentDomain (mahasiswa) atau '
          '$staffDomainsLabel (dosen/tendik)';
    }
    if (role == AccountRole.student && parseStudentEmail(email) == null) {
      return 'Email mahasiswa harus berformat NIM_namadepan, '
          'mis. $studentEmailExample';
    }
    return null;
  }

  static bool isValidCampusEmail(String value) =>
      validateCampusEmail(value) == null;

  // -------------------------------------------------------- NIM / NIP

  static int idLengthFor(AccountRole role) =>
      role == AccountRole.student ? nimLength : nipLength;

  /// Peran dari NIM/NIP berdasarkan panjang digit, atau null.
  static AccountRole? roleOfCampusId(String value) {
    final id = value.trim();
    if (!RegExp(r'^\d+$').hasMatch(id)) return null;
    if (id.length == nimLength) return AccountRole.student;
    if (id.length == nipLength) return AccountRole.staff;
    return null;
  }

  /// [role] diketahui dari email yang diisi; null = belum diketahui.
  /// NIM wajib bagi mahasiswa dan harus sama dengan NIM di depan email.
  /// NIP opsional bagi dosen/tendik (tidak semua punya NIP 18 digit), tetapi
  /// bila diisi harus valid.
  static String? validateCampusId(
    String? value, {
    AccountRole? role,
    String? email,
  }) {
    final id = value?.trim() ?? '';
    final label = role?.idLabel ?? 'NIM / NIP';
    if (id.isEmpty) {
      return role == AccountRole.staff ? null : '$label wajib diisi';
    }
    if (!RegExp(r'^\d+$').hasMatch(id)) return '$label hanya berisi angka';
    if (RegExp(r'^0+$').hasMatch(id)) return '$label tidak valid';
    if (role == null) {
      if (roleOfCampusId(id) == null) {
        return 'NIM $nimLength digit atau NIP $nipLength digit';
      }
      return null;
    }
    final length = idLengthFor(role);
    if (id.length != length) {
      final hint = role == AccountRole.student
          ? 'Email @$studentDomain memakai NIM.'
          : 'Email dosen/tendik memakai NIP.';
      return '${role.idLabel} harus $length digit. $hint';
    }
    final fromEmail = email == null ? null : parseStudentEmail(email)?.nim;
    if (role == AccountRole.student && fromEmail != null && fromEmail != id) {
      return 'NIM harus sama dengan NIM di email ($fromEmail)';
    }
    return null;
  }

  // ------------------------------------------------------------ Masuk

  /// Identitas di halaman Masuk: email kampus, NIM, atau NIP.
  static String? validateLoginIdentity(String? value) {
    final text = normalizeIdentity(value ?? '');
    if (text.isEmpty) return 'Email kampus, NIM, atau NIP wajib diisi';
    if (text.contains('@')) return validateCampusEmail(text);
    if (!RegExp(r'^\d+$').hasMatch(text)) {
      return 'Masukkan email kampus, atau NIM/NIP berupa angka';
    }
    if (roleOfCampusId(text) == null) {
      return 'NIM $nimLength digit atau NIP $nipLength digit';
    }
    return null;
  }

  /// Di halaman Masuk cukup wajib diisi: aturan kekuatan kata sandi
  /// tidak dibocorkan dan tidak menghalangi akun lama.
  static String? validateLoginPassword(String? value) =>
      (value == null || value.isEmpty) ? 'Kata sandi wajib diisi' : null;

  // ------------------------------------------------------------- Nama

  static final RegExp _nameChars = RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿ .,'’\-]+$");

  static String? validateFullName(String? value, {String field = 'Nama'}) {
    final name = normalizeName(value ?? '');
    if (name.isEmpty) return '$field wajib diisi';
    if (name.length < minNameLength) {
      return '$field minimal $minNameLength karakter';
    }
    if (name.length > maxNameLength) {
      return '$field maksimal $maxNameLength karakter';
    }
    if (!_nameChars.hasMatch(name)) {
      return '$field hanya boleh huruf, spasi, titik, koma, apostrof, atau -';
    }
    final letters = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]').allMatches(name).length;
    if (letters < 2) return '$field harus berisi huruf';
    return null;
  }

  // -------------------------------------------------------- Kata sandi

  /// Kata sandi baru (daftar, ganti, atur ulang).
  static String? validateNewPassword(
    String? value, {
    String? email,
    String? campusId,
  }) {
    final password = value ?? '';
    if (password.isEmpty) return 'Kata sandi wajib diisi';
    if (password.length < minPasswordLength) {
      return 'Kata sandi minimal $minPasswordLength karakter';
    }
    if (password.length > maxPasswordLength) {
      return 'Kata sandi maksimal $maxPasswordLength karakter';
    }
    if (password.trim() != password) {
      return 'Kata sandi tidak boleh diawali atau diakhiri spasi';
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(password) ||
        !RegExp(r'\d').hasMatch(password)) {
      return 'Kata sandi harus mengandung huruf dan angka';
    }
    final lower = password.toLowerCase();
    if (_commonPasswords.contains(lower)) {
      return 'Kata sandi terlalu umum, pilih yang lain';
    }
    final id = campusId?.trim() ?? '';
    if (id.length >= 6 && lower.contains(id)) {
      return 'Kata sandi tidak boleh memuat NIM/NIP';
    }
    final local = normalizeEmail(email ?? '').split('@').first;
    if (local.length >= 4 && lower.contains(local)) {
      return 'Kata sandi tidak boleh memuat nama email';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) {
      return 'Konfirmasi kata sandi wajib diisi';
    }
    if (value != original) return 'Kata sandi tidak cocok';
    return null;
  }

  static PasswordStrength passwordStrength(String password) {
    if (password.isEmpty) return PasswordStrength.empty;
    if (password.length < minPasswordLength ||
        _commonPasswords.contains(password.toLowerCase())) {
      return PasswordStrength.weak;
    }
    var score = 0;
    if (password.length >= 12) score++;
    if (RegExp(r'[a-z]').hasMatch(password) &&
        RegExp(r'[A-Z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
    if (score >= 3) return PasswordStrength.strong;
    if (score >= 1 && RegExp(r'[A-Za-z]').hasMatch(password)) {
      return PasswordStrength.fair;
    }
    return PasswordStrength.weak;
  }

  // ---------------------------------------------------------- WhatsApp

  /// Opsional; format sama dengan Modul Pelaporan agar konsisten.
  static String? validateWhatsapp(String? value) =>
      ReportRules.validateWhatsapp(value);

  // ------------------------------------------------------ Kunci sementara

  /// Sisa waktu terkunci, atau null bila tidak terkunci.
  static Duration? lockRemaining(DateTime? lockedUntil, DateTime now) {
    if (lockedUntil == null || !now.isBefore(lockedUntil)) return null;
    return lockedUntil.difference(now);
  }

  /// "4 menit 10 detik" / "35 detik".
  static String durationLabel(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    if (minutes == 0) return '${duration.inSeconds.clamp(1, 59)} detik';
    if (seconds == 0) return '$minutes menit';
    return '$minutes menit $seconds detik';
  }
}
