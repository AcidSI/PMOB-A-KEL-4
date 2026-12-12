import 'package:flutter/material.dart';

/// Jenis pesan singkat (snackbar).
enum AppSnackType { success, error, warning, info }

/// Pesan singkat bergaya Find!t: kartu putih berujung bulat dengan ikon
/// berwarna sesuai jenis (berhasil, galat, peringatan, info), tombol tutup,
/// dan aksi opsional. Di layar lebar (web/tablet) lebarnya dibatasi.
///
/// Pakai [AppSnack.show], atau pintasan [AppSnack.success] / [AppSnack.error]
/// / [AppSnack.warning] / [AppSnack.info].
class AppSnack {
  AppSnack._();

  static const _ink = Color(0xFF14282C);
  static const _maxWidth = 480.0;

  static ({Color color, Color tint, IconData icon, String label}) _style(
    AppSnackType type,
  ) => switch (type) {
    AppSnackType.success => (
      color: const Color(0xFF16803C),
      tint: const Color(0xFFE3F5E8),
      icon: Icons.check_circle_rounded,
      label: 'Berhasil',
    ),
    AppSnackType.error => (
      color: const Color(0xFFC0392B),
      tint: const Color(0xFFFDECEA),
      icon: Icons.error_rounded,
      label: 'Gagal',
    ),
    AppSnackType.warning => (
      color: const Color(0xFFB7791F),
      tint: const Color(0xFFFFF4DE),
      icon: Icons.warning_amber_rounded,
      label: 'Perhatian',
    ),
    AppSnackType.info => (
      color: const Color(0xFF0A5934),
      tint: const Color(0xFFE6F1EC),
      icon: Icons.info_rounded,
      label: 'Info',
    ),
  };

  /// Menebak jenis pesan dari isinya bila pemanggil tidak menyebutkan.
  /// Sengaja konservatif: yang tidak dikenali menjadi [AppSnackType.info].
  static AppSnackType guess(String message) {
    final text = message.toLowerCase();
    const errorWords = [
      'gagal', 'tidak boleh', 'tidak dapat', 'tidak bisa', 'belum terjadi',
      'ditolak', 'salah', 'wajib', 'harus', 'terlalu banyak', 'maksimal',
      'tidak tersedia', 'tidak valid', 'terputus',
    ];
    const successWords = [
      'berhasil', 'diperbarui', 'dipublikasikan', 'terkirim', 'dihapus',
      'ditutup', 'diperpanjang', 'dipulihkan', 'diganti', 'terverifikasi',
      'disimpan', 'dikirim ulang', 'akun dibuat',
    ];
    const warningWords = [
      'belum terverifikasi', 'segera', 'kedaluwarsa', 'perlu diperhatikan',
      'belum diblur', 'lebih dari',
    ];
    // Urutan penting: "belum terverifikasi" adalah peringatan, bukan berhasil.
    if (warningWords.any(text.contains)) return AppSnackType.warning;
    if (errorWords.any(text.contains)) return AppSnackType.error;
    if (successWords.any(text.contains)) return AppSnackType.success;
    return AppSnackType.info;
  }

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context,
    String message, {
    AppSnackType? type,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    return messenger.showSnackBar(
      build(
        context,
        message,
        type: type,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
      ),
    );
  }

  /// SnackBar siap pakai (untuk pemanggil yang memegang messenger sendiri).
  static SnackBar build(
    BuildContext context,
    String message, {
    AppSnackType? type,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    final resolved = type ?? guess(message);
    final style = _style(resolved);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final wide = screenWidth > _maxWidth + 64;
    return SnackBar(
      behavior: SnackBarBehavior.floating,
      width: wide ? _maxWidth : null,
      margin: wide ? null : const EdgeInsets.fromLTRB(16, 0, 16, 16),
      elevation: 6,
      backgroundColor: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: style.color.withValues(alpha: 0.35)),
      ),
      duration:
          duration ??
          (resolved == AppSnackType.error || actionLabel != null
              ? const Duration(seconds: 5)
              : const Duration(seconds: 4)),
      showCloseIcon: true,
      closeIconColor: const Color(0xFF6B7C80),
      action: actionLabel == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: style.color,
              onPressed: onAction ?? () {},
            ),
      content: Semantics(
        liveRegion: true,
        label: '${style.label}: $message',
        excludeSemantics: true,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: style.tint,
                shape: BoxShape.circle,
              ),
              child: Icon(style.icon, color: style.color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: _ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void success(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.success);

  static void error(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.error);

  static void warning(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.warning);

  static void info(BuildContext context, String message) =>
      show(context, message, type: AppSnackType.info);

  /// Tema bawaan untuk SnackBar yang belum memakai [AppSnack] (mis. modul
  /// lain), agar tampilannya tetap seragam: putih, berujung bulat, mengambang.
  static SnackBarThemeData get theme => SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: Colors.white,
    elevation: 6,
    contentTextStyle: const TextStyle(fontSize: 13.5, height: 1.4, color: _ink),
    actionTextColor: const Color(0xFF0A5934),
    closeIconColor: const Color(0xFF6B7C80),
    insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFDCE6E1)),
    ),
  );
}
