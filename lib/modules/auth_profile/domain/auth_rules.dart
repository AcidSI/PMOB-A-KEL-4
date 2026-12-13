enum AccountRole {
  student,

  staff,
}

extension AccountRoleLabel on AccountRole {
  String get label => 'Pengguna Unand';

  String get idLabel => 'NIM / NIP';
}

enum PasswordStrength { empty, weak, fair, strong }

class AuthRules {
  AuthRules._();

  static const String studentDomain = 'student.unand.ac.id';

  static const Set<String> allowedDomains = {
    'student.unand.ac.id',
    'it.unand.ac.id',
    'unand.ac.id',
  };

  static const Set<String> staffDomains = {'it.unand.ac.id', 'unand.ac.id'};

  static String get allowedDomainsLabel =>
      '@student.unand.ac.id, @it.unand.ac.id, atau @unand.ac.id';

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

  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 5);

  static const Duration emailResendCooldown = Duration(seconds: 60);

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

  static String normalizeEmail(String value) => value.trim().toLowerCase();

  static String normalizeName(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String normalizeIdentity(String value) {
    final text = value.trim().toLowerCase();
    return text.contains('@') ? text : text.replaceAll(RegExp(r'\s+'), '');
  }

  static final RegExp _localPart = RegExp(
    r'^[a-z0-9](?:[a-z0-9._+-]*[a-z0-9])?$',
  );

  static final RegExp _studentLocal = RegExp(
    '^(\\d{$nimLength})_([a-z]+)\$',
  );

  static const String studentEmailExample = '2411522019_budi@$studentDomain';

  static ({String nim, String firstName})? parseStudentEmail(String value) {
    final email = normalizeEmail(value);
    final at = email.indexOf('@');
    if (at <= 0 || email.substring(at + 1) != studentDomain) return null;
    final match = _studentLocal.firstMatch(email.substring(0, at));
    if (match == null) return null;
    return (nim: match.group(1)!, firstName: match.group(2)!);
  }

  static String capitalize(String word) => word.isEmpty
      ? word
      : word[0].toUpperCase() + word.substring(1).toLowerCase();

  static const Set<String> _titles = {
    'dr', 'drs', 'dra', 'prof', 'ir', 'h', 'hj', 'ns', 'apt', 'drg', 'dr(k)',
  };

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
      return clean[0].toUpperCase() + clean.substring(1);
    }
    return 'Sivitas';
  }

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
      return 'Gunakan email resmi Unand ($allowedDomainsLabel)';
    }
    return null;
  }

  static bool isValidCampusEmail(String value) =>
      validateCampusEmail(value) == null;

  static int idLengthFor(AccountRole role) =>
      role == AccountRole.student ? nimLength : nipLength;

  static AccountRole? roleOfCampusId(String value) {
    final id = value.trim();
    if (!RegExp(r'^\d+$').hasMatch(id)) return null;
    if (id.length == nimLength) return AccountRole.student;
    if (id.length == nipLength) return AccountRole.staff;
    return null;
  }

  static String? validateCampusId(
    String? value, {
    AccountRole? role,
    String? email,
  }) {
    final id = value?.trim() ?? '';
    if (id.isEmpty) {
      return 'Nomor Identitas (NIM / NIP) wajib diisi';
    }
    if (!RegExp(r'^\d+$').hasMatch(id)) {
      return 'NIM / NIP hanya boleh berisi angka';
    }
    if (RegExp(r'^0+$').hasMatch(id)) {
      return 'NIM / NIP tidak valid';
    }
    if (id.length != nimLength && id.length != nipLength) {
      return 'Masukkan NIM ($nimLength digit) atau NIP ($nipLength digit)';
    }
    return null;
  }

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

  static String? validateLoginPassword(String? value) =>
      (value == null || value.isEmpty) ? 'Kata sandi wajib diisi' : null;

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

  static Duration? lockRemaining(DateTime? lockedUntil, DateTime now) {
    if (lockedUntil == null || !now.isBefore(lockedUntil)) return null;
    return lockedUntil.difference(now);
  }

  static String durationLabel(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    if (minutes == 0) return '${duration.inSeconds.clamp(1, 59)} detik';
    if (seconds == 0) return '$minutes menit';
    return '$minutes menit $seconds detik';
  }
}
