import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';

class Validators {
  Validators._(); // Private constructor to prevent instantiation

  static String? requiredField(
    String? value, {
    String fieldName = 'Field ini',
  }) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName wajib diisi';
    }
    return null;
  }

  static String? email(String? value) {
    final requiredError = requiredField(value, fieldName: 'Email');
    if (requiredError != null) return requiredError;
    final emailRegex = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');
    if (!emailRegex.hasMatch(value!.trim())) {
      return 'Format email tidak valid';
    }
    return null;
  }

  // ---------------------------------------------------- Auth & Profil
  // Aturan lengkap ada di AuthRules (modules/auth_profile/domain).

  /// Identitas Masuk: email kampus, NIM (10 digit), atau NIP (18 digit).
  static String? institutionalEmailOrNip(String? value) =>
      AuthRules.validateLoginIdentity(value);

  /// Kata sandi di halaman Masuk: cukup wajib diisi.
  static String? loginPassword(String? value) =>
      AuthRules.validateLoginPassword(value);

  /// Kata sandi baru (daftar / ganti / atur ulang).
  static String? newPassword(String? value, {String? email, String? campusId}) =>
      AuthRules.validateNewPassword(value, email: email, campusId: campusId);

  /// Aturan lama (minimal 8 karakter); dipertahankan untuk kompatibilitas.
  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Password wajib diisi';
    if (value.length < 8) return 'Password minimal 8 karakter';
    return null;
  }

  static String? confirmPassword(String? value, String originalPassword) =>
      AuthRules.validateConfirmPassword(value, originalPassword);

  static String? campusEmail(String? value) =>
      AuthRules.validateCampusEmail(value);

  static String? campusId(String? value, {AccountRole? role}) =>
      AuthRules.validateCampusId(value, role: role);

  static String? minLength(
    String? value,
    int min, {
    String fieldName = 'Field ini',
  }) {
    final requiredError = requiredField(value, fieldName: fieldName);
    if (requiredError != null) return requiredError;
    if (value!.trim().length < min) {
      return '$fieldName minimal $min karakter';
    }
    return null;
  }

  static String? maxLength(
    String? value,
    int max, {
    String fieldName = 'Field ini',
  }) {
    final requiredError = requiredField(value, fieldName: fieldName);
    if (requiredError != null) return requiredError;
    if (value!.trim().length > max) {
      return '$fieldName maksimal $max karakter';
    }
    return null;
  }

  static String? registerName(String? value) =>
      AuthRules.validateFullName(value, field: 'Nama lengkap');

  /// Nomor WhatsApp opsional (format 08xx / +62 8xx).
  static String? whatsapp(String? value) => AuthRules.validateWhatsapp(value);

  @Deprecated('Gunakan Validators.whatsapp (WhatsApp bersifat opsional)')
  static String? noWhatsAppp(String? value) =>
      requiredField(value, fieldName: 'Nomor WhatsApp');

  static String? reportName(String? value) =>
      ReportRules.validateName(value);

  static String? reportWhatsapp(String? value) =>
      ReportRules.validateWhatsapp(value);

  static String? reportSecretDetail(String? value) {
    if ((value?.trim().length ?? 0) > ReportRules.maxSecretDetailLength) {
      return 'Detail pembeda maksimal '
          '${ReportRules.maxSecretDetailLength} karakter';
    }
    return null;
  }

  static String? reportCategory(String? value) =>
      requiredField(value, fieldName: 'Kategori');

  static String? reportDescription(String? value) {
    final requiredError = requiredField(value, fieldName: 'Deskripsi');
    if (requiredError != null) return requiredError;
    return maxLength(
      value,
      ReportRules.maxDescriptionLength,
      fieldName: 'Deskripsi',
    );
  }

  static String? reportLocation(String? value) =>
      requiredField(value, fieldName: 'Lokasi');
}
